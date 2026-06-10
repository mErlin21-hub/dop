import DOpusCore
import AppKit

enum AppVersion {
    static let version   = "0.3.0"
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
        What's new in \(version):
        • Full Spotlight integration: Fast indexed filename search across filesystem
        • Content search: Recursive regex-based file content search with context preview
        • Archive browsing: Browse and extract zip archives as virtual folders
        • Search UI: Integrated search bar in file pane with filename/content toggle
        • Search results display: Progressive streaming with line number and context
        • Command engine with parameter expansion and shell variable support
        • Function-key button bar (4×10 grid) with persistent user configuration
        
        Previous (0.1.x):
        • Source split into DOpusCore (platform-agnostic) and DOpusMacOS layers
        • Platform seam protocols defined (FilePicker, ShellExecutor, SystemOpener, KeyDispatcher)
        • Build date now derived from binary modification time — always accurate
        • Shell commands use async terminationHandler — no longer block cooperative threads
        • SettingsSyncService.cloudURL is now a pure computed property
        • ButtonSlot data model moved to cross-platform Core layer
        • Code review fixes: thread safety, formatting, side-effect free properties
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
