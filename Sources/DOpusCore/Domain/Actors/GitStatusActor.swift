import Foundation

/// Queries Git working-tree status for files in a directory.
/// Returns statuses keyed by canonical absolute file URL. Degrades gracefully
/// (empty result) when git is unavailable or the path isn't a repo.
package actor GitStatusActor {
    package init() {}

    /// Fetch status for every changed file under `directory`'s repository.
    /// Keys are absolute URLs; unchanged files are omitted.
    package func getStatuses(in directory: URL) async -> [URL: GitStatus] {
        guard let toplevel = await repositoryRoot(for: directory) else { return [:] }
        guard let outputData = try? await runGit(
            ["status", "--porcelain=v1", "-z", "--", "."],
            workingDirectory: directory
        ) else { return [:] }
        return Self.parsePorcelainZ(outputData, repoRoot: toplevel)
    }

    /// Whether `directory` lives inside a Git repository.
    package func isRepository(_ directory: URL) async -> Bool {
        await repositoryRoot(for: directory) != nil
    }

    // MARK: - Private

    private func repositoryRoot(for directory: URL) async -> URL? {
        guard let outputData = try? await runGit(
            ["rev-parse", "--show-toplevel"],
            workingDirectory: directory
        ), let output = String(data: outputData, encoding: .utf8) else { return nil }
        let path = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL
    }

    private func runGit(_ args: [String], workingDirectory: URL) async throws -> Data {
#if !os(macOS)
        throw GitError.unsupportedPlatform
#else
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
        box.process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        box.process.arguments = args
        box.process.currentDirectoryURL = workingDirectory
        box.process.standardInput = FileHandle.nullDevice

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        box.process.standardOutput = outputPipe
        box.process.standardError = errorPipe

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    let group = DispatchGroup()
                    final class DataBox: @unchecked Sendable { var data = Data() }
                    let outBox = DataBox()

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
                    DispatchQueue.global(qos: .utility).async {
                        outBox.data = outputPipe.fileHandleForReading.readDataToEndOfFile()
                        group.leave()
                    }
                    group.enter()
                    DispatchQueue.global(qos: .utility).async {
                        _ = errorPipe.fileHandleForReading.readDataToEndOfFile()
                        group.leave()
                    }

                    box.process.waitUntilExit()
                    group.wait()

                    guard box.process.terminationStatus == 0 else {
                        continuation.resume(throwing: GitError.commandFailed(box.process.terminationStatus))
                        return
                    }
                    continuation.resume(returning: outBox.data)
                }
            }
        } onCancel: {
            box.cancel()
        }
#endif
    }

    package static func parsePorcelainZ(_ data: Data, repoRoot: URL) -> [URL: GitStatus] {
        var statuses: [URL: GitStatus] = [:]
        let canonicalRoot = repoRoot.resolvingSymlinksInPath().standardizedFileURL
        let records = data.split(separator: 0, omittingEmptySubsequences: true)
        var index = 0

        while index < records.count {
            let record = records[index]
            index += 1
            guard let entry = String(data: Data(record), encoding: .utf8), entry.count >= 4 else {
                continue
            }
            let code = String(entry.prefix(2))
            let path = String(entry.dropFirst(3))
            // For rename ('R') or copy ('C') in -z format, the next NUL-delimited field is the original path.
            let firstChar = code.first
            if (firstChar == "R" || firstChar == "C") && index < records.count {
                index += 1
            }

            let fileURL = canonicalRoot.appendingPathComponent(path).standardizedFileURL
            statuses[fileURL] = status(forCode: code)
        }

        return statuses
    }

    /// Map a two-character porcelain status code to a `GitStatus`.
    package static func status(forCode code: String) -> GitStatus {
        let chars = Array(code)
        guard chars.count >= 2 else { return .unmodified }
        let staging = chars[0]
        let working = chars[1]

        if staging == "U" || working == "U" || (staging == "A" && working == "A") || (staging == "D" && working == "D") {
            return .conflicted
        }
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
