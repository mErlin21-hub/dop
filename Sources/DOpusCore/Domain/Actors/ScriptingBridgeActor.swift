import Foundation
import OSLog

/// Scripting bridge actor for AppleScript, JXA, and Shortcuts automation.
package actor ScriptingBridgeActor {

    private let logger = Logger(subsystem: "com.rvandlik.dopus", category: "scripting")
    private let fileManager = FileManager.default

    package init() {}

    /// Execute an AppleScript and return result as string.
    package func executeAppleScript(_ script: String) async throws -> String {
#if !os(macOS)
        throw NSError(domain: "AppleScriptError", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "AppleScript is only supported on macOS"
        ])
#else
        return try await Self.runProcess(
            executable: "/usr/bin/osascript",
            arguments: ["-"],
            stdinData: script.data(using: .utf8),
            errorDomain: "AppleScriptError"
        )
#endif
    }

    /// Execute a JXA (JavaScript for Automation) script and return result.
    package func executeJXA(_ script: String) async throws -> String {
#if !os(macOS)
        throw NSError(domain: "JXAError", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "JXA is only supported on macOS"
        ])
#else
        return try await Self.runProcess(
            executable: "/usr/bin/osascript",
            arguments: ["-l", "JavaScript", "-"],
            stdinData: script.data(using: .utf8),
            errorDomain: "JXAError"
        )
#endif
    }

    /// Run a shell command and capture output.
    package func executeShellCommand(_ command: String, shell: String = "/bin/zsh") async throws -> String {
#if !os(macOS)
        throw NSError(domain: "ShellError", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "Shell command execution is only supported on macOS"
        ])
#else
        return try await Self.runProcess(
            executable: shell,
            arguments: ["-c", command],
            stdinData: nil,
            errorDomain: "ShellError"
        )
#endif
    }

#if os(macOS)
    private static func runProcess(
        executable: String,
        arguments: [String],
        stdinData: Data?,
        errorDomain: String
    ) async throws -> String {
        final class ProcessBox: @unchecked Sendable {
            let process = Process()
        }
        let box = ProcessBox()
        box.process.executableURL = URL(fileURLWithPath: executable)
        box.process.arguments = arguments

        let inputPipe = stdinData != nil ? Pipe() : nil
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        if let inputPipe {
            box.process.standardInput = inputPipe
        }
        box.process.standardOutput = outputPipe
        box.process.standardError = errorPipe

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let group = DispatchGroup()
                    final class DataBox: @unchecked Sendable { var data = Data() }
                    let outBox = DataBox()
                    let errBox = DataBox()

                    do {
                        try box.process.run()
                    } catch {
                        continuation.resume(throwing: error)
                        return
                    }

                    if let inputPipe, let stdinData {
                        group.enter()
                        DispatchQueue.global(qos: .userInitiated).async {
                            defer {
                                try? inputPipe.fileHandleForWriting.close()
                                group.leave()
                            }
                            try? inputPipe.fileHandleForWriting.write(contentsOf: stdinData)
                        }
                    }

                    group.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        outBox.data = outputPipe.fileHandleForReading.readDataToEndOfFile()
                        group.leave()
                    }
                    group.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        errBox.data = errorPipe.fileHandleForReading.readDataToEndOfFile()
                        group.leave()
                    }

                    box.process.waitUntilExit()
                    group.wait()

                    if box.process.terminationStatus != 0 {
                        let errorOutput = String(data: errBox.data, encoding: .utf8) ?? "Unknown error"
                        continuation.resume(throwing: NSError(
                            domain: errorDomain,
                            code: Int(box.process.terminationStatus),
                            userInfo: [NSLocalizedDescriptionKey: errorOutput]
                        ))
                        return
                    }

                    let output = String(data: outBox.data, encoding: .utf8) ?? ""
                    continuation.resume(returning: output.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
        } onCancel: {
            if box.process.isRunning {
                box.process.terminate()
            }
        }
    }
#endif

    /// Get the sdef (AppleScript dictionary) for DOpus.
    /// This defines all scriptable commands exposed to AppleScript.
    package nonisolated func getScriptingDictionary() -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE dictionary SYSTEM "file://localhost/System/Library/DTDs/sdef.dtd">
        <dictionary title="DOpus Scripting">
            <suite name="DOpus Suite" code="DOpS" description="Commands for DOpus file manager">

                <!-- File operations -->
                <command name="copy files" code="DOpScopy" description="Copy selected files">
                    <parameter name="to" code="kfil" type="file" description="Destination folder"/>
                </command>

                <command name="move files" code="DOpSmove" description="Move selected files">
                    <parameter name="to" code="kfil" type="file" description="Destination folder"/>
                </command>

                <command name="delete files" code="DOpSdele" description="Delete selected files">
                    <parameter name="secure" code="scur" type="boolean" optional="yes" description="Securely delete"/>
                </command>

                <command name="make directory" code="DOpSmkdi" description="Create new directory">
                    <parameter name="at path" code="kfil" type="file" description="Parent directory"/>
                    <parameter name="named" code="pnam" type="text" description="Directory name"/>
                </command>

                <!-- Navigation -->
                <command name="navigate" code="DOpSnavi" description="Navigate to path">
                    <parameter name="to" code="kfil" type="file" description="Target path"/>
                    <parameter name="pane" code="pane" type="integer" optional="yes" description="Pane number (1 or 2)"/>
                </command>

                <!-- Search -->
                <command name="search files" code="DOpSsrch" description="Search for files">
                    <parameter name="query" code="qury" type="text" description="Search query"/>
                    <parameter name="in" code="kfil" type="file" optional="yes" description="Search scope"/>
                </command>

            </suite>
        </dictionary>
        """
    }
}
