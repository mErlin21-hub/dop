import AppKit
import DOpusCore
import Foundation

/// In-process router bridging `NSScriptCommand` handlers (AppleScript / JXA)
/// directly to the active `ContentView` state without Unix-socket deadlock risk.
@MainActor
final class AppleScriptCommandRouter {
    static let shared = AppleScriptCommandRouter()

    struct Handlers {
        var navigate: @MainActor (String, String?) -> Result<String, ScriptRouterError>
        var transferSelected: @MainActor (TransferMode, String) -> Result<String, ScriptRouterError>
        var deleteSelected: @MainActor (Bool) -> Result<String, ScriptRouterError>
        var makeDirectory: @MainActor (String, String) -> Result<String, ScriptRouterError>
        var defaultSearchScope: @MainActor () -> URL
    }

    var handlers: Handlers?

    private init() {}
}

struct ScriptRouterError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private func extractPath(from value: Any?) -> String? {
    if let url = value as? URL {
        return url.path
    }
    if let str = value as? String, !str.isEmpty {
        return NSString(string: str).expandingTildeInPath
    }
    return nil
}

private func fail(_ command: NSScriptCommand, code: Int = NSInternalScriptError, message: String) {
    command.scriptErrorNumber = code
    command.scriptErrorString = message
}

private struct WeakScriptCommandBox: @unchecked Sendable {
    weak var command: NSScriptCommand?
}

@objc(DOpusNavigateScriptCommand)
final class DOpusNavigateScriptCommand: NSScriptCommand, @unchecked Sendable {
    override func performDefaultImplementation() -> Any? {
        guard let path = extractPath(from: evaluatedArguments?["to"]) else {
            fail(self, code: NSRequiredArgumentsMissingScriptError, message: "Missing target path for 'to'.")
            return nil
        }
        let paneNumber = evaluatedArguments?["pane"] as? Int
        let pane: String?
        switch paneNumber {
        case 1: pane = "left"
        case 2: pane = "right"
        case .none: pane = nil
        case .some(let other):
            fail(self, code: NSArgumentsWrongScriptError, message: "Invalid pane number \(other); expected 1 or 2.")
            return nil
        }

        var outcome: Result<String, ScriptRouterError>?
        MainActor.assumeIsolated {
            guard let handlers = AppleScriptCommandRouter.shared.handlers else {
                outcome = .failure(ScriptRouterError(message: "DOpus main window is not ready."))
                return
            }
            outcome = handlers.navigate(path, pane)
        }
        switch outcome {
        case .success(let message):
            return message
        case .failure(let err):
            fail(self, message: err.message)
            return nil
        case .none:
            return nil
        }
    }
}

@objc(DOpusCopyFilesScriptCommand)
final class DOpusCopyFilesScriptCommand: NSScriptCommand, @unchecked Sendable {
    override func performDefaultImplementation() -> Any? {
        guard let dest = extractPath(from: evaluatedArguments?["to"]) else {
            fail(self, code: NSRequiredArgumentsMissingScriptError, message: "Missing destination path for 'to'.")
            return nil
        }
        var outcome: Result<String, ScriptRouterError>?
        MainActor.assumeIsolated {
            guard let handlers = AppleScriptCommandRouter.shared.handlers else {
                outcome = .failure(ScriptRouterError(message: "DOpus main window is not ready."))
                return
            }
            outcome = handlers.transferSelected(.copy, dest)
        }
        switch outcome {
        case .success(let message):
            return message
        case .failure(let err):
            fail(self, message: err.message)
            return nil
        case .none:
            return nil
        }
    }
}

@objc(DOpusMoveFilesScriptCommand)
final class DOpusMoveFilesScriptCommand: NSScriptCommand, @unchecked Sendable {
    override func performDefaultImplementation() -> Any? {
        guard let dest = extractPath(from: evaluatedArguments?["to"]) else {
            fail(self, code: NSRequiredArgumentsMissingScriptError, message: "Missing destination path for 'to'.")
            return nil
        }
        var outcome: Result<String, ScriptRouterError>?
        MainActor.assumeIsolated {
            guard let handlers = AppleScriptCommandRouter.shared.handlers else {
                outcome = .failure(ScriptRouterError(message: "DOpus main window is not ready."))
                return
            }
            outcome = handlers.transferSelected(.move, dest)
        }
        switch outcome {
        case .success(let message):
            return message
        case .failure(let err):
            fail(self, message: err.message)
            return nil
        case .none:
            return nil
        }
    }
}

@objc(DOpusDeleteFilesScriptCommand)
final class DOpusDeleteFilesScriptCommand: NSScriptCommand, @unchecked Sendable {
    override func performDefaultImplementation() -> Any? {
        let permanent = (evaluatedArguments?["secure"] as? Bool) ?? false
        var outcome: Result<String, ScriptRouterError>?
        MainActor.assumeIsolated {
            guard let handlers = AppleScriptCommandRouter.shared.handlers else {
                outcome = .failure(ScriptRouterError(message: "DOpus main window is not ready."))
                return
            }
            outcome = handlers.deleteSelected(permanent)
        }
        switch outcome {
        case .success(let message):
            return message
        case .failure(let err):
            fail(self, message: err.message)
            return nil
        case .none:
            return nil
        }
    }
}

@objc(DOpusMakeDirectoryScriptCommand)
final class DOpusMakeDirectoryScriptCommand: NSScriptCommand, @unchecked Sendable {
    override func performDefaultImplementation() -> Any? {
        guard let parentPath = extractPath(from: evaluatedArguments?["atPath"]) else {
            fail(self, code: NSRequiredArgumentsMissingScriptError, message: "Missing parent directory for 'at path'.")
            return nil
        }
        guard let name = (evaluatedArguments?["named"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty else {
            fail(self, code: NSRequiredArgumentsMissingScriptError, message: "Missing directory name for 'named'.")
            return nil
        }
        var outcome: Result<String, ScriptRouterError>?
        MainActor.assumeIsolated {
            guard let handlers = AppleScriptCommandRouter.shared.handlers else {
                outcome = .failure(ScriptRouterError(message: "DOpus main window is not ready."))
                return
            }
            outcome = handlers.makeDirectory(parentPath, name)
        }
        switch outcome {
        case .success(let createdPath):
            return createdPath
        case .failure(let err):
            fail(self, message: err.message)
            return nil
        case .none:
            return nil
        }
    }
}

@objc(DOpusSearchFilesScriptCommand)
final class DOpusSearchFilesScriptCommand: NSScriptCommand, @unchecked Sendable {
    override func performDefaultImplementation() -> Any? {
        guard let query = (evaluatedArguments?["query"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !query.isEmpty else {
            fail(self, code: NSRequiredArgumentsMissingScriptError, message: "Missing search query.")
            return nil
        }
        let explicitScope = extractPath(from: evaluatedArguments?["scope"]).map { URL(fileURLWithPath: $0) }
        var defaultScope: URL?
        MainActor.assumeIsolated {
            defaultScope = AppleScriptCommandRouter.shared.handlers?.defaultSearchScope()
        }
        let scope = explicitScope ?? defaultScope ?? FileManager.default.homeDirectoryForCurrentUser

        let box = WeakScriptCommandBox(command: self)
        suspendExecution()
        Task.detached {
            let actor = SearchActor()
            var paths: [String] = []
            do {
                let stream = actor.searchSpotlight(query: query, in: scope)
                for try await entry in stream {
                    paths.append(entry.url.path)
                    if paths.count >= 200 { break }
                }
            } catch {
                let message = error.localizedDescription
                await MainActor.run {
                    guard let cmd = box.command else { return }
                    fail(cmd, message: message)
                    cmd.resumeExecution(withResult: nil)
                }
                return
            }
            let resultPaths = paths
            await MainActor.run {
                box.command?.resumeExecution(withResult: resultPaths)
            }
        }
        return nil
    }
}
