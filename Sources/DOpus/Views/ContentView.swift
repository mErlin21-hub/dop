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
    @State private var debugBridgeStatus = "Debug Bridge: starting"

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
                Text(debugBridgeStatus)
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
            await configureDebugBridge()
        }
        .onDisappear {
            systemStats.stop()
            Task { await DebugBridgeServer.shared.stop() }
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
        Task {
            await DebugEventLogger.shared.log(
                category: "copy",
                action: "start",
                payload: [
                    "count": String(sources.count),
                    "destination": destination.path
                ]
            )
        }

        copyTask = Task {
            do {
                let stream = await fileSystem.copyItems(sources, to: destination)
                for try await update in stream {
                    progress = update
                    operationLog.append("Copied: \(update.currentName) (\(update.completedItems)/\(update.totalItems))")
                    await DebugEventLogger.shared.log(
                        category: "copy",
                        action: "progress",
                        payload: [
                            "file": update.currentName,
                            "completed": String(update.completedItems),
                            "total": String(update.totalItems)
                        ]
                    )
                }
                await rightPane.load()
                operationLog.append("Completed: copy finished")
                await DebugEventLogger.shared.log(category: "copy", action: "completed")
            } catch is CancellationError {
                operationError = "Copy cancelled"
                operationLog.append("Cancelled: by user")
                await DebugEventLogger.shared.log(category: "copy", action: "cancelled")
            } catch {
                operationError = error.localizedDescription
                operationLog.append("Error: \(error.localizedDescription)")
                await DebugEventLogger.shared.log(
                    category: "copy",
                    action: "error",
                    payload: ["message": error.localizedDescription]
                )
            }
            copyTask = nil
        }
    }

    @MainActor
    private func configureDebugBridge() async {
        DebugBridgeServer.shared.configure(
            stateProvider: {
                let logPath = await DebugEventLogger.shared.logPath()
                return [
                    "leftPath": self.leftPane.currentURL.path,
                    "rightPath": self.rightPane.currentURL.path,
                    "leftSelected": String(self.leftPane.selectedIDs.count),
                    "rightSelected": String(self.rightPane.selectedIDs.count),
                    "copyRunning": self.copyTask == nil ? "false" : "true",
                    "logPath": logPath
                ]
            },
            commandHandler: { request in
                switch request.command {
                case "openPath":
                    guard let pane = request.pane, let path = request.path else {
                        return "openPath requires pane and path"
                    }
                    let url = URL(fileURLWithPath: path)
                    if pane.lowercased() == "left" {
                        Task { await self.leftPane.navigate(to: url) }
                        return "ok: left pane navigating"
                    }
                    if pane.lowercased() == "right" {
                        Task { await self.rightPane.navigate(to: url) }
                        return "ok: right pane navigating"
                    }
                    return "unknown pane: \(pane)"

                case "copy":
                    self.startCopyLeftToRight()
                    return "ok: copy started"

                default:
                    return "unknown command: \(request.command)"
                }
            }
        )

        await DebugBridgeServer.shared.start(port: 8787)
        let logPath = await DebugEventLogger.shared.logPath()
        debugBridgeStatus = "Debug Bridge: localhost:8787 | log: \(logPath)"
    }
}
