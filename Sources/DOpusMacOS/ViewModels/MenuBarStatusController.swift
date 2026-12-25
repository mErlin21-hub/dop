import AppKit
import DOpusCore
import Foundation

/// AppKit `NSStatusItem` controller replacing SwiftUI's `MenuBarExtra`.
/// Avoids macOS 26/27 SwiftUI `AppMenuBarExtrasController` <-> `UserDefaultObserver`
/// feedback loops that can pin the main thread at 100% CPU.
@MainActor
final class MenuBarStatusController: NSObject, NSMenuDelegate {
    static let shared = MenuBarStatusController()

    private let udKey = "settings.showMenuBarExtra"
    private var statusItem: NSStatusItem?
    private var isInserted = false
    nonisolated(unsafe) private var observers: [any NSObjectProtocol] = []

    private override init() {
        super.init()
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
    }

    func start() {
        guard observers.isEmpty else {
            syncVisibility()
            return
        }
        syncVisibility()

        let defaultsObs = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncVisibility()
            }
        }
        let cloudObs = NotificationCenter.default.addObserver(
            forName: .dopusCloudSettingsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncVisibility()
            }
        }
        observers = [defaultsObs, cloudObs]
    }

    private func syncVisibility() {
        let desired = UserDefaults.standard.bool(forKey: udKey)
        guard desired != isInserted else { return }
        isInserted = desired

        if desired {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            if let button = item.button {
                let image = NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: "DOpus")
                image?.isTemplate = true
                button.image = image
                button.toolTip = "DOpus"
            }
            let menu = NSMenu()
            menu.delegate = self
            item.menu = menu
            statusItem = item
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    // MARK: - NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let openItem = NSMenuItem(
            title: String(localized: "Open DOpus Window"),
            action: #selector(openMainWindow),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        menu.addItem(.separator())

        let favorites = FavoritesStore.shared.favorites
        if !favorites.isEmpty {
            let favParent = NSMenuItem(
                title: String(localized: "Favorites"),
                action: nil,
                keyEquivalent: ""
            )
            let favMenu = NSMenu()
            for fav in favorites {
                let item = NSMenuItem(
                    title: fav.name,
                    action: #selector(openFavorite(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = fav.path
                favMenu.addItem(item)
            }
            favParent.submenu = favMenu
            menu.addItem(favParent)
        }

        let compareItem = NSMenuItem(
            title: String(localized: "Compare & Sync Panes…"),
            action: #selector(openCompare),
            keyEquivalent: ""
        )
        compareItem.target = self
        menu.addItem(compareItem)

        let networkItem = NSMenuItem(
            title: String(localized: "Browse Network…"),
            action: #selector(openNetworkBrowser),
            keyEquivalent: ""
        )
        networkItem.target = self
        menu.addItem(networkItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: String(localized: "Quit DOpus"),
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - Actions

    @objc private func openMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        let mainWindow = NSApp.windows.first { win in
            win.canBecomeMain && win.identifier?.rawValue != "dopus-help" && !win.title.contains("Settings") && win.title != "DOpus Help"
        } ?? NSApp.windows.first(where: { $0.canBecomeMain })
        if let win = mainWindow {
            win.makeKeyAndOrderFront(nil)
        } else {
            NSApp.sendAction(#selector(NSWindow.newWindowForTab(_:)), to: nil, from: nil)
        }
    }

    @objc private func openFavorite(_ sender: NSMenuItem) {
        guard let path = sender.representedObject as? String else { return }
        openMainWindow()
        NotificationCenter.default.post(
            name: .dopusNavigateIntent,
            object: nil,
            userInfo: ["path": path, "pane": "active"]
        )
    }

    @objc private func openCompare() {
        openMainWindow()
        NotificationCenter.default.post(name: .dopusOpenCompare, object: nil)
    }

    @objc private func openNetworkBrowser() {
        openMainWindow()
        NotificationCenter.default.post(name: .dopusOpenNetworkBrowser, object: nil)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
