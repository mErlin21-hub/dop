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
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-"]

        let inputPipe = Pipe()
        let outputPipe = Pipe()
        let errorPipe = Pipe()

        process.standardInput = inputPipe
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        try process.run()

        // Write script to stdin
        if let scriptData = script.data(using: .utf8) {
            inputPipe.fileHandleForWriting.write(scriptData)
        }
        inputPipe.fileHandleForWriting.closeFile()

        process.waitUntilExit()

        let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: outputData, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 {
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let errorOutput = String(data: errorData, encoding: .utf8) ?? "Unknown error"
            throw NSError(domain: "AppleScriptError", code: Int(process.terminationStatus), userInfo: [
                NSLocalizedDescriptionKey: errorOutput
            ])
        }

        return output.trimmingCharacters(in: .whitespacesAndNewlines)
#endif
    }

    /// Execute a JXA (JavaScript for Automation) script and return result.
    package func executeJXA(_ script: String) async throws -> String {
#if !os(macOS)
        throw NSError(domain: "JXAError", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "JXA is only supported on macOS"
        ])
#else
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-"]

        let inputPipe = Pipe()
        let outputPipe = Pipe()
        let errorPipe = Pipe()

        process.standardInput = inputPipe
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        try process.run()

        if let scriptData = script.data(using: .utf8) {
            inputPipe.fileHandleForWriting.write(scriptData)
        }
        inputPipe.fileHandleForWriting.closeFile()

        process.waitUntilExit()

        let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: outputData, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 {
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let errorOutput = String(data: errorData, encoding: .utf8) ?? "Unknown error"
            throw NSError(domain: "JXAError", code: Int(process.terminationStatus), userInfo: [
                NSLocalizedDescriptionKey: errorOutput
            ])
        }

        return output.trimmingCharacters(in: .whitespacesAndNewlines)
#endif
    }

    /// Run a shell command and capture output.
    package func executeShellCommand(_ command: String, shell: String = "/bin/zsh") async throws -> String {
#if !os(macOS)
        throw NSError(domain: "ShellError", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "Shell command execution is only supported on macOS"
        ])
#else
        let process = Process()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = ["-c", command]

        let outputPipe = Pipe()
        let errorPipe = Pipe()

        process.standardOutput = outputPipe
        process.standardError = errorPipe

        try process.run()
        process.waitUntilExit()

        let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: outputData, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 {
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let errorOutput = String(data: errorData, encoding: .utf8) ?? "Unknown error"
            throw NSError(domain: "ShellError", code: Int(process.terminationStatus), userInfo: [
                NSLocalizedDescriptionKey: errorOutput
            ])
        }

        return output.trimmingCharacters(in: .whitespacesAndNewlines)
#endif
    }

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
