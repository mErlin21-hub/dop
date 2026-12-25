import DOpusCore
import AppKit

enum AppVersion {
    static let version   = "0.9.0"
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
        What's new in \(version) — Commander Power Features:
        • Batch Multi-Rename (⇧F2 / Context Menu): [N]/[E]/[C]/[P] tokens, plain/regex Find & Replace, case transforms, live preview, conflict detection, two-phase cyclic swap, and Undo
        • Compare & Sync Panes (⌘D / Toolbar): side-by-side comparison with optional SHA-256 verification, filters, Select Differences, and one-click Sync Left↔Right
        • File & Folder Inspector / Get Info (⌘I): recursive folder sizes, symlink targets, extended attributes (xattr), live POSIX chmod editor, Finder tags, and CryptoKit SHA-256 / MD5 checksums with verify
        • On-demand folder size calculation (⇧Space / Context Menu) directly in the sortable Size column

        Previous (0.8.0):
        • Hidden files toggle (⌘⇧.), Finder tags, native QLPreviewPanel, Text/Hex/Image File Viewer (F4), ⌘-drop Move, command chaining, {r:Prompt}, make dmg, and DOpusPad parity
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
