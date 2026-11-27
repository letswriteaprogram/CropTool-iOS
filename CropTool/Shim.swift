import Foundation

/// Injected before the page loads. Re-creates `window.Android` so the original,
/// unmodified index.html runs on iOS. Features that need Android-only APIs
/// (system screenshot / screen recorder service) show a message instead.
enum Shim {
    static let js = #"""
    (function () {
      var post = function (o) { try { window.webkit.messageHandlers.native.postMessage(o); } catch (e) {} };
      var n = 0;
      var msg = function (t) { setTimeout(function () { if (window.__msg) window.__msg(t); }, 0); };
      var NA = "Ye feature iOS par available nahi hai (Apple ek app ko doosre apps ki screen capture karne nahi deta). Gallery se image/video chun kar edit karein.";
      window.Android = {
        /* saving: streamed to native in chunks */
        saveBegin: function (name, type) { var id = "s" + Date.now() + "_" + (n++); post({ cmd: "begin", id: id, name: name, type: type }); return id; },
        saveChunk: function (id, b64) { post({ cmd: "chunk", id: id, data: b64 }); return true; },
        saveEnd: function (id, share) { post({ cmd: "end", id: id, share: !!share }); },
        openUri: function (uri) { post({ cmd: "share", uri: uri }); },
        shareUri: function (uri) { post({ cmd: "share", uri: uri }); },
        /* folder: iOS saves to Photos */
        getFolder: function () { return JSON.stringify({ set: false, lost: false, name: "" }); },
        pickFolder: function () { msg("iOS par save Photos me hota hai, folder chunna supported nahi."); },
        clearFolder: function () {},
        /* device */
        deviceInfo: function () {
          var d = window.devicePixelRatio || 1;
          return JSON.stringify({ w: Math.round(screen.width * d), h: Math.round(screen.height * d), dpr: d, model: "iPhone" });
        },
        setLang: function () {}, setTheme: function () {},
        permStatus: function () { return "{}"; },
        requestPerm: function () {}, openSettings: function () {},
        appLock: function () { return false; }, setAppLock: function () { return false; },
        /* Android-only: screen capture / recording */
        startShot: function () { msg(NA); },
        startRecording: function () { msg(NA); },
        stopRecording: function () {},
        isRecording: function () { return false; }, recElapsed: function () { return 0; },
        takeAction: function () { return ""; }, takeShared: function () { return false; },
        takeRec: function () { return ""; }, takeShot: function () { return ""; }
      };
    })();
    """#
}
