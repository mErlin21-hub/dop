import Foundation

// MARK: - Platform seam protocols
//
// DOpusCore defines what each platform must provide.
// Concrete implementations live in DOpusMacOS, DOpusPad, etc.

/// Opens a file or URL with the platform's default application.
package protocol SystemOpener: Sendable {
    func open(_ url: URL)
}

/// Presents a native folder/file picker and returns the chosen URL, or nil if cancelled.
package protocol FilePicker: Sendable {
    @MainActor func pick() async -> URL?
}

/// Runs a shell command and streams output lines.
/// On platforms where Process is unavailable (iOS, tvOS), this is a no-op stub.
package protocol ShellExecutor: Sendable {
    func run(_ command: String) async throws -> AsyncStream<String>
}

/// Resolves key events to PaneCommands.
/// The macOS implementation reads NSEvent; future platforms can use UIKeyCommand.
package protocol KeyDispatcher: Sendable {
    func command(for event: Any) -> PaneCommand?
}
