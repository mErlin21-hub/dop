import SwiftUI

struct ContentView: View {
    private let fileSystem: FileSystemActor

    @StateObject private var leftPane: PaneViewModel
    @StateObject private var rightPane: PaneViewModel

    @State private var progress: CopyProgress?
    @State private var copyTask: Task<Void, Never>?
    @State private var operationError: String?
    @State private var operationLog: [String] = []
    @StateObject private var systemStats = SystemStatsViewModel()

    init() {
        let fs = FileSystemActor()
        self.fileSystem = fs
        _leftPane = StateObject(wrappedValue: PaneViewModel(initialPath: FileManager.default.homeDirectoryForCurrentUser.path, fileSystem: fs))
        _rightPane = StateObject(wrappedValue: PaneViewModel(initialPath: FileManager.default.homeDirectoryForCurrentUser.path, fileSystem: fs))
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                FileListPaneView(title: "Left Pane", viewModel: leftPane)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                FileListPaneView(title: "Right Pane", viewModel: rightPane)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 12) {
                Button("Copy Selected Left → Right") {
                    startCopyLeftToRight()
                }
                .disabled(leftPane.selectedIDs.isEmpty || copyTask != nil)

                if copyTask != nil {
                    Button("Cancel") {
                        copyTask?.cancel()
                    }
                    .keyboardShortcut(.escape, modifiers: [])
                }

                Spacer()
            }

            HStack(spacing: 12) {
                Text(systemStats.cpuText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(systemStats.memoryText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }

            if let progress {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: progress.fraction)
                    Text("Copying \(progress.currentName) (\(progress.completedItems)/\(progress.totalItems))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !operationLog.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Operation Log")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(operationLog.suffix(8), id: \.self) { line in
                                Text(line)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(maxHeight: 96)
                }
            }

            if let operationError {
                Text(operationError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(16)
        .task {
            await leftPane.load()
            await rightPane.load()
            systemStats.start()
        }
        .onDisappear {
            systemStats.stop()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 4)
    }

    private func startCopyLeftToRight() {
        operationError = nil
        progress = nil
        operationLog.removeAll(keepingCapacity: true)

        let sources = leftPane.selectedURLs()
        guard !sources.isEmpty else { return }

        let destination = rightPane.currentURL
        operationLog.append("Start: \(sources.count) item(s) -> \(destination.path)")

        copyTask = Task {
            do {
                let stream = await fileSystem.copyItems(sources, to: destination)
                for try await update in stream {
                    progress = update
                    operationLog.append("Copied: \(update.currentName) (\(update.completedItems)/\(update.totalItems))")
                }
                await rightPane.load()
                operationLog.append("Completed: copy finished")
            } catch is CancellationError {
                operationError = "Copy cancelled"
                operationLog.append("Cancelled: by user")
            } catch {
                operationError = error.localizedDescription
                operationLog.append("Error: \(error.localizedDescription)")
            }
            copyTask = nil
        }
    }
}
