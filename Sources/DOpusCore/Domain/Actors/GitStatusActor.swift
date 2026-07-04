import Foundation
import OSLog

/// Queries Git working-tree status for files in a directory.
/// Returns statuses keyed by absolute file URL. Degrades gracefully
/// (empty result) when git is unavailable or the path isn't a repo.
package actor GitStatusActor {
    private let logger = Logger(subsystem: "com.dopus.app", category: "GitStatusActor")

    package init() {}

    /// Fetch status for every changed file under `directory`'s repository.
    /// Keys are absolute URLs; unchanged files are omitted.
    package func getStatuses(in directory: URL) async -> [URL: GitStatus] {
        guard let toplevel = await repositoryRoot(for: directory) else { return [:] }
        guard let output = try? await runGit(
            ["-C", directory.path, "status", "--porcelain"],
            workingDirectory: directory
        ) else { return [:] }
        return parsePorcelain(output, repoRoot: toplevel)
    }

    /// Whether `directory` lives inside a Git repository.
    package func isRepository(_ directory: URL) async -> Bool {
        await repositoryRoot(for: directory) != nil
    }

    // MARK: - Private

    private func repositoryRoot(for directory: URL) async -> URL? {
        guard let output = try? await runGit(
            ["-C", directory.path, "rev-parse", "--show-toplevel"],
            workingDirectory: directory
        ) else { return nil }
        let path = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : URL(fileURLWithPath: path)
    }

    private func runGit(_ args: [String], workingDirectory: URL) async throws -> String {
#if !os(macOS)
        throw GitError.unsupportedPlatform
#else
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = args
        process.currentDirectoryURL = workingDirectory

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        try process.run()
        let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
        _ = errorPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw GitError.commandFailed(process.terminationStatus)
        }
        return String(data: outputData, encoding: .utf8) ?? ""
#endif
    }

    private func parsePorcelain(_ output: String, repoRoot: URL) -> [URL: GitStatus] {
        var statuses: [URL: GitStatus] = [:]
        for line in output.split(separator: "\n", omittingEmptySubsequences: true) {
            guard line.count >= 4 else { continue }
            let code = String(line.prefix(2))
            // Porcelain format: "XY <path>"; path may be quoted or use "->" for renames.
            var path = String(line.dropFirst(3))
            if let arrow = path.range(of: " -> ") {
                path = String(path[arrow.upperBound...])  // use rename destination
            }
            path = path.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let fileURL = repoRoot.appendingPathComponent(path).standardizedFileURL
            statuses[fileURL] = Self.status(forCode: code)
        }
        return statuses
    }

    /// Map a two-character porcelain status code to a `GitStatus`.
    static func status(forCode code: String) -> GitStatus {
        let chars = Array(code)
        guard chars.count >= 2 else { return .unmodified }
        let staging = chars[0]
        let working = chars[1]

        if staging == "U" || working == "U" { return .conflicted }
        if staging == "?" && working == "?" { return .untracked }
        if staging == "!" && working == "!" { return .ignored }
        if staging == "R" || working == "R" { return .renamed }
        if staging == "D" || working == "D" { return .deleted }
        if staging == "T" || working == "T" { return .typeChanged }
        if staging != " " { return .staged }
        if working != " " { return .modified }
        return .unmodified
    }

    enum GitError: Error, Sendable {
        case commandFailed(Int32)
        case unsupportedPlatform
    }
}
