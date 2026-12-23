import DOpusCore
import AppKit

enum AppVersion {
    static let version   = "0.6.0"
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
        What's new in \(version) — macOS Refresh & UX Polish:
        • New macOS app icon: Bundled dual-pane glass squircle icon (AppIcon.png / AppIcon.icns)
        • Visual refresh: Unified pane cards with active top accent bar, Finder-blue folders, color-coded file-type icons, rounded button bar keycaps, SF Symbol drive/status bar, and refined tabs & favorites sidebar
        • Parent folder row ('..'): Pinned top row in directory and archive listings for keyboard/double-click navigation up
        • Context menu & Delete Permanently: Full-row menu with single and multi-selection support, Move to Trash, and irreversible Delete Permanently confirmation
        • File Types & Scripting settings: Wired custom rule builder (FileTypeMatcher open dispatch), {v:name} environment variables, and iCloud sync
        • Quality: Eliminated all Swift 6 compiler warnings; expanded automated test suite to 81 passing tests

        Previous (0.5.1):
        • Phase 4 integration: Git status column, VoiceOver labels, unified Quick Look, functional App Intents, and dead-code cleanup

        Previous (0.4.0):
        • File Type Matcher system, extended archives (.tar, .tar.gz, .tar.bz2, .tar.xz, .7z), Spotlight search, ScriptingBridgeActor, and AppIntents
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
