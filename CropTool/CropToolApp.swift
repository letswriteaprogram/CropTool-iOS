import SwiftUI

@main
struct CropToolApp: App {
    var body: some Scene {
        WindowGroup {
            WebContainer()
                .ignoresSafeArea()
                .background(Color(red: 0.043, green: 0.051, blue: 0.071).ignoresSafeArea())
        }
    }
}
