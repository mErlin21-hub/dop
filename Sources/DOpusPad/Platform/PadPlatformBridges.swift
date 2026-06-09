#if canImport(UIKit)
import UIKit
import DOpusCore

/// Opens files/URLs with the iOS system.
final class PadSystemOpener: SystemOpener, @unchecked Sendable {
    func open(_ url: URL) {
        Task { @MainActor in
            await UIApplication.shared.open(url)
        }
    }
}

/// No-op shell executor — Process is not available on iOS/iPadOS.
struct PadShellExecutor: ShellExecutor {
    func run(_ command: String) async throws -> AsyncStream<String> {
        AsyncStream { continuation in
            continuation.yield("[Shell commands are not supported on iPad]")
            continuation.finish()
        }
    }
}
#endif
