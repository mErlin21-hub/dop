import DOpusCore
import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure the app behaves like a normal foreground macOS app when launched from terminal.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        Task { @MainActor in
            // Set the Dock / ⌘-Tab icon (no .app bundle required).
            NSApp.applicationIconImage = AppIconRenderer.makeNSImage(size: 512)
            // Enable OS-level window frame autosave (size + position across launches).
            if let win = NSApp.windows.first {
                if !DOpusSandbox.isEnabled {
                    win.setFrameAutosaveName("DOpus.MainWindow")
                }
                // Allow fullscreen — required when the app runs as a plain binary
                // without a signed .app bundle, which otherwise omits this behaviour.
                win.collectionBehavior.insert(.fullScreenPrimary)
            }
            // Start iCloud settings sync — imports from cloud if newer, then
            // watches for changes pushed from other machines.
            SettingsSyncService.shared.startSync()
            // Manage optional menu bar status item via AppKit to avoid SwiftUI
            // MenuBarExtra <-> UserDefaults feedback loops.
            MenuBarStatusController.shared.start()
        }
    }
}

@main
struct DOpusApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("DOpus", id: "main") {
            ContentView()
        }
        .defaultSize(width: 1200, height: 780)
        .windowToolbarStyle(.unifiedCompact)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About DOpus") {
                    NSApp.orderFrontStandardAboutPanel(options: AppVersion.aboutPanelOptions)
                }
            }
            CommandGroup(before: .sidebar) {
                SidebarToggleCommand()
                HiddenFilesToggleCommand()
                CommandBarToggleCommand()
                Button("Branch View") {
                    NotificationCenter.default.post(name: .dopusToggleBranchView, object: nil)
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])
                Button("Directory Hotlist…") {
                    NotificationCenter.default.post(name: .dopusOpenHotlist, object: nil)
                }
                .keyboardShortcut("j", modifiers: .command)
                Button("Compare & Sync Panes…") {
                    NotificationCenter.default.post(name: .dopusOpenCompare, object: nil)
                }
                .keyboardShortcut("d", modifiers: .command)
                Button("Compare Selected Files…") {
                    NotificationCenter.default.post(name: .dopusCompareFiles, object: nil)
                }
                .keyboardShortcut("d", modifiers: [.command, .option])
                Button("Batch Rename…") {
                    NotificationCenter.default.post(name: .dopusOpenBatchRename, object: nil)
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                Button("Get Info") {
                    NotificationCenter.default.post(name: .dopusOpenInspector, object: nil)
                }
                .keyboardShortcut("i", modifiers: .command)
                Button("Browse Network…") {
                    NotificationCenter.default.post(name: .dopusOpenNetworkBrowser, object: nil)
                }
                .keyboardShortcut("k", modifiers: .command)
            }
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
        .defaultSize(width: 920, height: 640)

        Settings {
            SettingsView()
        }
    }
}

extension Notification.Name {
    static let dopusOpenNetworkBrowser = Notification.Name("dopus.openNetworkBrowser")
    static let dopusOpenCompare = Notification.Name("dopus.openCompare")
    static let dopusCompareFiles = Notification.Name("dopus.compareFiles")
    static let dopusOpenBatchRename = Notification.Name("dopus.openBatchRename")
    static let dopusOpenInspector = Notification.Name("dopus.openInspector")
    static let dopusToggleBranchView = Notification.Name("dopus.toggleBranchView")
    static let dopusOpenHotlist = Notification.Name("dopus.openHotlist")
}

private struct CommandBarToggleCommand: View {
    @AppStorage("settings.showCommandBar") private var showCommandBar: Bool = false

    var body: some View {
        Button(showCommandBar ? "Hide Command Bar" : "Show Command Bar") {
            withAnimation(.easeInOut(duration: 0.18)) { showCommandBar.toggle() }
        }
        .keyboardShortcut("l", modifiers: [.command, .shift])
    }
}

private struct SidebarToggleCommand: View {
    @AppStorage("settings.showFavorites") private var showFavorites: Bool = true

    var body: some View {
        Button(showFavorites ? "Hide Favorites Sidebar" : "Show Favorites Sidebar") {
            withAnimation(.easeInOut(duration: 0.2)) { showFavorites.toggle() }
        }
        .keyboardShortcut("b", modifiers: .command)
    }
}

private struct HiddenFilesToggleCommand: View {
    @AppStorage("settings.showHiddenFiles") private var showHiddenFiles: Bool = false

    var body: some View {
        Button(showHiddenFiles ? "Hide Hidden Files" : "Show Hidden Files") {
            showHiddenFiles.toggle()
        }
        .keyboardShortcut(".", modifiers: [.command, .shift])
    }
}
