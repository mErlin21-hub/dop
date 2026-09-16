import Foundation
import OSLog

/// Central actor for executing user commands (pane, shell, navigate).
/// Handles parameter expansion, Process spawning, and progress reporting.
package actor CommandEngineActor {

    private var runningTaskID: UUID? = nil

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
            return FileOperation(
                kind: .shell(paneCmd.label),
                description: paneCmd.label
            )

        case .shell(let template, let label, let openInTerminal):
            let expandedCmd = try ParameterExpander.expand(template: template, context: context.expansionContext)
            logger.debug("expanded command: \(expandedCmd, privacy: .public)")
            return try await executeShellCommand(expandedCmd, label: label, openInTerminal: openInTerminal)

        case .navigate(let path):
            let expandedPath = (path as NSString).expandingTildeInPath
            logger.debug("navigating to: \(expandedPath, privacy: .public)")
            return FileOperation(
                kind: .shell("Navigate"),
                description: "Navigate to \(expandedPath)"
            )
        }
    }

    /// Execute a shell command, capturing stdout/stderr.
    private func executeShellCommand(
        _ command: String,
        label: String,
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
            // Open in Terminal: use 'open -a Terminal' with a script
            let script = "tell application \"Terminal\" to do script \"\(command.replacingOccurrences(of: "\"", with: "\\\""))\""
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]

            var launchedOperation = op
            launchedOperation.startedAt = Date()
            try process.run()
            process.waitUntilExit()
            launchedOperation.completedAt = Date()
            launchedOperation.state = process.terminationStatus == 0
                ? .completed
                : .failed("Exit code: \(process.terminationStatus)")

            logger.debug("executed in Terminal: \(command, privacy: .public)")
            return launchedOperation
        }

        // Silent execution in background
        return try await captureShellOutput(command: command, op: op)
#endif
    }

    /// Execute shell command and capture output.
    private func captureShellOutput(command: String, op: FileOperation) async throws -> FileOperation {
#if !os(macOS)
        var unsupported = op
        unsupported.state = .failed("Shell command execution is only supported on macOS")
        unsupported.completedAt = Date()
        return unsupported
#else
        var result = op
        result.startedAt = Date()
        result.state = .running

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]

        let pipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = pipe
        process.standardError = errorPipe

        try process.run()

        // Read output in background
        let output = await withTaskGroup(of: [String].self) { group in
            group.addTask {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                return String(data: data, encoding: .utf8)?.split(separator: "\n").map(String.init) ?? []
            }
            group.addTask {
                let data = errorPipe.fileHandleForReading.readDataToEndOfFile()
                return String(data: data, encoding: .utf8)?.split(separator: "\n").map(String.init) ?? []
            }
            var combined: [String] = []
            for await chunk in group {
                combined.append(contentsOf: chunk)
            }
            return combined
        }

        process.waitUntilExit()

        result.output = output
        result.completedAt = Date()
        result.state = process.terminationStatus == 0 ? .completed : .failed("Exit code: \(process.terminationStatus)")

        logger.debug("shell command completed: status=\(process.terminationStatus, privacy: .public), output_lines=\(output.count, privacy: .public)")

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

    /// Create an ExpansionContext for parameter expansion.
    package var expansionContext: ExpansionContext {
        ExpansionContext(
            selectedEntries: selectedEntries,
            sourceDirectory: sourceDirectory,
            destinationDirectory: destinationDirectory,
            variables: variables
        )
    }

    package init(
        selectedEntries: [FileEntry] = [],
        sourceDirectory: URL,
        destinationDirectory: URL? = nil,
        variables: [String: String] = [:]
    ) {
        self.selectedEntries = selectedEntries
        self.sourceDirectory = sourceDirectory
        self.destinationDirectory = destinationDirectory
        self.variables = variables
    }
}
