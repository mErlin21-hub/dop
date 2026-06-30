import DOpusCore
import AppKit

enum AppVersion {
    static let version   = "0.4.0"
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
        What's new in \(version) — Phase 3 Complete:
        • File Type Matcher system: Define custom rules for file type detection (UTType, glob, size, date)
        • Extended archive support: .tar, .tar.gz, .tar.bz2, .tar.xz, .7z (in addition to .zip)
        • Full Spotlight integration: System-wide metadata search via NSMetadataQuery
        • ScriptingBridgeActor: AppleScript, JXA, and shell command execution
        • AppIntents framework: All DOpus commands available in Shortcuts app and Siri
        • Settings panels: File Types, Scripting, Archive format configuration
        • Archiving actions: Create archives in multiple formats from selected files
        
        Previous (0.3.0):
        • Spotlight integration: Fast indexed filename search across filesystem
        • Content search: Recursive regex-based file content search with context preview
        • Archive browsing: Browse and extract zip archives as virtual folders
        • Search UI: Integrated search bar in file pane with filename/content toggle
        • Command engine with parameter expansion and shell variable support
        • Function-key button bar (4×10 grid) with persistent user configuration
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
