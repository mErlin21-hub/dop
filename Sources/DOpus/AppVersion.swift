import AppKit

enum AppVersion {
    static let version   = "0.1.4"
    static let buildDate = "2026-05-21"
    static let copyright = "© 2026 R. Vandlik. All rights reserved."

    /// Options dictionary for NSApp.orderFrontStandardAboutPanel(options:).
    static var aboutPanelOptions: [NSApplication.AboutPanelOptionKey: Any] {
        let body = "\(copyright)\nBuild date: \(buildDate)\n\nA keyboard-driven dual-pane file manager for macOS."
        let credits = NSAttributedString(
            string: body,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
        )
        return [
            .applicationName:    "DOpus",
            .applicationVersion: version,
            .version:            version,
            .credits:            credits
        ]
    }
}
