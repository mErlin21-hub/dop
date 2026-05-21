import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure the app behaves like a normal foreground macOS app when launched from terminal.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        // Set the Dock / ⌘-Tab icon (no .app bundle required).
        Task { @MainActor in
            NSApp.applicationIconImage = AppIconRenderer.makeNSImage(size: 512)
        }
    }
}

@main
struct DOpusApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .commands {
            CommandGroup(replacing: .help) {
                Button("DOpus Help") {
                    openWindow(id: "dopus-help")
                }
                .keyboardShortcut("/", modifiers: [.command, .shift])
            }
        }

        Window("DOpus Help", id: "dopus-help") {
            HelpView()
        }
        .defaultSize(width: 800, height: 560)

        Settings {
            SettingsView()
        }
    }
}
