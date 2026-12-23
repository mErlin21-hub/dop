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

    @State private var progress: CopyProgress?   // kept for conflict resolver internal use
    @State private var copyTask: Task<Void, Never>?
    @State private var operationError: String?
    @State private var operationLog: [String] = []
    @StateObject private var opsQueue = OperationsQueue()
    @State private var drawerExpanded = false
    @StateObject private var systemStats = SystemStatsViewModel()
    @ObservedObject private var shellVars = CoreShellVariablesStore.shared
    @ObservedObject private var fileTypeRules = CoreFileTypeRulesStore.shared
#if DEBUG
    @State private var debugBridgeStatus = DebugRuntime.enabled ? "Debug Bridge: starting" : "Debug Bridge: disabled"
#endif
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
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        _leftTabs = StateObject(wrappedValue: TabbedPane(initialPath: home, fileSystem: fs, paneLabel: "left"))
        _rightTabs = StateObject(wrappedValue: TabbedPane(initialPath: home, fileSystem: fs, paneLabel: "right"))
    }

    var body: some View {
        VStack(spacing: 0) {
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

                HStack(alignment: .top, spacing: 10) {
                    paneCard(tabs: leftTabs, side: .left)
                    paneCard(tabs: rightTabs, side: .right)
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(NSColor.windowBackgroundColor))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            ButtonBarView(onCommand: handleCommand)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(NSColor.windowBackgroundColor))

            if !opsQueue.isEmpty {
                Divider()
                CompactOperationStrip(queue: opsQueue, isExpanded: $drawerExpanded)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(NSColor.windowBackgroundColor))
                if drawerExpanded {
                    Divider()
                    OperationsDrawer(queue: opsQueue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(NSColor.windowBackgroundColor))
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }

            if showSystemStatusFooter {
                Divider()
                HStack(spacing: 10) {
                    DriveStripView(
                        onNavigate: { url in Task { await activeSelectedPane.navigate(to: url) } },
                        onParent:   { activeSelectedPane.dispatch(.navigateUp) }
                    )
                    Spacer(minLength: 12)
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
            if let configured = ConflictPolicy(rawValue: defaultConflictPolicy) {
                selectedConflictPolicy = configured
            }
            await leftTabs.active.load()
            await rightTabs.active.load()
            systemStats.start()
#if DEBUG
            if DebugRuntime.enabled {
                await configureDebugBridge()
            }
#endif
        }
        .onDisappear {
            removeKeyMonitor()
            systemStats.stop()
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
            let target = pane == "right" ? rightTabs : leftTabs
            activePane = pane == "right" ? .right : .left
            Task { await target.active.navigate(to: url) }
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
            }
            ToolbarItemGroup(placement: .automatic) {
                Button {
                    toggleActivePane()
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                }
                .help("Switch Active Pane (Tab)")

                Button {
                    promptNewFolderInActivePane()
                } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .help("New Folder")

                Button {
                    Task { await activeSelectedPane.load() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("Refresh Active Pane")
            }
        }
    }

    @ViewBuilder
    private func paneCard(tabs: TabbedPane, side: PaneSide) -> some View {
        let isActive = activePane == side
        VStack(spacing: 0) {
            Rectangle()
                .fill(isActive ? Color.accentColor : Color.clear)
                .frame(height: 2)
            TabBarView(tabs: tabs, isPaneActive: isActive)
            Divider()
            FileListPaneView(
                title: "",
                viewModel: tabs.active,
                isActive: isActive,
                onActivate: { activePane = side },
                onDropProviders: { providers in handleDrop(providers: providers, to: side) },
                onOpenEntry: { entry in openEntry(entry, in: tabs.active) }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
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

        let srcPath = sources.count == 1 ? sources[0].lastPathComponent : "\(sources.count) items"
        let desc = "\(srcPath) → \(destination.lastPathComponent)"
        var op = FileOperation(
            kind: mode == .copy ? .copy : .move,
            description: desc
        )
        op.state = .running
        op.totalItems = sources.count
        op.progress = 0.0
        op.startedAt = Date()
        opsQueue.add(op)
        let opID = op.id

        let task = Task {
            do {
                let stream: AsyncThrowingStream<CopyProgress, Error>
                if mode == .copy {
                    stream = await fileSystem.copyItems(sources, to: destination, policy: policy)
                } else {
                    stream = await fileSystem.moveItems(sources, to: destination, policy: policy)
                }
                for try await update in stream {
                    progress = update
                    opsQueue.update(id: opID) {
                        $0.progress = update.fraction
                        $0.currentItem = update.currentName
                        $0.completedItems = update.completedItems
                        $0.totalItems = update.totalItems
                    }
                    await DebugEventLogger.shared.log(
                        category: mode.rawValue, action: "progress",
                        payload: ["file": update.currentName,
                                  "completed": String(update.completedItems),
                                  "total": String(update.totalItems)]
                    )
                }
                await leftTabs.active.load()
                await rightTabs.active.load()
                opsQueue.update(id: opID) { $0.state = .completed; $0.completedAt = Date() }
                await DebugEventLogger.shared.log(category: mode.rawValue, action: "completed")
            } catch is CancellationError {
                opsQueue.update(id: opID) { $0.state = .cancelled; $0.completedAt = Date() }
                await DebugEventLogger.shared.log(category: mode.rawValue, action: "cancelled")
            } catch {
                opsQueue.update(id: opID) { $0.state = .failed(error.localizedDescription); $0.completedAt = Date() }
                await DebugEventLogger.shared.log(
                    category: mode.rawValue, action: "error",
                    payload: ["message": error.localizedDescription]
                )
            }
            progress = nil
            copyTask = nil
        }
        copyTask = task
        opsQueue.register(id: opID, task: task)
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

        progress = nil

        let destination = destinationPane == .left ? leftTabs.active.currentURL : rightTabs.active.currentURL
        let conflictURLs = await fileSystem.conflicts(uniqueURLs, in: destination)
        let conflicts = conflictURLs.count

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
                    DispatchQueue.main.async {
                        if let entry = pane.selectedEntryForOpen {
                            openEntry(entry, in: pane)
                        }
                    }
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
            handleCommand(.pane(cmd))
            return nil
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
            promptNewFolderInActivePane()
        case .rename:
            if let entry = activeSelectedPane.selectedEntry {
                activeSelectedPane.startInlineRename(entry)
            }
        case .moveToTrash:
            if let entry = activeSelectedPane.selectedEntry { promptTrashInActivePane(entry) }
        case .openSelected:
            if let entry = activeSelectedPane.selectedEntryForOpen { openEntry(entry, in: activeSelectedPane) }
        default:
            activeSelectedPane.dispatch(cmd)
        }
    }

    private func openEntry(_ entry: FileEntry, in pane: PaneViewModel) {
        if entry.isParentNavigation {
            Task { await pane.goUp() }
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
                pane.quickLook(entry)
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

        let context = CommandContext(
            selectedEntries: selectedEntries,
            sourceDirectory: src.currentURL,
            destinationDirectory: dst.currentURL,
            variables: shellVars.variables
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
