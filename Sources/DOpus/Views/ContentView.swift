import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    private enum PaneSide: String {
        case left
        case right
    }

    private let fileSystem: FileSystemActor

    @StateObject private var leftTabs: TabbedPane
    @StateObject private var rightTabs: TabbedPane

    @State private var showFavorites: Bool = true

    @State private var progress: CopyProgress?
    @State private var copyTask: Task<Void, Never>?
    @State private var operationError: String?
    @State private var operationLog: [String] = []
    @StateObject private var systemStats = SystemStatsViewModel()
    @State private var debugBridgeStatus = DebugRuntime.enabled ? "Debug Bridge: starting" : "Debug Bridge: disabled"
    @State private var selectedConflictPolicy: ConflictPolicy = .ask
    @State private var showConflictResolver = false
    @State private var pendingTransfer: PendingTransfer?
    @State private var activePane: PaneSide = .left
    @State private var keyMonitor: Any?
    @State private var mouseMonitor: Any?

    @AppStorage("settings.showOperationLog") private var showOperationLog = true
    @AppStorage("settings.showSystemStatusFooter") private var showSystemStatusFooter = true
    @AppStorage("settings.defaultConflictPolicy") private var defaultConflictPolicy = ConflictPolicy.ask.rawValue
    @AppStorage("settings.confirmMoveToTrash") private var confirmMoveToTrash = true

    init() {
        let fs = FileSystemActor()
        self.fileSystem = fs
        _leftTabs = StateObject(wrappedValue: TabbedPane(initialPath: FileManager.default.homeDirectoryForCurrentUser.path, fileSystem: fs))
        _rightTabs = StateObject(wrappedValue: TabbedPane(initialPath: FileManager.default.homeDirectoryForCurrentUser.path, fileSystem: fs))
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 0) {
                if showFavorites {
                    FavoritesSidebarView(
                        onNavigate: { path in
                            Task { await activeSelectedPane.navigate(to: URL(fileURLWithPath: path)) }
                        },
                        activePath: activeSelectedPane.pathText
                    )
                    Divider()
                }

                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 0) {
                        TabBarView(tabs: leftTabs)
                        FileListPaneView(
                            title: "",
                            viewModel: leftTabs.active,
                            isActive: activePane == .left,
                            onActivate: { activePane = .left },
                            onDropProviders: { providers in handleDrop(providers: providers, to: .left) }
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    VStack(spacing: 0) {
                        TabBarView(tabs: rightTabs)
                        FileListPaneView(
                            title: "",
                            viewModel: rightTabs.active,
                            isActive: activePane == .right,
                            onActivate: { activePane = .right },
                            onDropProviders: { providers in handleDrop(providers: providers, to: .right) }
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 12) {
                Button("Copy Active → Other") {
                    startTransfer(mode: .copy)
                }
                .disabled(activeSelectedPane.selectedIDs.isEmpty || copyTask != nil)

                Button("Move Active → Other") {
                    startTransfer(mode: .move)
                }
                .disabled(activeSelectedPane.selectedIDs.isEmpty || copyTask != nil)

                Picker("Conflicts", selection: $selectedConflictPolicy) {
                    ForEach(ConflictPolicy.allCases, id: \.self) { policy in
                        Text(policy.label).tag(policy)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 130)

                if copyTask != nil {
                    Button("Cancel") {
                        copyTask?.cancel()
                    }
                    .keyboardShortcut(.escape, modifiers: [])
                }

                Spacer()
            }

            if showSystemStatusFooter {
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
            }

            if let progress {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: progress.fraction)
                    Text("\(progress.action.capitalized) \(progress.currentName) (\(progress.completedItems)/\(progress.totalItems))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if showOperationLog && !operationLog.isEmpty {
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
            if let configured = ConflictPolicy(rawValue: defaultConflictPolicy) {
                selectedConflictPolicy = configured
            }
            await leftTabs.active.load()
            await rightTabs.active.load()
            systemStats.start()
            if DebugRuntime.enabled {
                await configureDebugBridge()
            }
        }
        .onDisappear {
            removeKeyMonitor()
            systemStats.stop()
            Task { await DebugBridgeServer.shared.stop() }
        }
        .onAppear {
            installKeyMonitorIfNeeded()
        }
        .onChange(of: defaultConflictPolicy) { _, newValue in
            if let policy = ConflictPolicy(rawValue: newValue) {
                selectedConflictPolicy = policy
            }
        }
        .onChange(of: leftTabs.active.selectedIDs) { _, _ in
            leftTabs.active.logSelectionIfChanged(label: "left")
        }
        .onChange(of: rightTabs.active.selectedIDs) { _, _ in
            rightTabs.active.logSelectionIfChanged(label: "right")
        }
        .alert("Resolve file conflicts", isPresented: $showConflictResolver, presenting: pendingTransfer) { pending in
            Button("Overwrite") {
                runTransfer(mode: pending.mode, sources: pending.sources, destination: pending.destination, policy: .overwrite)
            }
            Button("Skip") {
                runTransfer(mode: pending.mode, sources: pending.sources, destination: pending.destination, policy: .skip)
            }
            Button("Rename") {
                runTransfer(mode: pending.mode, sources: pending.sources, destination: pending.destination, policy: .rename)
            }
            Button("Cancel", role: .cancel) {
                operationLog.append("Cancelled: conflict resolution dialog")
                pendingTransfer = nil
            }
        } message: { pending in
            Text("\(pending.conflicts) item(s) already exist in destination. Choose how to continue.")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 4)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showFavorites.toggle() }
                } label: {
                    Image(systemName: "sidebar.left")
                }
                .help("Toggle Favorites Sidebar (⌘B)")
            }
        }
    }

    private func startTransfer(mode: TransferMode) {
        Task { await executeTransfer(mode: mode) }
    }

    @MainActor
    private func executeTransfer(mode: TransferMode) async {
        operationError = nil
        progress = nil
        operationLog.removeAll(keepingCapacity: true)

        let (sourcePane, destinationPane) = directionalPanes()
        let sources = sourcePane.selectedURLs()
        guard !sources.isEmpty else { return }

        let destination = destinationPane.currentURL
        let conflictURLs = await fileSystem.conflicts(sources, in: destination)
        let conflicts = conflictURLs.count

        operationLog.append("Start: \(mode.label) \(sources.count) item(s) \(sourcePane.currentURL.path) -> \(destination.path)")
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
            pendingTransfer = PendingTransfer(mode: mode, sources: sources, destination: destination, conflicts: conflicts)
            showConflictResolver = true
            return
        }

        runTransfer(mode: mode, sources: sources, destination: destination, policy: selectedConflictPolicy)
    }

    private func runTransfer(mode: TransferMode, sources: [URL], destination: URL, policy: ConflictPolicy) {
        showConflictResolver = false
        pendingTransfer = nil

        copyTask = Task {
            do {
                let stream: AsyncThrowingStream<CopyProgress, Error>
                if mode == .copy {
                    stream = await fileSystem.copyItems(sources, to: destination, policy: policy)
                } else {
                    stream = await fileSystem.moveItems(sources, to: destination, policy: policy)
                }

                for try await update in stream {
                    progress = update
                    operationLog.append("\(update.action.capitalized): \(update.currentName) (\(update.completedItems)/\(update.totalItems))")
                    await DebugEventLogger.shared.log(
                        category: mode.rawValue,
                        action: "progress",
                        payload: [
                            "file": update.currentName,
                            "completed": String(update.completedItems),
                            "total": String(update.totalItems),
                            "action": update.action
                        ]
                    )
                }
                await leftTabs.active.load()
                await rightTabs.active.load()
                operationLog.append("Completed: \(mode.label.lowercased()) finished")
                await DebugEventLogger.shared.log(category: mode.rawValue, action: "completed")
            } catch is CancellationError {
                operationError = "\(mode.label) cancelled"
                operationLog.append("Cancelled: by user")
                await DebugEventLogger.shared.log(category: mode.rawValue, action: "cancelled")
            } catch {
                operationError = error.localizedDescription
                operationLog.append("Error: \(error.localizedDescription)")
                await DebugEventLogger.shared.log(
                    category: mode.rawValue,
                    action: "error",
                    payload: ["message": error.localizedDescription]
                )
            }
            progress = nil
            copyTask = nil
        }
    }

    @MainActor
    private func configureDebugBridge() async {
        DebugBridgeServer.shared.configure(
            stateProvider: {
                let logPath = await DebugEventLogger.shared.logPath()
                return [
                    "leftPath": self.leftTabs.active.currentURL.path,
                    "rightPath": self.rightTabs.active.currentURL.path,
                    "leftSelected": String(self.leftTabs.active.selectedIDs.count),
                    "rightSelected": String(self.rightTabs.active.selectedIDs.count),
                    "activePane": self.activePane.rawValue,
                    "copyRunning": self.copyTask == nil ? "false" : "true",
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
                    self.copyTask?.cancel()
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

    private var activeSelectedPane: PaneViewModel {
        activePane == .left ? leftTabs.active : rightTabs.active
    }

    private var inactiveSelectedPane: PaneViewModel {
        activePane == .left ? rightTabs.active : leftTabs.active
    }

    private var activeTabs: TabbedPane {
        activePane == .left ? leftTabs : rightTabs
    }

    private func directionalPanes() -> (PaneViewModel, PaneViewModel) {
        (activeSelectedPane, inactiveSelectedPane)
    }

    private func toggleActivePane() {
        activePane = activePane == .left ? .right : .left
    }

    private func handleDrop(providers: [NSItemProvider], to destinationPane: PaneSide) -> Bool {
        let fileProviders = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }
        guard !fileProviders.isEmpty else { return false }

        activePane = destinationPane

        Task {
            var urls: [URL] = []
            for provider in fileProviders {
                if let url = await loadFileURL(from: provider) {
                    urls.append(url)
                }
            }
            await runDropTransfer(urls: urls, destinationPane: destinationPane)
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
    private func runDropTransfer(urls: [URL], destinationPane: PaneSide) async {
        let uniqueURLs = Array(Set(urls.map { $0.standardizedFileURL }))
        guard !uniqueURLs.isEmpty else { return }

        operationError = nil
        progress = nil
        operationLog.removeAll(keepingCapacity: true)

        let destination = destinationPane == .left ? leftTabs.active.currentURL : rightTabs.active.currentURL
        let conflictURLs = await fileSystem.conflicts(uniqueURLs, in: destination)
        let conflicts = conflictURLs.count

        operationLog.append("Start: drop-copy \(uniqueURLs.count) item(s) -> \(destination.path)")
        await DebugEventLogger.shared.log(
            category: "copy",
            action: "drop-start",
            payload: [
                "count": String(uniqueURLs.count),
                "destination": destination.path,
                "policy": selectedConflictPolicy.rawValue,
                "conflicts": String(conflicts)
            ]
        )

        if selectedConflictPolicy == .ask && conflicts > 0 {
            pendingTransfer = PendingTransfer(mode: .copy, sources: uniqueURLs, destination: destination, conflicts: conflicts)
            showConflictResolver = true
            return
        }

        runTransfer(mode: .copy, sources: uniqueURLs, destination: destination, policy: selectedConflictPolicy)
    }

    private func installKeyMonitorIfNeeded() {
        if mouseMonitor == nil {
            mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
                // Double-click opens the selected item. Return `event` so Table updates
                // its selection first; defer so selectedIDs reflects the clicked row.
                if event.clickCount == 2 {
                    let pane = activeSelectedPane
                    DispatchQueue.main.async { pane.openSelected() }
                }
                return event
            }
        }
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if isTextInputFocused() { return event }

            // ⌘T: new tab in active pane
            if event.keyCode == 17,
               event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
                activeTabs.newTab()
                return nil
            }

            // ⌘W: close tab (if multi-tab), else let system close window
            if event.keyCode == 13,
               event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
                if activeTabs.tabs.count > 1 {
                    activeTabs.closeTab(at: activeTabs.activeTabIndex)
                    return nil
                }
                return event
            }

            // ⌘B: toggle favorites sidebar
            if event.keyCode == 11,
               event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
                withAnimation(.easeInOut(duration: 0.2)) { showFavorites.toggle() }
                return nil
            }

            // ⌘1–9: switch tabs
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
               let char = event.characters, char.count == 1,
               let digit = char.first?.wholeNumberValue, (1...9).contains(digit) {
                activeTabs.switchToTab(digit - 1)
                return nil
            }

            // Tab (no modifier): toggle active pane — hardcoded, not in the command store.
            if event.keyCode == 48,
               event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
                toggleActivePane()
                return nil
            }

            // Dispatch everything else through the customisable command store.
            guard let cmd = KeyBindingsStore.shared.command(for: event) else { return event }

            switch cmd {
            case .copyToOther:
                if !activeSelectedPane.selectedIDs.isEmpty { startTransfer(mode: .copy) }
            case .moveToOther:
                if !activeSelectedPane.selectedIDs.isEmpty { startTransfer(mode: .move) }
            case .newFolder:
                promptNewFolderInActivePane()
            case .rename:
                if let entry = activeSelectedPane.selectedEntry {
                    activeSelectedPane.startInlineRename(entry)
                }
            case .moveToTrash:
                if let entry = activeSelectedPane.selectedEntry { promptTrashInActivePane(entry) }
            default:
                activeSelectedPane.dispatch(cmd)
            }
            return nil
        }
    }

    // MARK: - Modal helpers for keyboard-triggered file operations

    private func promptNewFolderInActivePane() {
        let alert = NSAlert()
        alert.messageText = "New Folder"
        alert.informativeText = "Enter a name for the new folder:"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = "untitled folder"
        field.selectText(nil)
        alert.accessoryView = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = field.stringValue
        let pane = activeSelectedPane
        Task { await pane.createNewFolder(name: name) }
    }

    private func promptRenameInActivePane(_ entry: FileEntry) {
        let alert = NSAlert()
        alert.messageText = "Rename \"\(entry.name)\""
        alert.informativeText = "Enter a new name:"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = entry.name
        alert.accessoryView = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let newName = field.stringValue
        let pane = activeSelectedPane
        Task { await pane.rename(entry, to: newName) }
    }

    private func promptTrashInActivePane(_ entry: FileEntry) {
        if confirmMoveToTrash {
            let alert = NSAlert()
            alert.messageText = "Move \"\(entry.name)\" to Trash?"
            alert.informativeText = "You can restore it later from Trash."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Move to Trash")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        let pane = activeSelectedPane
        Task { await pane.moveToTrash(entry) }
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

private struct PendingTransfer: Identifiable {
    let id = UUID()
    let mode: TransferMode
    let sources: [URL]
    let destination: URL
    let conflicts: Int
}
