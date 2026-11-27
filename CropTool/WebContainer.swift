import SwiftUI
import WebKit
import Photos
import UIKit

struct WebContainer: UIViewRepresentable {
    func makeCoordinator() -> Bridge { Bridge() }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.setURLSchemeHandler(AssetSchemeHandler(), forURLScheme: "croptool")

        let ucc = cfg.userContentController
        ucc.addUserScript(WKUserScript(source: Shim.js,
                                       injectionTime: .atDocumentStart,
                                       forMainFrameOnly: true))
        ucc.add(context.coordinator, name: "native")

        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.isOpaque = false
        wv.backgroundColor = UIColor(red: 0.043, green: 0.051, blue: 0.071, alpha: 1)
        wv.scrollView.backgroundColor = wv.backgroundColor
        wv.scrollView.bounces = false
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        context.coordinator.webView = wv
        wv.load(URLRequest(url: URL(string: "croptool://app/index.html")!))
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

// MARK: - Serves bundled web files over croptool:// so localStorage persists

final class AssetSchemeHandler: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else {
            task.didFailWithError(URLError(.badURL)); return
        }
        var path = url.path
        if path.isEmpty || path == "/" { path = "/index.html" }
        let name = String(path.dropFirst())
        guard let fileURL = Bundle.main.url(forResource: name, withExtension: nil),
              let data = try? Data(contentsOf: fileURL) else {
            task.didFailWithError(URLError(.fileDoesNotExist)); return
        }
        let ext = (name as NSString).pathExtension.lowercased()
        let mime: String
        switch ext {
        case "html": mime = "text/html"
        case "js": mime = "text/javascript"
        case "css": mime = "text/css"
        case "png": mime = "image/png"
        case "jpg", "jpeg": mime = "image/jpeg"
        case "svg": mime = "image/svg+xml"
        case "json": mime = "application/json"
        default: mime = "application/octet-stream"
        }
        let isText = ["html", "js", "css", "json", "svg"].contains(ext)
        let resp = URLResponse(url: url, mimeType: mime,
                               expectedContentLength: data.count,
                               textEncodingName: isText ? "utf-8" : nil)
        task.didReceive(resp)
        task.didReceive(data)
        task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

// MARK: - Native bridge (replaces the Android JS interface for saving/sharing)

final class Bridge: NSObject, WKScriptMessageHandler {
    weak var webView: WKWebView?
    private var handles: [String: FileHandle] = [:]
    private var files: [String: URL] = [:]
    private var failed: Set<String> = []

    private let dir: URL = {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("croptool", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    override init() {
        super.init()
        // clean old temp files from previous launches
        if let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            items.forEach { try? FileManager.default.removeItem(at: $0) }
        }
    }

    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let m = message.body as? [String: Any], let cmd = m["cmd"] as? String else { return }
        let id = (m["id"] as? String) ?? ""
        switch cmd {
        case "begin":
            let rawName = (m["name"] as? String) ?? "file"
            let safe = rawName.replacingOccurrences(of: "/", with: "_")
            let url = dir.appendingPathComponent(id + "_" + safe)
            FileManager.default.createFile(atPath: url.path, contents: nil)
            if let h = try? FileHandle(forWritingTo: url) {
                handles[id] = h; files[id] = url
            } else { failed.insert(id) }
        case "chunk":
            if let b64 = m["data"] as? String, let d = Data(base64Encoded: b64), let h = handles[id] {
                h.write(d)
            } else { failed.insert(id) }
        case "end":
            handles[id]?.closeFile(); handles[id] = nil
            let share = (m["share"] as? Bool) ?? false
            let type = (m["type"] as? String) ?? ""
            finish(id: id, share: share, type: type)
        case "share":
            if let uri = m["uri"] as? String, let url = files[uri.replacingOccurrences(of: "tmp:", with: "")] {
                present(url: url)
            } else { sendMsg("share_failed") }
        default: break
        }
    }

    private func finish(id: String, share: Bool, type: String) {
        guard let url = files[id], !failed.contains(id) else {
            saveDone(false, "save_failed:write error", "", "", ""); return
        }
        let isVideo = url.pathExtension.lowercased() == "mp4" || url.pathExtension.lowercased() == "mov"
        let mime = isVideo ? "video/mp4" : "image/png"
        if share {
            present(url: url)
            saveDone(true, "saved", "Share", "tmp:" + id, mime)
            return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                self.saveDone(false, "save_failed:Photos permission denied (Settings me allow karein)", "", "", "")
                return
            }
            PHPhotoLibrary.shared().performChanges({
                let req = PHAssetCreationRequest.forAsset()
                req.addResource(with: isVideo ? .video : .photo, fileURL: url, options: nil)
            }) { ok, err in
                if ok { self.saveDone(true, "saved", "Photos", "tmp:" + id, mime) }
                else { self.saveDone(false, "save_failed:" + (err?.localizedDescription ?? "unknown"), "", "", "") }
            }
        }
    }

    private func present(url: URL) {
        DispatchQueue.main.async {
            let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            let root = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first { $0.isKeyWindow }?.rootViewController
            var top = root
            while let p = top?.presentedViewController { top = p }
            if let pop = vc.popoverPresentationController, let v = top?.view {
                pop.sourceView = v
                pop.sourceRect = CGRect(x: v.bounds.midX, y: v.bounds.midY, width: 1, height: 1)
                pop.permittedArrowDirections = []
            }
            top?.present(vc, animated: true)
        }
    }

    private func js(_ s: String) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: [s], options: []),
              let str = String(data: d, encoding: .utf8) else { return "\"\"" }
        return String(str.dropFirst().dropLast())
    }

    private func saveDone(_ ok: Bool, _ code: String, _ path: String, _ uri: String, _ mime: String) {
        let call = "window.__saveDone&&window.__saveDone(\(ok),\(js(code)),\(js(path)),\(js(uri)),\(js(mime)));"
        DispatchQueue.main.async { self.webView?.evaluateJavaScript(call, completionHandler: nil) }
    }

    private func sendMsg(_ code: String) {
        DispatchQueue.main.async {
            self.webView?.evaluateJavaScript("window.__msg&&window.__msg(\(self.js(code)));", completionHandler: nil)
        }
    }
}
