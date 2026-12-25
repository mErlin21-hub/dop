import DOpusCore
import AppKit

enum AppVersion {
    static let version   = "0.7.0"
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
        What's new in \(version) — Reliability, Archives, Search & Localization:
        • Streaming byte-level copy progress with atomic overwrite staging, symlink/EXDEV safety, and Esc cancellation
        • Fixed tab reactivity, pane switching focus handoff, all 40 F1–F10 button bar shortcuts, and multi-window/modal event isolation
        • Upgraded ArchiveActor to cross-platform ZIPFoundation with Zip Slip protection, selective extraction, and UI Extract to Other Pane / Extract Here actions
        • Dual-mode Search UI (Spotlight Filename & streaming Content search) with live results, Cancel, and click-to-select navigation
        • Top toolbar Browse Network button (⌘K) with Bonjour LAN discovery (SMB/AFP/WebDAV), mounted share management, and native NetFS Connect to Server
        • Git status porcelain -z parsing, Settings toggle, single-pass ParameterExpander, iterative FileTypeMatcher glob, and full en/de/es/fr localization

        Previous (0.6.1):
        • Fixed German app menu fallback, added persistent editable Table columns (Created, Extension, Permissions)

        Previous (0.6.0):
        • New bundled app icon, macOS visual refresh, pinned '..' parent row, full-row context menu with Delete Permanently, and zero compiler warnings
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
