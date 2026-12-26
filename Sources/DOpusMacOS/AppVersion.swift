import DOpusCore
import AppKit

enum AppVersion {
    static let version   = "0.9.5.1"
    static let copyright = "© 2026 R. Vandlik. All rights reserved."

    /// Derived at runtime from the binary's own modification date — always current.
    static let buildDate: String = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        guard let execURL = Bundle.main.executableURL,
              let modDate = (try? execURL.resourceValues(forKeys: [.contentModificationDateKey]))?
                                .contentModificationDate
        else { return "unknown" }
        return formatter.string(from: modDate)
    }()

    static let changes = """
        What's new in \(version) — Inline Rename Reliability Fix:
        • Fixed right-click and inline rename inside macOS Table views (bypassing Table cell caching with an observing NameColumnCell)
        • Replaced SwiftUI inline TextField with AppKit NSTextField, Finder-style stem auto-selection, and deferred menu dismissal focus
        • Guarded PaneTableFocusAnchor and watcher reloads during active rename, and kept the renamed item selected after reload

        Previous (0.9.5):
        • Companion CLI (`dopus-cli`, bundled at DOpus.app/Contents/Helpers/dopus): open, context, inspect, compare, search, archive, rename-preview, quicklook
        • Built-in stdio MCP Server (`dopus mcp`) exposing 9 tools to AI agents with human-in-the-loop GUI previews and live Unix-socket IPC (`0600`)
        • File list icon styles in Settings → Appearance: SF Symbols, Native macOS Icons, and async Quick Look Thumbnails
        • Bundled AppleScript dictionary (`DOpus.sdef`) and optional Menu Bar quick-access icon (Favorites, Network, Open Window)
        • Batch Multi-Rename (⌘⇧R), Compare & Sync Panes (⌘D), Side-by-Side Diff (⌘⌥D), Get Info Inspector (⌘I), and folder sizes (⇧Space)
        """

    /// Options dictionary for NSApp.orderFrontStandardAboutPanel(options:).
    @MainActor
    static var aboutPanelOptions: [NSApplication.AboutPanelOptionKey: Any] {
        let credits = buildCredits()
        return [
            .applicationName:    "DOpus",
            .applicationVersion: version,
            .version:            version,
            .applicationIcon:    AppIconRenderer.makeNSImage(size: 256),
            .credits:            credits
        ]
    }

    private static func buildCredits() -> NSAttributedString {
        let result = NSMutableAttributedString()

        // Copyright line
        result.append(NSAttributedString(
            string: copyright + "\n",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
        ))

        // Build date
        result.append(NSAttributedString(
            string: "Build date: \(buildDate)\n\n",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.tertiaryLabelColor
            ]
        ))

        // Changelog header
        result.append(NSAttributedString(
            string: "What's new in \(version):\n",
            attributes: [
                .font: NSFont.boldSystemFont(ofSize: 11),
                .foregroundColor: NSColor.labelColor
            ]
        ))

        // Changelog bullets
        let bullets = changes
            .split(separator: "\n", omittingEmptySubsequences: true)
            .dropFirst()  // drop the "What's new" header line from changes string
            .joined(separator: "\n")
        result.append(NSAttributedString(
            string: bullets,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
        ))

        return result
    }
}
