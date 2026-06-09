import AppKit

enum AppVersion {
    static let version   = "0.1.7"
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
        • Live directory watching: panes auto-refresh when files change on disk
        • State persistence: pane paths and sort column/direction survive restarts
        • Window size and position remembered across launches
        • About panel: app icon, version, build date, changelog
        • Folders-first sort option (Settings → General)
        • Copy/move now rejected when destination is inside source
        • Operations strip auto-dismisses after 3 s, panes restore to full size
        • Determinate progress bar from 0 % — no spinner during transfers
        • 22 automated unit tests (FileSystemActor, OperationsQueue, models)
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
