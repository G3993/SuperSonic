import SwiftUI
import SoundTempleCore

@main
struct SoundTempleApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup("SoundTemple") {
            ContentView()
                .environmentObject(appState)
                .frame(minWidth: 1000, minHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Audio File…") { appState.requestOpenFile = true }
                    .keyboardShortcut("o")
            }
        }
    }
}
