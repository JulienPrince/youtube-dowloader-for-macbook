import SwiftUI

@main
struct YTDownloaderApp: App {
    var body: some Scene {
        WindowGroup("YT Downloader") {
            ContentView()
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
