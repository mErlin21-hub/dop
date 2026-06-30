import DOpusCore
import AppKit

enum AppVersion {
    static let version   = "0.5.1"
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
        What's new in \(version) — Phase 4 Integration:
        • Git status column: Live per-file Git status (modified, staged, untracked, conflicted, renamed) shown in each pane
        • Accessibility: VoiceOver labels and hints on file rows and panes
        • Quick Look: Unified preview path via qlmanage for selected files
        • Shortcuts & Siri: Functional App Intents — Copy, Move, Delete, Navigate, Search (Spotlight), Create Archive (zip)
        • Cleanup: Removed unused experimental code (Metal renderer, Quick Look panel controller, iCloud sync stub, accessibility helper)

        Previous (0.5.0):
        • Phase 4 feature scaffolding

        Previous (0.4.0):
        • File Type Matcher system: Custom rules for file type detection
        • Extended archive support: .tar, .tar.gz, .tar.bz2, .tar.xz, .7z
        • Full Spotlight integration: System-wide metadata search
        • ScriptingBridgeActor: AppleScript, JXA, shell commands
        • AppIntents: Commands available in Shortcuts and Siri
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
