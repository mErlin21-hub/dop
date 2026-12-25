import Foundation
import OSLog

/// Central actor for executing user commands (pane, shell, navigate).
/// Handles parameter expansion, Process spawning, and progress reporting.
package actor CommandEngineActor {

    package nonisolated let logger = Logger(subsystem: "com.rvandlik.dopus", category: "command-engine")

    package init() {}

    /// Execute a single command with the given context.
    /// Returns a FileOperation tracking the execution.
    package func execute(
        _ command: UserCommand,
        context: CommandContext
    ) async throws -> FileOperation {
        logger.debug("executing command: \(command.displayLabel, privacy: .public)")

        switch command {
        case .pane(let paneCmd):
            // Pane commands are dispatched to PaneViewModel by the caller; just log here.
            var op = FileOperation(
                kind: .shell(paneCmd.label),
                description: paneCmd.label
            )
            let now = Date()
            op.startedAt = now
            op.completedAt = now
            op.state = .completed
            return op

        case .shell(let template, let label, let openInTerminal):
            let lines = template
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !$0.hasPrefix("#") }
            guard !lines.isEmpty else {
                var emptyOp = FileOperation(kind: .shell(label.isEmpty ? template : label), description: template)
                let now = Date()
                emptyOp.startedAt = now
                emptyOp.completedAt = now
                emptyOp.state = .completed
                return emptyOp
            }

            let expansion = context.expansionContext
            let expandedLines = try lines.map {
                try ParameterExpander.expand(template: $0, context: expansion, shellEscape: true)
            }

            if openInTerminal {
                let chained = expandedLines.joined(separator: " && ")
                logger.debug("expanded terminal command: \(chained, privacy: .public)")
                return try await executeShellCommand(
                    chained,
                    label: label,
                    workingDirectory: context.sourceDirectory,
                    openInTerminal: true
                )
            }

            if expandedLines.count == 1 {
                let expandedCmd = expandedLines[0]
                logger.debug("expanded command: \(expandedCmd, privacy: .public)")
                return try await executeShellCommand(
                    expandedCmd,
                    label: label,
                    workingDirectory: context.sourceDirectory,
                    openInTerminal: false
                )
            }

            var chainedOp = FileOperation(
                kind: .shell(label.isEmpty ? "Command Chain" : label),
                description: expandedLines.joined(separator: " ; ")
            )
            chainedOp.startedAt = Date()
            var combinedOutput: [String] = []
            for (idx, cmd) in expandedLines.enumerated() {
                try Task.checkCancellation()
                let stepOp = try await executeShellCommand(
                    cmd,
                    label: label,
                    workingDirectory: context.sourceDirectory,
                    openInTerminal: false
                )
                combinedOutput.append(contentsOf: stepOp.output)
                if case .failed(let reason) = stepOp.state {
                    chainedOp.output = combinedOutput
                    chainedOp.completedAt = Date()
                    chainedOp.state = .failed("Step \(idx + 1) failed (\(reason))")
                    return chainedOp
                }
            }
            chainedOp.output = combinedOutput
            chainedOp.completedAt = Date()
            chainedOp.state = .completed
            return chainedOp

        case .navigate(let path):
            let expandedPath = (path as NSString).expandingTildeInPath
            logger.debug("navigating to: \(expandedPath, privacy: .public)")
            var op = FileOperation(
                kind: .shell("Navigate"),
                description: "Navigate to \(expandedPath)"
            )
            let now = Date()
            op.startedAt = now
            op.completedAt = now
            op.state = .completed
            return op
        }
    }

    /// Execute a shell command, capturing stdout/stderr.
    private func executeShellCommand(
        _ command: String,
        label: String,
        workingDirectory: URL,
        openInTerminal: Bool
    ) async throws -> FileOperation {
        let op = FileOperation(
            kind: .shell(label.isEmpty ? command : label),
            description: command
        )

#if !os(macOS)
        var unsupported = op
        unsupported.state = .failed("Shell command execution is only supported on macOS")
        unsupported.completedAt = Date()
        return unsupported
#else
        if openInTerminal {
            let quotedDir = ParameterExpander.shellSingleQuote(workingDirectory.path)
            let terminalCommand = "cd \(quotedDir) && \(command)"
            let script = """
            on run argv
                tell application "Terminal"
                    activate
                    do script (item 1 of argv)
                end tell
            end run
            """

            final class ProcessBox: @unchecked Sendable {
                let process = Process()
                private let lock = NSLock()
                private var cancelled = false

                func startOrCancel() throws -> Bool {
                    lock.lock()
                    defer { lock.unlock() }
                    if cancelled { return false }
                    try process.run()
                    return true
                }

                func cancel() {
                    lock.lock()
                    cancelled = true
                    let running = process.isRunning
                    lock.unlock()
                    if running {
                        process.terminate()
                    }
                }
            }
            let box = ProcessBox()
            box.process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            box.process.arguments = ["-e", script, "--", terminalCommand]
            box.process.standardInput = FileHandle.nullDevice

            var launchedOperation = op
            launchedOperation.startedAt = Date()
            let status: Int32 = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    DispatchQueue.global(qos: .userInitiated).async {
                        do {
                            guard try box.startOrCancel() else {
                                continuation.resume(throwing: CancellationError())
                                return
                            }
                            box.process.waitUntilExit()
                            continuation.resume(returning: box.process.terminationStatus)
                        } catch {
                            continuation.resume(throwing: error)
                        }
                    }
                }
            } onCancel: {
                box.cancel()
            }
            launchedOperation.completedAt = Date()
            launchedOperation.state = status == 0
                ? .completed
                : .failed("Exit code: \(status)")

            logger.debug("executed in Terminal: \(command, privacy: .public)")
            return launchedOperation
        }

        // Silent execution in background
        return try await captureShellOutput(command: command, workingDirectory: workingDirectory, op: op)
#endif
    }

    /// Execute shell command and capture output.
    private func captureShellOutput(command: String, workingDirectory: URL, op: FileOperation) async throws -> FileOperation {
#if !os(macOS)
        var unsupported = op
        unsupported.state = .failed("Shell command execution is only supported on macOS")
        unsupported.completedAt = Date()
        return unsupported
#else
        var result = op
        result.startedAt = Date()
        result.state = .running

        final class ProcessBox: @unchecked Sendable {
            let process = Process()
            private let lock = NSLock()
            private var cancelled = false

            func startOrCancel() throws -> Bool {
                lock.lock()
                defer { lock.unlock() }
                if cancelled { return false }
                try process.run()
                return true
            }

            func cancel() {
                lock.lock()
                cancelled = true
                let running = process.isRunning
                lock.unlock()
                if running {
                    process.terminate()
                }
            }
        }
        let box = ProcessBox()
        box.process.executableURL = URL(fileURLWithPath: "/bin/sh")
        box.process.arguments = ["-c", command]
        box.process.standardInput = FileHandle.nullDevice
        if FileManager.default.fileExists(atPath: workingDirectory.path) {
            box.process.currentDirectoryURL = workingDirectory
        }

        let pipe = Pipe()
        let errorPipe = Pipe()
        box.process.standardOutput = pipe
        box.process.standardError = errorPipe

        let (status, output): (Int32, [String]) = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let group = DispatchGroup()
                    final class LinesBox: @unchecked Sendable { var lines: [String] = [] }
                    let outBox = LinesBox()
                    let errBox = LinesBox()

                    do {
                        guard try box.startOrCancel() else {
                            continuation.resume(throwing: CancellationError())
                            return
                        }
                    } catch {
                        continuation.resume(throwing: error)
                        return
                    }

                    group.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        let data = pipe.fileHandleForReading.readDataToEndOfFile()
                        outBox.lines = String(decoding: data, as: UTF8.self)
                            .split(separator: "\n", omittingEmptySubsequences: false)
                            .map(String.init)
                        if outBox.lines.last == "" { outBox.lines.removeLast() }
                        group.leave()
                    }
                    group.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        let data = errorPipe.fileHandleForReading.readDataToEndOfFile()
                        errBox.lines = String(decoding: data, as: UTF8.self)
                            .split(separator: "\n", omittingEmptySubsequences: false)
                            .map(String.init)
                        if errBox.lines.last == "" { errBox.lines.removeLast() }
                        group.leave()
                    }

                    box.process.waitUntilExit()
                    group.wait()

                    continuation.resume(returning: (box.process.terminationStatus, outBox.lines + errBox.lines))
                }
            }
        } onCancel: {
            box.cancel()
        }

        result.output = output
        result.completedAt = Date()
        result.state = status == 0 ? .completed : .failed("Exit code: \(status)")

        logger.debug("shell command completed: status=\(status, privacy: .public), output_lines=\(output.count, privacy: .public)")

        return result
#endif
    }
}

/// Context passed to command execution.
package struct CommandContext: Sendable {
    /// The currently selected files.
    package let selectedEntries: [FileEntry]

    /// Source pane directory.
    package let sourceDirectory: URL

    /// Destination pane directory (if available).
    package let destinationDirectory: URL?

    /// User-defined variables for expansion.
    package let variables: [String: String]

    /// User-supplied responses for `{r}` / `{r:Prompt}` tokens.
    package let promptResponses: [String: String]

    /// Create an ExpansionContext for parameter expansion.
    package var expansionContext: ExpansionContext {
        ExpansionContext(
            selectedEntries: selectedEntries,
            sourceDirectory: sourceDirectory,
            destinationDirectory: destinationDirectory,
            variables: variables,
            promptResponses: promptResponses
        )
    }

    package init(
        selectedEntries: [FileEntry] = [],
        sourceDirectory: URL,
        destinationDirectory: URL? = nil,
        variables: [String: String] = [:],
        promptResponses: [String: String] = [:]
    ) {
        self.selectedEntries = selectedEntries
        self.sourceDirectory = sourceDirectory
        self.destinationDirectory = destinationDirectory
        self.variables = variables
        self.promptResponses = promptResponses
    }
}
