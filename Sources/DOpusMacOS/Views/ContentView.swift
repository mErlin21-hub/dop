import DOpusCore
import SwiftUI
import AppKit
import OSLog
import UniformTypeIdentifiers

struct ContentView: View {
    private enum PaneSide: String {
        case left
        case right
    }

    private let fileSystem: FileSystemActor
    private let commandEngine = CommandEngineActor()

    @StateObject private var leftTabs: TabbedPane
    @StateObject private var rightTabs: TabbedPane

    @AppStorage("settings.showFavorites") private var showFavorites: Bool = true

    @StateObject private var opsQueue = OperationsQueue()
    @State private var drawerExpanded = false
    @ObservedObject private var shellVars = CoreShellVariablesStore.shared
    @ObservedObject private var fileTypeRules = CoreFileTypeRulesStore.shared
#if DEBUG
    @State private var debugBridgeStatus = DebugRuntime.enabled ? "Debug Bridge: starting" : "Debug Bridge: disabled"
#endif
    @State private var selectedConflictPolicy: ConflictPolicy = .ask
    @State private var showConflictResolver = false
    @State private var pendingTransfer: PendingTransfer?
    @State private var activePane: PaneSide = .left
    @State private var showNetworkBrowser = false
    @State private var showHotlist = false
    @State private var showCompareSheet = false
    @State private var compareLeftURL: URL?
    @State private var compareRightURL: URL?
    @State private var batchRenameURLs: [URL]?
    @State private var lastBatchRenameRecord: BatchRenameRecord?
    @State private var inspectingURL: URL?
    @State private var viewingEntry: FileEntry?
    @State private var diffPair: DiffFilePair?
    @State private var splitCombineTarget: SplitCombineTarget?
    @State private var tableFocusToken: Int = 0
    @State private var keyMonitor: Any?
    @State private var mouseMonitor: Any?
    @State private var hostWindowBox = WeakWindowBox()
    @State private var leftPaneBox = WeakViewBox()
    @State private var rightPaneBox = WeakViewBox()
    @State private var leftTableBox = WeakViewBox()
    @State private var rightTableBox = WeakViewBox()

    @AppStorage("settings.showOperationLog") private var showOperationLog = true
    @AppStorage("settings.showSystemStatusFooter") private var showSystemStatusFooter = true
    @AppStorage("settings.showCommandBar") private var showCommandBar = false
    @AppStorage("settings.defaultConflictPolicy") private var defaultConflictPolicy = ConflictPolicy.ask.rawValue
    @AppStorage("settings.confirmMoveToTrash") private var confirmMoveToTrash = true
    @AppStorage("settings.verifyCopyChecksum") private var verifyCopyChecksum = false
    @AppStorage("settings.sequentialTransfers") private var sequentialTransfers = false
    @AppStorage("settings.transferSpeedLimitMBps") private var transferSpeedLimitMBps = 0

    init() {
        let fs = FileSystemActor()
        self.fileSystem = fs
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        _leftTabs = StateObject(wrappedValue: TabbedPane(initialPath: home, fileSystem: fs, paneLabel: "left"))
        _rightTabs = StateObject(wrappedValue: TabbedPane(initialPath: home, fileSystem: fs, paneLabel: "right"))
    }

    private var batchRenameBinding: Binding<Bool> {
        Binding(
            get: { batchRenameURLs != nil },
            set: { if !$0 { batchRenameURLs = nil } }
        )
    }

    private var inspectingBinding: Binding<Bool> {
        Binding(
            get: { inspectingURL != nil },
            set: { if !$0 { inspectingURL = nil } }
        )
    }

    var body: some View {
        applySheets(
            VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                if showFavorites {
                    FavoritesSidebarView(
                        onNavigate: { path in
                            Task {
                                await activeSelectedPane.navigate(to: URL(fileURLWithPath: path))
                                focusActivePaneTable()
                            }
                        },
                        activePath: activeFavoritePath
                    )
                    Divider()
                }

                HStack(alignment: .top, spacing: 10) {
                    paneCard(tabs: leftTabs, side: .left)
                    paneCard(tabs: rightTabs, side: .right)
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(NSColor.windowBackgroundColor))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showCommandBar {
                Divider()
                CommandPromptBarView(
                    directoryName: activeSelectedPane.currentURL.lastPathComponent,
                    selectedFilename: activeSelectedPane.selectedEntry?.name,
                    onRunCommand: { cmd in
                        handleShellCommand(template: cmd, label: cmd, openInTerminal: false)
                    },
                    onEscape: {
                        focusActivePaneTable()
                    }
                )
            }

            Divider()

            ButtonBarView(onCommand: handleCommand)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(NSColor.windowBackgroundColor))

            OperationsFooterView(
                queue: opsQueue,
                isExpanded: $drawerExpanded,
                showOperationLog: showOperationLog
            )

            if showSystemStatusFooter {
                Divider()
                HStack(spacing: 10) {
                    DriveStripView(
                        onNavigate: { url in
                            Task {
                                await activeSelectedPane.navigate(to: url)
                                focusActivePaneTable()
                            }
                        },
                        onParent: {
                            activeSelectedPane.dispatch(.navigateUp)
                            focusActivePaneTable()
                        }
                    )
                    Spacer(minLength: 12)
                    SystemStatsReadoutView()
#if DEBUG
                    Text(debugBridgeStatus)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
#endif
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Color(NSColor.windowBackgroundColor))
            }
        }
        .task {
            opsQueue.sequentialQueueEnabled = sequentialTransfers
            if let configured = ConflictPolicy(rawValue: defaultConflictPolicy) {
                selectedConflictPolicy = configured
            }
            await configureIPCServer()
            await leftTabs.active.load()
            await rightTabs.active.load()
            focusActivePaneTable(ensureSelection: true)
#if DEBUG
            if DebugRuntime.enabled {
                await configureDebugBridge()
            }
#endif
        }
        .background(HostWindowAnchor(windowBox: hostWindowBox, viewBox: nil))
        .onDisappear {
            removeKeyMonitor()
            AppleScriptCommandRouter.shared.handlers = nil
            leftTabs.cleanupAll()
            rightTabs.cleanupAll()
            Task { await DOpusIPCServer.shared.stop() }
#if DEBUG
            Task { await DebugBridgeServer.shared.stop() }
#endif
        }
        .onAppear {
            installKeyMonitorIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: .dopusNavigateIntent)) { note in
            guard let path = note.userInfo?["path"] as? String else { return }
            let url = URL(fileURLWithPath: path)
            let pane = note.userInfo?["pane"] as? String
            let targetSide: PaneSide
            switch pane {
            case "left":  targetSide = .left
            case "right": targetSide = .right
            default:      targetSide = activePane
            }
            activePane = targetSide
            let target = targetSide == .right ? rightTabs : leftTabs
            Task {
                await target.active.navigate(to: url)
                focusActivePaneTable()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dopusOpenNetworkBrowser)) { _ in
            showNetworkBrowser = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .dopusOpenHotlist)) { _ in
            showHotlist = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .dopusToggleBranchView)) { _ in
            let pane = activeSelectedPane
            guard !pane.isInsideArchive else { return }
            Task {
                await pane.toggleBranchView()
                focusActivePaneTable()
            }
        }
        .onChange(of: sequentialTransfers) { _, newValue in
            opsQueue.sequentialQueueEnabled = newValue
        }
        .onReceive(NotificationCenter.default.publisher(for: .dopusCompareFiles)) { _ in
            guard !leftTabs.active.isInsideArchive, !rightTabs.active.isInsideArchive,
                  let left = leftTabs.active.selectedEntry, !left.isDirectory,
                  let right = rightTabs.active.selectedEntry, !right.isDirectory else {
                activeSelectedPane.errorMessage = "Select one file in each pane to compare."
                return
            }
            diffPair = DiffFilePair(leftURL: left.url, rightURL: right.url)
        }
        .onReceive(NotificationCenter.default.publisher(for: .dopusOpenCompare)) { _ in
            compareLeftURL = leftTabs.active.currentURL
            compareRightURL = rightTabs.active.currentURL
            showCompareSheet = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .dopusOpenBatchRename)) { _ in
            openBatchRenameForActivePane()
        }
        .onReceive(NotificationCenter.default.publisher(for: .dopusOpenInspector)) { _ in
            if activeSelectedPane.isInsideArchive {
                if let archiveURL = activeSelectedPane.archiveURL {
                    inspectingURL = archiveURL
                }
            } else if let entry = activeSelectedPane.selectedEntry {
                inspectingURL = entry.url
            } else {
                inspectingURL = activeSelectedPane.currentURL
            }
        }
        .onChange(of: opsQueue.isEmpty) { _, isEmpty in
            if isEmpty { drawerExpanded = false }
        }
        .onChange(of: defaultConflictPolicy) { _, newValue in
            if let policy = ConflictPolicy(rawValue: newValue) {
                selectedConflictPolicy = policy
            }
        }
        .onChange(of: leftTabs.active.selectedIDs) { _, _ in
            leftTabs.active.logSelectionIfChanged(label: "left")
            if activePane == .left {
                QuickLookController.shared.updateSelectionIfVisible(urls: leftTabs.active.selectedURLs())
            }
        }
        .onChange(of: rightTabs.active.selectedIDs) { _, _ in
            rightTabs.active.logSelectionIfChanged(label: "right")
            if activePane == .right {
                QuickLookController.shared.updateSelectionIfVisible(urls: rightTabs.active.selectedURLs())
            }
        }
        )
    }

    @ViewBuilder
    private func applySheets<Content: View>(_ content: Content) -> some View {
        content
        .sheet(item: $viewingEntry) { entry in
            FileViewerSheet(
                entry: entry,
                onClose: { viewingEntry = nil },
                onQuickLook: { QuickLookController.shared.toggle(urls: [entry.url]) }
            )
        }
        .sheet(item: $diffPair) { pair in
            FileDiffSheet(
                leftURL: pair.leftURL,
                rightURL: pair.rightURL,
                onClose: { diffPair = nil }
            )
        }
        .sheet(item: $splitCombineTarget) { target in
            FileSplitCombineSheet(
                targetURL: target.url,
                defaultOutputDirectory: inactiveSelectedPane.currentURL,
                onCompleted: {
                    let l = leftTabs.active
                    let r = rightTabs.active
                    Task {
                        if !l.isInsideArchive { await l.load() }
                        if !r.isInsideArchive { await r.load() }
                    }
                },
                onClose: { splitCombineTarget = nil }
            )
        }
        .sheet(isPresented: $showHotlist) {
            DirectoryHotlistView(
                onNavigate: { url in
                    Task {
                        await activeSelectedPane.navigate(to: url)
                        focusActivePaneTable()
                    }
                },
                onClose: {
                    showHotlist = false
                    focusActivePaneTable()
                }
            )
        }
        .sheet(isPresented: $showCompareSheet, onDismiss: {
            compareLeftURL = nil
            compareRightURL = nil
        }) {
            compareSheetContent
        }
        .sheet(isPresented: batchRenameBinding) {
            batchRenameSheetContent
        }
        .sheet(isPresented: inspectingBinding) {
            inspectorSheetContent
        }
        .alert("Resolve file conflicts", isPresented: $showConflictResolver, presenting: pendingTransfer) { pending in
            Button("Overwrite") {
                runTransfer(
                    mode: pending.mode,
                    sources: pending.sources,
                    destination: pending.destination,
                    policy: .overwrite,
                    sourcePane: pending.sourcePane,
                    destinationPane: pending.destinationPane
                )
            }
            Button("Skip") {
                runTransfer(
                    mode: pending.mode,
                    sources: pending.sources,
                    destination: pending.destination,
                    policy: .skip,
                    sourcePane: pending.sourcePane,
                    destinationPane: pending.destinationPane
                )
            }
            Button("Rename") {
                runTransfer(
                    mode: pending.mode,
                    sources: pending.sources,
                    destination: pending.destination,
                    policy: .rename,
                    sourcePane: pending.sourcePane,
                    destinationPane: pending.destinationPane
                )
            }
            Button("Cancel", role: .cancel) {
                pendingTransfer = nil
            }
        } message: { pending in
            Text("\(pending.conflicts) item(s) already exist in destination. Choose how to continue.")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showFavorites.toggle() }
                } label: {
                    Image(systemName: "sidebar.left")
                }
                .help("Toggle Favorites Sidebar (⌘B)")
                .accessibilityIdentifier("toolbar.toggleSidebar")
            }
            ToolbarItemGroup(placement: .automatic) {
                Button {
                    showNetworkBrowser.toggle()
                } label: {
                    Image(systemName: "network")
                }
                .help("Browse Network (⌘K)")
                .accessibilityIdentifier("toolbar.network")
                .popover(isPresented: $showNetworkBrowser, arrowEdge: .bottom) {
                    NetworkBrowserView(
                        onNavigate: { url in
                            Task {
                                await activeSelectedPane.navigate(to: url)
                                focusActivePaneTable()
                            }
                        },
                        onDismiss: {
                            showNetworkBrowser = false
                        }
                    )
                }

                Button {
                    showHotlist = true
                } label: {
                    Image(systemName: "bookmark.circle")
                }
                .help("Directory Hotlist (⌘J)")
                .accessibilityIdentifier("toolbar.hotlist")

                Button {
                    compareLeftURL = leftTabs.active.currentURL
                    compareRightURL = rightTabs.active.currentURL
                    showCompareSheet = true
                } label: {
                    Image(systemName: "rectangle.on.rectangle.angled")
                }
                .help("Compare & Sync Panes (⌘D)")
                .accessibilityIdentifier("toolbar.compare")

                Button {
                    toggleActivePane()
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                }
                .help("Switch Active Pane (Tab)")
                .accessibilityIdentifier("toolbar.switchPane")

                Button {
                    promptNewFolderInActivePane()
                } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .help("New Folder")
                .accessibilityIdentifier("toolbar.newFolder")

                Button {
                    Task { await activeSelectedPane.load() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("Refresh Active Pane")
                .accessibilityIdentifier("toolbar.refresh")
            }
        }
    }

    @ViewBuilder
    private var compareSheetContent: some View {
        let leftURL = compareLeftURL ?? leftTabs.active.currentURL
        let rightURL = compareRightURL ?? rightTabs.active.currentURL
        CompareSyncSheet(
            leftDir: leftURL,
            rightDir: rightURL,
            includeHidden: leftTabs.active.showHiddenFiles || rightTabs.active.showHiddenFiles,
            onSelectDifferences: { leftIDs, rightIDs in
                leftTabs.active.selectedIDs = leftIDs
                rightTabs.active.selectedIDs = rightIDs
            },
            onSyncLeftToRight: { urls in
                guard !urls.isEmpty else { return }
                runTransfer(
                    mode: .copy,
                    sources: urls,
                    destination: rightURL,
                    policy: .overwrite,
                    sourcePane: leftTabs.active,
                    destinationPane: rightTabs.active
                )
            },
            onSyncRightToLeft: { urls in
                guard !urls.isEmpty else { return }
                runTransfer(
                    mode: .copy,
                    sources: urls,
                    destination: leftURL,
                    policy: .overwrite,
                    sourcePane: rightTabs.active,
                    destinationPane: leftTabs.active
                )
            },
            onClose: {
                showCompareSheet = false
                compareLeftURL = nil
                compareRightURL = nil
            }
        )
    }

    @ViewBuilder
    private var batchRenameSheetContent: some View {
        if let urls = batchRenameURLs {
            BatchRenameSheet(
                urls: urls,
                lastRecord: lastBatchRenameRecord,
                onApply: { items in
                    do {
                        let record = try BatchRenameEngine.apply(items)
                        lastBatchRenameRecord = record
                        batchRenameURLs = nil
                        let pane = activeSelectedPane
                        Task { await pane.load() }
                        return nil
                    } catch {
                        return error.localizedDescription
                    }
                },
                onUndoLast: {
                    guard let record = lastBatchRenameRecord else { return nil }
                    do {
                        try BatchRenameEngine.undo(record)
                        lastBatchRenameRecord = nil
                        batchRenameURLs = nil
                        let pane = activeSelectedPane
                        Task { await pane.load() }
                        return nil
                    } catch {
                        return "Undo failed: \(error.localizedDescription)"
                    }
                },
                onCancel: { batchRenameURLs = nil }
            )
        }
    }

    @ViewBuilder
    private var inspectorSheetContent: some View {
        if let url = inspectingURL {
            FileInspectorSheet(
                url: url,
                onMetadataChanged: {
                    let pane = activeSelectedPane
                    Task { await pane.load() }
                },
                onClose: { inspectingURL = nil }
            )
        }
    }

    @ViewBuilder
    private func paneCard(tabs: TabbedPane, side: PaneSide) -> some View {
        let isActive = activePane == side
        VStack(spacing: 0) {
            Rectangle()
                .fill(isActive ? Color.accentColor : Color.clear)
                .frame(height: 2)
            TabBarView(
                tabs: tabs,
                isPaneActive: isActive,
                onActivate: {
                    activePane = side
                    focusActivePaneTable()
                }
            )
            Divider()
            FileListPaneView(
                title: "",
                viewModel: tabs.active,
                isActive: isActive,
                onActivate: { activePane = side },
                onDropProviders: { providers in handleDrop(providers: providers, to: side) },
                onOpenEntry: { entry in openEntry(entry, in: tabs.active) },
                onExtractToOtherPane: { archiveURL, entries in
                    let targetPane = side == .left ? rightTabs.active : leftTabs.active
                    if targetPane.isInsideArchive {
                        let dst = targetPane.archiveURL?.deletingLastPathComponent() ?? targetPane.currentURL
                        runArchiveExtraction(archiveURL: archiveURL, entries: entries, destination: dst, destinationPane: targetPane)
                    } else {
                        runArchiveExtraction(archiveURL: archiveURL, entries: entries, destination: targetPane.currentURL, destinationPane: targetPane)
                    }
                },
                onExtractHere: { archiveURL, entries in
                    let parent = archiveURL.deletingLastPathComponent()
                    let pane = tabs.active
                    runArchiveExtraction(archiveURL: archiveURL, entries: entries, destination: parent, destinationPane: pane.isInsideArchive ? nil : pane)
                },
                onQuickLook: { entry in
                    QuickLookController.shared.toggle(urls: [entry.url])
                },
                onViewFile: { entry in
                    viewingEntry = entry
                },
                onGetInfo: { entry in
                    guard !tabs.active.isInsideArchive else { return }
                    inspectingURL = entry.url
                },
                onBatchRename: { urls in
                    guard !tabs.active.isInsideArchive else { return }
                    batchRenameURLs = urls
                },
                onCalculateFolderSizes: { dirs in
                    let pane = tabs.active
                    Task { await pane.calculateFolderSizes(for: dirs) }
                },
                onSplitCombine: { entry in
                    guard !tabs.active.isInsideArchive, !entry.isDirectory else { return }
                    splitCombineTarget = SplitCombineTarget(url: entry.url)
                },
                focusToken: tableFocusToken,
                onRequestTableFocus: { focusActivePaneTable() },
                tableViewBox: side == .left ? leftTableBox : rightTableBox
            )
            .id(tabs.active.id)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(HostWindowAnchor(windowBox: nil, viewBox: side == .left ? leftPaneBox : rightPaneBox))
        .background(Color(NSColor.controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(
                    isActive ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.10),
                    lineWidth: isActive ? 1.5 : 1
                )
        )
        .shadow(color: Color.black.opacity(isActive ? 0.12 : 0.05), radius: 4, y: 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("pane.\(side.rawValue)")
    }

    private func startTransfer(mode: TransferMode) {
        Task { await executeTransfer(mode: mode) }
    }

    @MainActor
    private func executeTransfer(mode: TransferMode) async {
        let (sourcePane, destinationPane) = directionalPanes()

        if destinationPane.isInsideArchive {
            let sources = sourcePane.selectedURLs()
            guard !sources.isEmpty else { return }
            if destinationPane.isInsideWritableZip && mode == .copy && !sourcePane.isInsideArchive {
                runAddToZip(sources: sources, zipPane: destinationPane)
                return
            }
            recordTransferFailure(
                mode: mode,
                sources: sources,
                destination: destinationPane.archiveURL ?? destinationPane.currentURL,
                message: destinationPane.isInsideWritableZip
                    ? "Use Copy (F5) to add local files into an open .zip archive."
                    : "Cannot copy or move directly into a read-only archive."
            )
            return
        }

        if sourcePane.isInsideArchive, let archiveURL = sourcePane.archiveURL {
            if mode == .move {
                recordTransferFailure(
                    mode: .move,
                    sources: sourcePane.selectedURLs(),
                    destination: destinationPane.currentURL,
                    message: "Archives are read-only. Use Copy (F5) to extract."
                )
                return
            }
            let selected = sourcePane.selectedArchiveEntries()
            guard !selected.isEmpty else { return }
            runArchiveExtraction(
                archiveURL: archiveURL,
                entries: selected,
                destination: destinationPane.currentURL,
                destinationPane: destinationPane
            )
            return
        }

        let sources = sourcePane.selectedURLs()
        guard !sources.isEmpty else { return }

        let destination = destinationPane.currentURL
        if hasSameDirectoryConflict(sources: sources, destination: destination) {
            recordTransferFailure(
                mode: mode,
                sources: sources,
                destination: destination,
                message: "Source and destination are the same folder. Choose a different destination pane."
            )
            return
        }

        let conflictURLs = await fileSystem.conflicts(sources, in: destination)
        let conflicts = conflictURLs.count

        await DebugEventLogger.shared.log(
            category: mode.rawValue,
            action: "start",
            payload: [
                "count": String(sources.count),
                "sourcePane": activePane.rawValue,
                "destination": destination.path,
                "policy": selectedConflictPolicy.rawValue,
                "conflicts": String(conflicts)
            ]
        )

        if selectedConflictPolicy == .ask && conflicts > 0 {
            pendingTransfer = PendingTransfer(
                mode: mode,
                sources: sources,
                destination: destination,
                conflicts: conflicts,
                sourcePane: sourcePane,
                destinationPane: destinationPane
            )
            showConflictResolver = true
            return
        }

        runTransfer(
            mode: mode,
            sources: sources,
            destination: destination,
            policy: selectedConflictPolicy,
            sourcePane: sourcePane,
            destinationPane: destinationPane
        )
    }

    private func hasSameDirectoryConflict(sources: [URL], destination: URL) -> Bool {
        let dstCanonical = destination.resolvingSymlinksInPath().standardizedFileURL.path
        return sources.contains { src in
            src.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path == dstCanonical
        }
    }

    private func runArchiveExtraction(
        archiveURL: URL,
        entries: [ArchiveEntry],
        destination: URL,
        destinationPane: PaneViewModel?
    ) {
        let itemLabel = entries.isEmpty
            ? archiveURL.lastPathComponent
            : (entries.count == 1 ? entries[0].name : "\(entries.count) items from \(archiveURL.lastPathComponent)")
        var op = FileOperation(kind: .copy, description: "Extract \(itemLabel) → \(destination.lastPathComponent)")
        op.state = .running
        op.totalItems = max(1, entries.count)
        op.progress = nil
        op.startedAt = Date()
        opsQueue.add(op)
        let opID = op.id

        let sourcePane = activeSelectedPane
        let task = Task {
            do {
                try await sourcePane.extractArchive(from: archiveURL, entries: entries, to: destination)
                if let destinationPane, !destinationPane.isInsideArchive {
                    await destinationPane.load()
                }
                opsQueue.update(id: opID) {
                    $0.progress = 1.0
                    $0.completedItems = $0.totalItems
                    $0.state = .completed
                    $0.completedAt = Date()
                }
                await DebugEventLogger.shared.log(category: "archive", action: "extract-completed", payload: ["archive": archiveURL.lastPathComponent])
            } catch is CancellationError {
                opsQueue.update(id: opID) {
                    $0.state = .cancelled
                    $0.completedAt = Date()
                }
            } catch {
                opsQueue.update(id: opID) {
                    $0.state = .failed(error.localizedDescription)
                    $0.completedAt = Date()
                }
                await DebugEventLogger.shared.log(category: "archive", action: "extract-failed", payload: ["error": error.localizedDescription])
            }
        }
        opsQueue.register(id: opID, task: task)
    }

    private func recordTransferFailure(mode: TransferMode, sources: [URL], destination: URL, message: String) {
        let srcPath = sources.count == 1 ? sources[0].lastPathComponent : "\(sources.count) items"
        var op = FileOperation(kind: mode == .copy ? .copy : .move, description: "\(srcPath) → \(destination.lastPathComponent)")
        op.state = .failed(message)
        op.completedAt = Date()
        opsQueue.add(op)
    }

    private func runAddToZip(sources: [URL], zipPane: PaneViewModel) {
        let zipName = zipPane.archiveURL?.lastPathComponent ?? "archive.zip"
        let label = sources.count == 1 ? sources[0].lastPathComponent : "\(sources.count) items"
        var op = FileOperation(kind: .copy, description: "Add \(label) → \(zipName)")
        op.totalItems = sources.count
        op.progress = nil
        op.startedAt = Date()
        opsQueue.enqueue(operation: op) { opID in
            await MainActor.run {
                opsQueue.update(id: opID) { $0.state = .running }
            }
            do {
                try await zipPane.addToOpenArchive(sources)
                await MainActor.run {
                    opsQueue.update(id: opID) {
                        $0.progress = 1.0
                        $0.completedItems = $0.totalItems
                        $0.state = .completed
                        $0.completedAt = Date()
                    }
                }
            } catch is CancellationError {
                await MainActor.run {
                    opsQueue.update(id: opID) {
                        $0.state = .cancelled
                        $0.completedAt = Date()
                    }
                }
            } catch {
                await MainActor.run {
                    opsQueue.update(id: opID) {
                        $0.state = .failed(error.localizedDescription)
                        $0.completedAt = Date()
                    }
                }
            }
        }
    }

    private func runTransfer(
        mode: TransferMode,
        sources: [URL],
        destination: URL,
        policy: ConflictPolicy,
        sourcePane: PaneViewModel? = nil,
        destinationPane: PaneViewModel? = nil
    ) {
        showConflictResolver = false
        pendingTransfer = nil

        let capturedSource = sourcePane ?? activeSelectedPane
        let capturedDestination = destinationPane ?? inactiveSelectedPane
        let speedLimitBytes: Int64? = transferSpeedLimitMBps > 0 ? Int64(transferSpeedLimitMBps) * 1_048_576 : nil
        let transferOptions = TransferOptions(
            verifyChecksum: verifyCopyChecksum,
            speedLimitBytesPerSec: speedLimitBytes
        )
        let fs = fileSystem

        let srcPath = sources.count == 1 ? sources[0].lastPathComponent : "\(sources.count) items"
        let desc = "\(srcPath) → \(destination.lastPathComponent)"
        var op = FileOperation(
            kind: mode == .copy ? .copy : .move,
            description: desc
        )
        op.state = opsQueue.sequentialQueueEnabled ? .queued : .running
        op.totalItems = sources.count
        op.progress = 0.0
        op.startedAt = Date()

        opsQueue.enqueue(operation: op) { opID in
            await MainActor.run {
                opsQueue.update(id: opID) { $0.state = .running; $0.startedAt = Date() }
            }
            do {
                let stream: AsyncThrowingStream<CopyProgress, Error>
                if mode == .copy {
                    stream = await fs.copyItems(sources, to: destination, policy: policy, options: transferOptions)
                } else {
                    stream = await fs.moveItems(sources, to: destination, policy: policy, options: transferOptions)
                }
                for try await update in stream {
                    await MainActor.run {
                        opsQueue.update(id: opID) {
                            $0.progress = update.fraction
                            $0.currentItem = update.currentName
                            $0.completedItems = update.completedItems
                            $0.totalItems = update.totalItems
                            $0.completedBytes = update.completedBytes
                            $0.totalBytes = update.totalBytes
                        }
                    }
                    await DebugEventLogger.shared.log(
                        category: mode.rawValue, action: "progress",
                        payload: ["file": update.currentName,
                                  "completed": String(update.completedItems),
                                  "total": String(update.totalItems),
                                  "bytes": String(update.completedBytes)]
                    )
                }
                if await !capturedSource.isInsideArchive {
                    await capturedSource.load()
                }
                if capturedDestination !== capturedSource {
                    if await !capturedDestination.isInsideArchive {
                        await capturedDestination.load()
                    }
                }
                await MainActor.run {
                    opsQueue.update(id: opID) {
                        $0.progress = 1.0
                        $0.state = .completed
                        $0.completedAt = Date()
                    }
                }
                await DebugEventLogger.shared.log(category: mode.rawValue, action: "completed")
            } catch is CancellationError {
                await MainActor.run {
                    opsQueue.update(id: opID) { $0.state = .cancelled; $0.completedAt = Date() }
                }
                await DebugEventLogger.shared.log(category: mode.rawValue, action: "cancelled")
            } catch {
                await MainActor.run {
                    opsQueue.update(id: opID) { $0.state = .failed(error.localizedDescription); $0.completedAt = Date() }
                }
                await DebugEventLogger.shared.log(
                    category: mode.rawValue, action: "error",
                    payload: ["message": error.localizedDescription]
                )
            }
        }
    }

    @MainActor
    private func configureIPCServer() async {
        configureAppleScriptRouter()
        do {
            try await DOpusIPCServer.shared.start { request in
                await MainActor.run {
                    self.handleIPCRequest(request)
                }
            }
        } catch {
            Logger.operations.error("IPC server failed to start: \(error.localizedDescription, privacy: .public)")
        }
    }

    @MainActor
    private func configureAppleScriptRouter() {
        AppleScriptCommandRouter.shared.handlers = .init(
            navigate: { path, pane in
                let targetSide: PaneSide
                switch pane {
                case "left":  targetSide = .left
                case "right": targetSide = .right
                default:      targetSide = self.activePane
                }
                self.activePane = targetSide
                let target = targetSide == .left ? self.leftTabs.active : self.rightTabs.active
                let url = URL(fileURLWithPath: path)
                Task {
                    await target.navigate(to: url)
                    self.focusActivePaneTable()
                }
                return .success("Navigating \(targetSide.rawValue) pane to \(url.path)")
            },
            transferSelected: { mode, destPath in
                let srcPane = self.activeSelectedPane
                guard !srcPane.isInsideArchive else {
                    return .failure(ScriptRouterError(message: "Archives are read-only; extract via Copy (F5)."))
                }
                let srcURLs = srcPane.selectedURLs()
                guard !srcURLs.isEmpty else {
                    return .failure(ScriptRouterError(message: "No items selected in active pane."))
                }
                let dstURL = URL(fileURLWithPath: destPath)
                if self.hasSameDirectoryConflict(sources: srcURLs, destination: dstURL) {
                    return .failure(ScriptRouterError(message: "Source and destination are the same folder."))
                }
                self.runTransfer(
                    mode: mode,
                    sources: srcURLs,
                    destination: dstURL,
                    policy: .rename,
                    sourcePane: srcPane,
                    destinationPane: self.inactiveSelectedPane
                )
                return .success("Queued \(mode.rawValue) of \(srcURLs.count) item(s) to \(dstURL.path)")
            },
            deleteSelected: { permanent in
                let pane = self.activeSelectedPane
                guard !pane.isInsideArchive else {
                    return .failure(ScriptRouterError(message: "Archives are read-only."))
                }
                let targets = pane.displayedEntries.filter { !$0.isParentNavigation && pane.selectedIDs.contains($0.id) }
                guard !targets.isEmpty else {
                    return .failure(ScriptRouterError(message: "No items selected in active pane."))
                }
                Task {
                    if permanent {
                        await pane.deletePermanently(targets)
                    } else {
                        await pane.moveToTrash(targets)
                    }
                    self.focusActivePaneTable()
                }
                return .success("\(permanent ? "Deleting" : "Trashing") \(targets.count) item(s)")
            },
            makeDirectory: { parentPath, name in
                let parentURL = URL(fileURLWithPath: parentPath)
                let newURL = parentURL.appendingPathComponent(name, isDirectory: true)
                do {
                    try FileManager.default.createDirectory(at: newURL, withIntermediateDirectories: false)
                    let leftMatches = self.leftTabs.active.currentURL.standardizedFileURL.path == parentURL.standardizedFileURL.path
                    let rightMatches = self.rightTabs.active.currentURL.standardizedFileURL.path == parentURL.standardizedFileURL.path
                    Task {
                        if leftMatches && !self.leftTabs.active.isInsideArchive { await self.leftTabs.active.load() }
                        if rightMatches && !self.rightTabs.active.isInsideArchive { await self.rightTabs.active.load() }
                    }
                    return .success(newURL.path)
                } catch {
                    return .failure(ScriptRouterError(message: error.localizedDescription))
                }
            },
            defaultSearchScope: {
                self.activeSelectedPane.currentURL
            }
        )
    }

    @MainActor
    private func handleIPCRequest(_ request: IPCRequest) -> IPCResponse {
        switch request.action {
        case "getContext":
            let mounted = (FileManager.default.mountedVolumeURLs(
                includingResourceValuesForKeys: [.volumeIsLocalKey],
                options: .skipHiddenVolumes
            ) ?? []).filter {
                (try? $0.resourceValues(forKeys: [.volumeIsLocalKey]))?.volumeIsLocal == false
            }.map(\.path)
            return IPCResponse(
                id: request.id,
                ok: true,
                data: [
                    "leftPath": leftTabs.active.currentURL.path,
                    "rightPath": rightTabs.active.currentURL.path,
                    "activePane": activePane.rawValue,
                    "leftSelected": leftTabs.active.selectedURLs().map(\.path).joined(separator: "\n"),
                    "rightSelected": rightTabs.active.selectedURLs().map(\.path).joined(separator: "\n"),
                    "leftTabs": leftTabs.tabs.map { $0.currentURL.path }.joined(separator: "\n"),
                    "rightTabs": rightTabs.tabs.map { $0.currentURL.path }.joined(separator: "\n"),
                    "runningOps": opsQueue.hasRunning ? "true" : "false",
                    "mountedNetworkShares": mounted.joined(separator: "\n")
                ]
            )

        case "navigate":
            guard let path = request.params["path"] else {
                return IPCResponse(id: request.id, ok: false, message: "Missing 'path'")
            }
            let targetSide: PaneSide
            switch request.params["pane"] {
            case "left":  targetSide = .left
            case "right": targetSide = .right
            default:      targetSide = activePane
            }
            activePane = targetSide
            let pane = targetSide == .left ? leftTabs.active : rightTabs.active
            let url = URL(fileURLWithPath: path)
            let selectName = request.params["select"]
            NSApp.activate(ignoringOtherApps: true)
            Task {
                await pane.navigate(
                    to: url,
                    selecting: selectName.map { url.appendingPathComponent($0).path }
                )
                focusActivePaneTable()
            }
            return IPCResponse(id: request.id, ok: true, message: "Navigating \(targetSide.rawValue) pane to \(url.path)")

        case "openCompare":
            let leftURL = request.params["left"].map { URL(fileURLWithPath: $0) }
            let rightURL = request.params["right"].map { URL(fileURLWithPath: $0) }
            if let leftURL {
                Task { await leftTabs.active.navigate(to: leftURL) }
            }
            if let rightURL {
                Task { await rightTabs.active.navigate(to: rightURL) }
            }
            NSApp.activate(ignoringOtherApps: true)
            batchRenameURLs = nil
            inspectingURL = nil
            compareLeftURL = leftURL ?? leftTabs.active.currentURL
            compareRightURL = rightURL ?? rightTabs.active.currentURL
            showCompareSheet = true
            return IPCResponse(id: request.id, ok: true, message: "Opened Compare & Sync sheet")

        case "openBatchRename":
            let urls = (request.paths ?? []).map { URL(fileURLWithPath: $0) }
            NSApp.activate(ignoringOtherApps: true)
            showCompareSheet = false
            inspectingURL = nil
            batchRenameURLs = urls.isEmpty ? activeSelectedPane.selectedURLs() : urls
            return IPCResponse(id: request.id, ok: true, message: "Opened Batch Rename sheet for human review")

        case "openInspector":
            guard let path = request.params["path"] else {
                return IPCResponse(id: request.id, ok: false, message: "Missing 'path'")
            }
            NSApp.activate(ignoringOtherApps: true)
            showCompareSheet = false
            batchRenameURLs = nil
            inspectingURL = URL(fileURLWithPath: path)
            return IPCResponse(id: request.id, ok: true, message: "Opened Get Info sheet")

        case "quickLook":
            let urls = (request.paths ?? []).map { URL(fileURLWithPath: $0) }
            guard !urls.isEmpty else {
                return IPCResponse(id: request.id, ok: false, message: "Missing 'paths'")
            }
            NSApp.activate(ignoringOtherApps: true)
            QuickLookController.shared.toggle(urls: urls)
            return IPCResponse(id: request.id, ok: true, message: "Opened Quick Look panel")

        case "queueTransfer":
            guard let paths = request.paths, !paths.isEmpty,
                  let destPath = request.params["destination"] else {
                return IPCResponse(id: request.id, ok: false, message: "Missing 'paths' or 'destination'")
            }
            let mode: TransferMode = request.params["mode"] == "move" ? .move : .copy
            let policy = ConflictPolicy(rawValue: request.params["policy"] ?? "rename") ?? .rename
            let srcURLs = paths.map { URL(fileURLWithPath: $0) }
            let dstURL = URL(fileURLWithPath: destPath)
            if hasSameDirectoryConflict(sources: srcURLs, destination: dstURL) {
                return IPCResponse(id: request.id, ok: false, message: "Source and destination are the same folder.")
            }
            runTransfer(
                mode: mode,
                sources: srcURLs,
                destination: dstURL,
                policy: policy,
                sourcePane: activeSelectedPane,
                destinationPane: inactiveSelectedPane
            )
            return IPCResponse(id: request.id, ok: true, message: "Queued \(mode.rawValue) of \(srcURLs.count) item(s) to \(dstURL.lastPathComponent)")

        default:
            return IPCResponse(id: request.id, ok: false, message: "Unknown action: \(request.action)")
        }
    }

#if DEBUG
    @MainActor
    private func configureDebugBridge() async {
        DebugBridgeServer.shared.configure(
            stateProvider: {
                let logPath = await DebugEventLogger.shared.logPath()
                return [
                    "leftPath": self.leftTabs.active.currentURL.path,
                    "rightPath": self.rightTabs.active.currentURL.path,
                    "leftSelected": String(self.leftTabs.active.selectedRealCount),
                    "rightSelected": String(self.rightTabs.active.selectedRealCount),
                    "activePane": self.activePane.rawValue,
                    "copyRunning": self.opsQueue.hasRunning ? "true" : "false",
                    "conflictPolicy": self.selectedConflictPolicy.rawValue,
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
                        self.activePane = .left
                        Task { await self.leftTabs.active.navigate(to: url) }
                        return "ok: left pane navigating"
                    }
                    if pane.lowercased() == "right" {
                        self.activePane = .right
                        Task { await self.rightTabs.active.navigate(to: url) }
                        return "ok: right pane navigating"
                    }
                    return "unknown pane: \(pane)"

                case "copy":
                    self.startTransfer(mode: .copy)
                    return "ok: copy started"

                case "move":
                    self.startTransfer(mode: .move)
                    return "ok: move started"

                case "cancelCopy":
                    if let running = self.opsQueue.firstRunning {
                        self.opsQueue.cancel(id: running.id)
                    }
                    return "ok: cancel requested"

                case "setConflictPolicy":
                    guard let value = request.path?.lowercased(),
                          let policy = ConflictPolicy(rawValue: value) else {
                        return "setConflictPolicy expects one of: ask|overwrite|skip|rename"
                    }
                    self.selectedConflictPolicy = policy
                    return "ok: conflict policy set to \(policy.rawValue)"

                case "selectByName":
                    guard let pane = request.pane, let names = request.path else {
                        return "selectByName requires pane and comma-separated names in path"
                    }
                    let selectedNames = Set(names.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
                    if pane.lowercased() == "left" {
                        self.activePane = .left
                        self.leftTabs.active.selectedIDs = Set(self.leftTabs.active.entries.filter { selectedNames.contains($0.name) }.map(\.id))
                        return "ok: selected \(self.leftTabs.active.selectedIDs.count) item(s) in left pane"
                    }
                    if pane.lowercased() == "right" {
                        self.activePane = .right
                        self.rightTabs.active.selectedIDs = Set(self.rightTabs.active.entries.filter { selectedNames.contains($0.name) }.map(\.id))
                        return "ok: selected \(self.rightTabs.active.selectedIDs.count) item(s) in right pane"
                    }
                    return "unknown pane: \(pane)"

                default:
                    return "unknown command: \(request.command)"
                }
            }
        )

        await DebugBridgeServer.shared.start(port: 8787)
        let logPath = await DebugEventLogger.shared.logPath()
        debugBridgeStatus = "Debug Bridge: localhost:8787 | log: \(logPath)"
    }
#endif

    private var activeSelectedPane: PaneViewModel {
        activePane == .left ? leftTabs.active : rightTabs.active
    }

    private var inactiveSelectedPane: PaneViewModel {
        activePane == .left ? rightTabs.active : leftTabs.active
    }

    private var activeTabs: TabbedPane {
        activePane == .left ? leftTabs : rightTabs
    }

    private var activeFavoritePath: String {
        if activeSelectedPane.isInsideArchive {
            return activeSelectedPane.archiveURL?.deletingLastPathComponent().path ?? activeSelectedPane.currentURL.path
        }
        return activeSelectedPane.currentURL.path
    }

    private func directionalPanes() -> (PaneViewModel, PaneViewModel) {
        (activeSelectedPane, inactiveSelectedPane)
    }

    private func toggleActivePane() {
        activePane = activePane == .left ? .right : .left
        focusActivePaneTable(ensureSelection: true)
        if activeSelectedPane.isInsideArchive {
            QuickLookController.shared.updateSelectionIfVisible(urls: [])
        } else {
            QuickLookController.shared.updateSelectionIfVisible(urls: activeSelectedPane.selectedURLs())
        }
    }

    private func focusActivePaneTable(ensureSelection: Bool = false) {
        if ensureSelection,
           activeSelectedPane.selectedIDs.isEmpty,
           let first = activeSelectedPane.displayedEntries.first {
            activeSelectedPane.selectedIDs = [first.id]
        }
        tableFocusToken += 1
    }

    private func handleDrop(providers: [NSItemProvider], to destinationPane: PaneSide) -> Bool {
        let fileProviders = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }
        guard !fileProviders.isEmpty else { return false }

        let transferMode: TransferMode = NSEvent.modifierFlags.contains(.command) ? .move : .copy
        activePane = destinationPane

        Task {
            var urls: [URL] = []
            for provider in fileProviders {
                if let url = await loadFileURL(from: provider) {
                    urls.append(url)
                }
            }
            await runDropTransfer(urls: urls, destinationPane: destinationPane, mode: transferMode)
        }
        return true
    }

    private func loadFileURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                guard let data, let url = URL(dataRepresentation: data, relativeTo: nil) else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: url)
            }
        }
    }

    @MainActor
    private func runDropTransfer(urls: [URL], destinationPane: PaneSide, mode: TransferMode = .copy) async {
        let uniqueURLs = Array(Set(urls.map { $0.standardizedFileURL }))
        guard !uniqueURLs.isEmpty else { return }

        let dstPane = destinationPane == .left ? leftTabs.active : rightTabs.active
        let srcPane = destinationPane == .left ? rightTabs.active : leftTabs.active
        if dstPane.isInsideArchive {
            if dstPane.isInsideWritableZip && mode == .copy {
                runAddToZip(sources: uniqueURLs, zipPane: dstPane)
                return
            }
            recordTransferFailure(
                mode: mode,
                sources: uniqueURLs,
                destination: dstPane.archiveURL ?? dstPane.currentURL,
                message: dstPane.isInsideWritableZip
                    ? "Drop without ⌘ to copy files into an open .zip archive."
                    : "Cannot copy or move directly into a read-only archive."
            )
            return
        }
        let destination = dstPane.currentURL
        if hasSameDirectoryConflict(sources: uniqueURLs, destination: destination) {
            recordTransferFailure(
                mode: mode,
                sources: uniqueURLs,
                destination: destination,
                message: "Source and destination are the same folder. Choose a different destination pane."
            )
            return
        }

        let conflictURLs = await fileSystem.conflicts(uniqueURLs, in: destination)
        let conflicts = conflictURLs.count

        await DebugEventLogger.shared.log(
            category: mode.rawValue,
            action: "drop-start",
            payload: [
                "count": String(uniqueURLs.count),
                "destination": destination.path,
                "policy": selectedConflictPolicy.rawValue,
                "conflicts": String(conflicts)
            ]
        )

        if selectedConflictPolicy == .ask && conflicts > 0 {
            pendingTransfer = PendingTransfer(
                mode: mode,
                sources: uniqueURLs,
                destination: destination,
                conflicts: conflicts,
                sourcePane: mode == .move ? srcPane : dstPane,
                destinationPane: dstPane
            )
            showConflictResolver = true
            return
        }

        runTransfer(
            mode: mode,
            sources: uniqueURLs,
            destination: destination,
            policy: selectedConflictPolicy,
            sourcePane: mode == .move ? srcPane : dstPane,
            destinationPane: dstPane
        )
    }

    private func installKeyMonitorIfNeeded() {
        if mouseMonitor == nil {
            mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
                guard let hostWindow = hostWindowBox.window,
                      event.window === hostWindow,
                      hostWindow.attachedSheet == nil,
                      NSApp.modalWindow == nil else {
                    return event
                }

                // Activate whichever pane card received the click (even on empty area, headers, or already-selected rows).
                let loc = event.locationInWindow
                var clickedSide: PaneSide?
                if let lv = leftPaneBox.view, lv.convert(lv.bounds, to: nil).contains(loc) {
                    clickedSide = .left
                } else if let rv = rightPaneBox.view, rv.convert(rv.bounds, to: nil).contains(loc) {
                    clickedSide = .right
                }
                if let clickedSide, activePane != clickedSide {
                    activePane = clickedSide
                }

                // Double-click opens the selected item only inside one of THIS window's file-list tables.
                if event.clickCount == 2,
                   !isTextInputFocused(),
                   let contentView = hostWindow.contentView {
                    let point = contentView.convert(loc, from: nil)
                    var hit = contentView.hitTest(point)
                    var hitTable: NSTableView?
                    while let view = hit {
                        if let table = view as? NSTableView {
                            hitTable = table
                            break
                        }
                        hit = view.superview
                    }

                    if let table = hitTable {
                        let tableSide: PaneSide?
                        if table === leftTableBox.view {
                            tableSide = .left
                        } else if table === rightTableBox.view {
                            tableSide = .right
                        } else {
                            tableSide = nil
                        }

                        if let tableSide {
                            let tablePoint = table.convert(loc, from: nil)
                            if table.row(at: tablePoint) >= 0 {
                                let pane = tableSide == .left ? leftTabs.active : rightTabs.active
                                if pane.renamingID == nil {
                                    DispatchQueue.main.async {
                                        if let entry = pane.selectedEntryForOpen {
                                            openEntry(entry, in: pane)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                return event
            }
        }
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let hostWindow = hostWindowBox.window,
                  event.window === hostWindow,
                  hostWindow.attachedSheet == nil,
                  NSApp.modalWindow == nil else {
                return event
            }

            let mods = event.modifierFlags
                .intersection(.deviceIndependentFlagsMask)
                .subtracting([.function, .numericPad, .capsLock])

            // ⌘W: close tab (if multi-tab) even if a text field has focus, else let system close window.
            if event.keyCode == 13, mods == .command {
                if activeTabs.tabs.count > 1 {
                    activeTabs.closeTab(at: activeTabs.activeTabIndex)
                    focusActivePaneTable()
                    return nil
                }
                return event
            }

            if isTextInputFocused() { return event }

            // Esc: cancel the first running transfer, or exit Branch View / Search Feed.
            if event.keyCode == 53, mods.isEmpty, activeSelectedPane.renamingID == nil {
                if let running = opsQueue.firstRunning {
                    opsQueue.cancel(id: running.id)
                    return nil
                }
                if activeSelectedPane.isVirtualListing {
                    let pane = activeSelectedPane
                    Task {
                        await pane.exitVirtualListing()
                        focusActivePaneTable()
                    }
                    return nil
                }
            }

            // ⌘T: new tab in active pane
            if event.keyCode == 17, mods == .command {
                activeTabs.newTab()
                focusActivePaneTable()
                return nil
            }

            // ⌘1–9: switch tabs
            if mods == .command,
               let char = event.charactersIgnoringModifiers, char.count == 1,
               let digit = char.first?.wholeNumberValue, (1...9).contains(digit) {
                activeTabs.switchToTab(digit - 1)
                focusActivePaneTable()
                return nil
            }

            // Tab (no modifier): toggle active pane — hardcoded, not in the command store.
            if event.keyCode == 48, mods.isEmpty {
                toggleActivePane()
                return nil
            }

            // ⇧Space: calculate folder sizes for selected (or all) directories in active pane.
            if event.keyCode == 49, mods == .shift {
                let pane = activeSelectedPane
                let selectedDirs = pane.displayedEntries.filter { $0.isDirectory && !$0.isParentNavigation && pane.selectedIDs.contains($0.id) }
                Task { await pane.calculateFolderSizes(for: selectedDirs) }
                return nil
            }

            // Precedence: customized button bar slot → KeyBindingsStore → default button bar F-key.
            if ButtonBarStore.shared.isCustomizedSlot(for: event) {
                if let buttonCmd = ButtonBarStore.shared.userCommand(for: event) {
                    handleCommand(buttonCmd)
                }
                return nil
            }
            if let cmd = KeyBindingsStore.shared.command(for: event) {
                handleCommand(.pane(cmd))
                return nil
            }
            if let buttonCmd = ButtonBarStore.shared.userCommand(for: event) {
                handleCommand(buttonCmd)
                return nil
            }
            return event
        }
    }

    // MARK: - Unified command dispatch (key monitor + button bar)

    func handleCommand(_ cmd: UserCommand) {
        switch cmd {
        case .pane(let paneCmd):
            handlePaneCommand(paneCmd)
        case .shell(let template, let label, let inTerminal):
            handleShellCommand(template: template, label: label, openInTerminal: inTerminal)
        case .navigate(let path):
            Task { await activeSelectedPane.navigate(to: URL(fileURLWithPath: path)) }
        }
    }

    private func handlePaneCommand(_ cmd: PaneCommand) {
        switch cmd {
        case .copyToOther:
            if !activeSelectedPane.selectedURLs().isEmpty { startTransfer(mode: .copy) }
        case .moveToOther:
            if !activeSelectedPane.selectedURLs().isEmpty { startTransfer(mode: .move) }
        case .newFolder:
            guard !activeSelectedPane.isInsideArchive || activeSelectedPane.isInsideWritableZip else { return }
            promptNewFolderInActivePane()
        case .rename:
            guard !activeSelectedPane.isInsideArchive || activeSelectedPane.isInsideWritableZip else { return }
            if let entry = activeSelectedPane.selectedEntry {
                activeSelectedPane.startInlineRename(entry)
            }
        case .moveToTrash:
            guard !activeSelectedPane.isInsideArchive || activeSelectedPane.isInsideWritableZip else { return }
            let targets = activeSelectedPane.entries.filter { activeSelectedPane.selectedIDs.contains($0.id) }
            if !targets.isEmpty { promptTrashInActivePane(targets) }
        case .openSelected:
            if let entry = activeSelectedPane.selectedEntryForOpen { openEntry(entry, in: activeSelectedPane) }
        case .quickLook:
            guard !activeSelectedPane.isInsideArchive else { return }
            let urls = activeSelectedPane.selectedURLs()
            if !urls.isEmpty {
                QuickLookController.shared.toggle(urls: urls)
            }
        case .viewFile:
            guard !activeSelectedPane.isInsideArchive else { return }
            if let entry = activeSelectedPane.selectedEntry, !entry.isDirectory {
                viewingEntry = entry
            }
        default:
            activeSelectedPane.dispatch(cmd)
        }
    }

    private func openEntry(_ entry: FileEntry, in pane: PaneViewModel) {
        if entry.isParentNavigation {
            Task { await pane.goUp() }
            return
        }
        if pane.isInsideArchive {
            if pane.isArchive(entry) {
                Task { await pane.openNestedArchive(entry) }
            }
            return
        }
        if entry.isDirectory {
            Task { await pane.openEntryIfDirectory(entry) }
            return
        }

        let matcher = FileTypeMatcher(rules: fileTypeRules.rules)
        if let rule = matcher.findMatchingRule(for: entry) {
            switch rule.action {
            case .archive:
                Task { await pane.loadArchive(entry.url) }
            case .quickLook:
                QuickLookController.shared.toggle(urls: [entry.url])
            case .runCommand(let template):
                handleShellCommand(template: template, label: rule.name, openInTerminal: false, overrideEntries: [entry])
            case .openWith(let bundleID):
                if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                    NSWorkspace.shared.open([entry.url], withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration())
                } else {
                    Logger.operations.warning("file type rule '\(rule.name, privacy: .public)' app not found for bundleID \(bundleID, privacy: .public); opening with default app")
                    NSWorkspace.shared.open(entry.url)
                }
            }
            return
        }

        if pane.isArchive(entry) {
            Task { await pane.loadArchive(entry.url) }
        } else {
            NSWorkspace.shared.open(entry.url)
        }
    }

    // MARK: - Shell command execution via CommandEngineActor

    private func handleShellCommand(
        template: String,
        label: String,
        openInTerminal: Bool,
        overrideEntries: [FileEntry]? = nil
    ) {
        let src = activeSelectedPane
        let dst = activePane == .left ? rightTabs.active : leftTabs.active
        let selectedEntries = overrideEntries ?? Array(src.entries.filter { src.selectedIDs.contains($0.id) })
        let operationLabel = label.isEmpty ? template : label

        guard let promptResponses = collectPromptResponses(for: template, label: operationLabel) else {
            return
        }

        let context = CommandContext(
            selectedEntries: selectedEntries,
            sourceDirectory: src.currentURL,
            destinationDirectory: dst.currentURL,
            variables: shellVars.variables,
            promptResponses: promptResponses
        )

        var pending = FileOperation(kind: .shell(operationLabel), description: template)
        pending.state = .running
        pending.startedAt = Date()
        let operationID = pending.id
        opsQueue.add(pending)
        drawerExpanded = true

        let task = Task {
            do {
                let result = try await commandEngine.execute(
                    .shell(template: template, label: label, openInTerminal: openInTerminal),
                    context: context
                )
                opsQueue.update(id: operationID) { operation in
                    operation.state = result.state
                    operation.output = result.output
                    operation.completedAt = result.completedAt ?? Date()
                }
            } catch is CancellationError {
                opsQueue.update(id: operationID) { operation in
                    operation.state = .cancelled
                    operation.completedAt = Date()
                }
            } catch {
                Logger.operations.error("shell command failed: \(error.localizedDescription)")
                opsQueue.update(id: operationID) { operation in
                    operation.state = .failed(error.localizedDescription)
                    operation.completedAt = Date()
                }
            }
        }
        opsQueue.register(id: operationID, task: task)
    }

    // MARK: - Modal helpers for keyboard-triggered file operations

    private func collectPromptResponses(for template: String, label: String) -> [String: String]? {
        let tokens = ParameterExpander.promptTokens(in: template)
        guard !tokens.isEmpty else { return [:] }
        var responses: [String: String] = [:]
        for token in tokens {
            let alert = NSAlert()
            alert.messageText = label
            alert.informativeText = token.prompt
            alert.alertStyle = .informational
            alert.addButton(withTitle: String(localized: "OK"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
            alert.accessoryView = field
            alert.window.initialFirstResponder = field
            guard alert.runModal() == .alertFirstButtonReturn else {
                return nil
            }
            responses[token.raw] = field.stringValue
        }
        return responses
    }

    private func openBatchRenameForActivePane() {
        guard !activeSelectedPane.isInsideArchive else { return }
        let urls = activeSelectedPane.selectedURLs()
        guard !urls.isEmpty else { return }
        batchRenameURLs = urls
    }

    private func promptNewFolderInActivePane() {
        guard !activeSelectedPane.isInsideArchive || activeSelectedPane.isInsideWritableZip else {
            activeSelectedPane.errorMessage = "Archives are read-only."
            return
        }
        let alert = NSAlert()
        alert.messageText = String(localized: "New Folder")
        alert.informativeText = String(localized: "Enter a name for the new folder:")
        alert.alertStyle = .informational
        alert.addButton(withTitle: String(localized: "Create"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = "untitled folder"
        field.selectText(nil)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = field.stringValue
        let pane = activeSelectedPane
        Task {
            await pane.createNewFolder(name: name)
            focusActivePaneTable()
        }
    }

    private func promptTrashInActivePane(_ entries: [FileEntry]) {
        guard !entries.isEmpty else { return }
        if confirmMoveToTrash {
            let alert = NSAlert()
            if entries.count == 1, let single = entries.first {
                alert.messageText = String(localized: "Move \"\(single.name)\" to Trash?")
            } else {
                alert.messageText = String(localized: "Move \(entries.count) items to Trash?")
            }
            alert.informativeText = String(localized: "You can restore them later from Trash.")
            alert.alertStyle = .warning
            alert.addButton(withTitle: String(localized: "Move to Trash"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        let pane = activeSelectedPane
        Task {
            await pane.moveToTrash(entries)
            focusActivePaneTable()
        }
    }

    private func removeKeyMonitor() {
        if let mouseMonitor {
            NSEvent.removeMonitor(mouseMonitor)
            self.mouseMonitor = nil
        }
        guard let keyMonitor else { return }
        NSEvent.removeMonitor(keyMonitor)
        self.keyMonitor = nil
    }

    private func isTextInputFocused() -> Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        if responder is NSTextView { return true }
        if responder is NSTextField { return true }
        return false
    }
}

private struct DiffFilePair: Identifiable {
    let id = UUID()
    let leftURL: URL
    let rightURL: URL
}

private struct SplitCombineTarget: Identifiable {
    let id = UUID()
    let url: URL
}

private struct PendingTransfer: Identifiable {
    let id = UUID()
    let mode: TransferMode
    let sources: [URL]
    let destination: URL
    let conflicts: Int
    let sourcePane: PaneViewModel
    let destinationPane: PaneViewModel
}

private struct OperationsFooterView: View {
    @ObservedObject var queue: OperationsQueue
    @Binding var isExpanded: Bool
    let showOperationLog: Bool

    var body: some View {
        if !queue.isEmpty && (showOperationLog || queue.hasRunning || queue.hasFailures || queue.hasOutput) {
            Divider()
            CompactOperationStrip(queue: queue, isExpanded: $isExpanded)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color(NSColor.windowBackgroundColor))
            if isExpanded {
                Divider()
                OperationsDrawer(queue: queue)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(NSColor.windowBackgroundColor))
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}

final class WeakWindowBox {
    weak var window: NSWindow?
}

final class WeakViewBox {
    weak var view: NSView?
}

struct HostWindowAnchor: NSViewRepresentable {
    let windowBox: WeakWindowBox?
    let viewBox: WeakViewBox?

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        viewBox?.view = nsView
        if let window = nsView.window {
            windowBox?.window = window
        } else {
            DispatchQueue.main.async {
                if let window = nsView.window {
                    windowBox?.window = window
                }
            }
        }
    }
}

/// Isolates the 1-second `SystemStatsViewModel` timer ticks from `ContentView.body`.
private struct SystemStatsReadoutView: View {
    @StateObject private var systemStats = SystemStatsViewModel()

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Image(systemName: "cpu")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Text(systemStats.cpuText)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 4) {
                Image(systemName: "memorychip")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Text(systemStats.memoryText)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear { systemStats.start() }
        .onDisappear { systemStats.stop() }
    }
}
