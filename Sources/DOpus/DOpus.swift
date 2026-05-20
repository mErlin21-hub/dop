import SwiftUI

@main
struct DOpusApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .commands {
            CommandMenu("Pane") {
                Button("Toggle Active Pane") {
                    NotificationCenter.default.post(name: .dopusToggleActivePane, object: nil)
                }
                .keyboardShortcut(.tab, modifiers: [])
            }
        }
    }
}

extension Notification.Name {
    static let dopusToggleActivePane = Notification.Name("dopus.toggleActivePane")
}
