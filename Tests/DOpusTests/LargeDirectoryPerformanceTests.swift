import Foundation
import XCTest
@testable import DOpusCore

final class LargeDirectoryPerformanceTests: XCTestCase {

    func testTenThousandFilesListAndDisplayUnderBudget() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusPerf10k-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        for i in 0..<10_000 {
            let path = dir.appendingPathComponent("file_\(i).txt").path
            FileManager.default.createFile(atPath: path, contents: nil)
        }

        let start = ContinuousClock.now
        let fs = FileSystemActor()
        let entries = try await fs.listDirectory(dir)
        let elapsed = ContinuousClock.now - start

        XCTAssertEqual(entries.count, 10_000)
        XCTAssertLessThan(elapsed, .seconds(5), "Listing 10k files took too long: \(elapsed)")
    }
}
