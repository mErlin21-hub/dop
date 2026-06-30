import Foundation
import OSLog

actor GitStatusActor: Sendable {
    private let logger = Logger(subsystem: "com.dopus.app", category: "GitStatusActor")
    
    enum GitStatus: String, Sendable {
        case untracked      // new file, not staged
        case modified       // tracked but modified
        case staged         // changes staged for commit
        case unmodified     // tracked and unchanged
        case conflicted     // merge conflict
        case ignored        // in .gitignore
        case deleted        // deleted in working tree
        case renamed        // renamed
        case typeChanged    // type changed (symlink ↔ file)
    }
    
    enum GitError: Error, Sendable {
        case gitNotFound
        case notARepository
        case executionFailed(String)
        case parsingFailed(String)
    }
    
    nonisolated func getStatus(for url: URL) async throws -> GitStatus {
        let status = try await executeGitStatus(for: url)
        return parseGitStatus(status)
    }
    
    nonisolated func getStatuses(in directory: URL) async throws -> [URL: GitStatus] {
        do {
            let (output, _) = try await executeGitCommand(
                ["-C", directory.path, "status", "--porcelain"],
                workingDirectory: directory
            )
            return parseGitStatusBatch(output, baseURL: directory)
        } catch {
            logger.error("Git status batch failed: \(error.localizedDescription)")
            return [:]  // Return empty map on error (graceful degradation)
        }
    }
    
    nonisolated func isRepository(_ url: URL) async -> Bool {
        let gitDir = url.appendingPathComponent(".git")
        return FileManager.default.fileExists(atPath: gitDir.path)
    }
    
    // MARK: - Private Implementation
    
    nonisolated private func executeGitStatus(for url: URL) async throws -> String {
        // Check if file is in a git repo by checking for .git directory up the tree
        var searchPath = url
        var foundRepo = false
        
        for _ in 0..<10 {  // Check up to 10 levels
            let gitDir = searchPath.appendingPathComponent(".git")
            if FileManager.default.fileExists(atPath: gitDir.path) {
                foundRepo = true
                break
            }
            let parent = searchPath.deletingLastPathComponent()
            if parent == searchPath { break }  // reached root
            searchPath = parent
        }
        
        guard foundRepo else { throw GitError.notARepository }
        
        let (output, _) = try await executeGitCommand(
            ["-C", searchPath.path, "status", "--porcelain", url.path],
            workingDirectory: searchPath
        )
        return output
    }
    
    nonisolated private func executeGitCommand(
        _ args: [String],
        workingDirectory: URL
    ) async throws -> (output: String, error: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = args
        process.currentDirectoryURL = workingDirectory
        
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        
        do {
            try process.run()
            process.waitUntilExit()
            
            let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            
            let output = String(data: outputData, encoding: .utf8) ?? ""
            let error = String(data: errorData, encoding: .utf8) ?? ""
            
            guard process.terminationStatus == 0 else {
                throw GitError.executionFailed(error)
            }
            
            return (output.trimmingCharacters(in: .whitespacesAndNewlines), error)
        } catch {
            throw GitError.gitNotFound
        }
    }
    
    nonisolated private func parseGitStatus(_ output: String) -> GitStatus {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return .unmodified }
        
        let statusCodes = trimmed.prefix(2)
        let staging = Array(statusCodes)[0]
        let working = Array(statusCodes)[1]
        
        // Merge conflict
        if statusCodes.contains("U") || statusCodes.contains("D") { return .conflicted }
        
        // Untracked
        if staging == "?" && working == "?" { return .untracked }
        
        // Staged
        if staging != " " { return .staged }
        
        // Modified in working tree
        if working != " " { return .modified }
        
        // Ignored
        if staging == "!" { return .ignored }
        
        return .unmodified
    }
    
    nonisolated private func parseGitStatusBatch(
        _ output: String,
        baseURL: URL
    ) -> [URL: GitStatus] {
        var statuses: [URL: GitStatus] = [:]
        
        let lines = output.split(separator: "\n", omittingEmptySubsequences: true)
        for line in lines {
            guard line.count >= 3 else { continue }
            
            let statusCode = String(line.prefix(2))
            let filePath = String(line.dropFirst(3))
            
            let fileURL = baseURL.appendingPathComponent(filePath)
            let status = parseGitStatusCode(statusCode)
            statuses[fileURL] = status
        }
        
        return statuses
    }
    
    nonisolated private func parseGitStatusCode(_ code: String) -> GitStatus {
        guard code.count >= 2 else { return .unmodified }
        let staging = code.prefix(1)
        let working = code.dropFirst(1).prefix(1)
        
        if code.contains("U") || code.contains("D") { return .conflicted }
        if staging == "?" { return .untracked }
        if staging != " " { return .staged }
        if working != " " { return .modified }
        if staging == "!" { return .ignored }
        
        return .unmodified
    }
}
