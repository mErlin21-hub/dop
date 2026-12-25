#if canImport(UIKit)
import SwiftUI
import DOpusCore
import UniformTypeIdentifiers
import UIKit

struct PadRootView: View {
    @StateObject private var bookmarks = BookmarkStore.shared

    var body: some View {
        if let root = bookmarks.rootURL {
            PadFileManagerView(rootURL: root)
        } else {
            GrantAccessView()
        }
    }
}

// MARK: - Grant access screen

private struct GrantAccessView: View {
    @StateObject private var bookmarks = BookmarkStore.shared
    @State private var showPicker = false
    @State private var pickerError: String?

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 64))
                .foregroundStyle(.secondary)
            Text("DOpus")
                .font(.largeTitle.weight(.bold))
            Text("Choose a folder to browse. DOpus will remember your choice.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Choose Folder") { showPicker = true }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

            Button("Use Local App Folder") {
                let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                if let documents {
                    pickerError = nil
                    bookmarks.accept(documents)
                } else {
                    pickerError = "Could not resolve app documents folder."
                }
            }
            .buttonStyle(.bordered)

            if let pickerError {
                Text(pickerError)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(48)
        .sheet(isPresented: $showPicker) {
            FolderPicker { url in
                pickerError = nil
                bookmarks.accept(url)
            } onError: { error in
                pickerError = "Could not open folder: \(error.localizedDescription)"
            }
        }
    }
}

private struct FolderPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void
    let onError: (Error) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onError: onError)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        let onError: (Error) -> Void

        init(onPick: @escaping (URL) -> Void, onError: @escaping (Error) -> Void) {
            self.onPick = onPick
            self.onError = onError
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else {
                onError(NSError(domain: "DOpusPad", code: 1, userInfo: [NSLocalizedDescriptionKey: "No folder was selected."]))
                return
            }
            onPick(url)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {}
    }
}

// MARK: - File manager (dual-pane on iPad, single on iPhone)

struct PadFileManagerView: View {
    let rootURL: URL

    private let fileSystem: FileSystemActor

    @StateObject private var favorites = FavoritesStore.shared
    @StateObject private var opsQueue = OperationsQueue()
    @StateObject private var leftTabs: TabbedPane
    @StateObject private var rightTabs: TabbedPane
    @State private var activePane: PaneSide = .left
    @AppStorage("pad.showFavorites") private var showFavorites: Bool = true
    @AppStorage("settings.defaultConflictPolicy") private var defaultConflictPolicyRaw: String = ConflictPolicy.rename.rawValue
    @State private var showSearch = false
    @State private var showSettings = false
    @State private var showOperationsSheet = false
    @State private var showNewFolderPrompt = false
    @State private var newFolderName = ""
    @State private var showRenamePrompt = false
    @State private var renameText = ""
    @State private var showTrashConfirm = false
    @State private var buttonBarSlots: [[ButtonSlot]] = PadButtonBarStore.loadSlots()

    private enum PaneSide { case left, right }

    init(rootURL: URL) {
        self.rootURL = rootURL
        let fs = FileSystemActor()
        self.fileSystem = fs
        _leftTabs  = StateObject(wrappedValue: TabbedPane(initialPath: rootURL.path, fileSystem: fs, paneLabel: "left"))
        _rightTabs = StateObject(wrappedValue: TabbedPane(initialPath: rootURL.path, fileSystem: fs, paneLabel: "right"))
    }

    var body: some View {
        NavigationStack {
            Group {
                if UIDevice.current.userInterfaceIdiom == .pad {
                    dualPaneLayout
                } else {
                    singlePaneLayout
                }
            }
            .navigationTitle("DOpusPad")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    if UIDevice.current.userInterfaceIdiom == .pad {
                        Button {
                            showFavorites.toggle()
                        } label: {
                            Label("Favorites", systemImage: "sidebar.left")
                        }
                    }
                    Button {
                        favorites.add(path: activePaneVM.currentURL.path)
                    } label: {
                        Label("Add Favorite", systemImage: "star")
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showSearch = true
                    } label: {
                        Label("Search", systemImage: "magnifyingglass")
                    }

                    Button {
                        (activePane == .left ? leftTabs : rightTabs).newTab()
                    } label: {
                        Label("New Tab", systemImage: "plus.square.on.square")
                    }

                    Button {
                        let tabs = activePane == .left ? leftTabs : rightTabs
                        tabs.closeTab(at: tabs.activeTabIndex)
                    } label: {
                        Label("Close Tab", systemImage: "xmark.square")
                    }
                    .disabled((activePane == .left ? leftTabs.tabs.count : rightTabs.tabs.count) <= 1)

                    if activePaneVM.isInsideArchive {
                        Button("Exit Archive") {
                            Task { await activePaneVM.exitArchive() }
                        }
                    }

                    Button {
                        showSettings = true
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
        }
        .dynamicTypeSize(.small ... .xLarge)
        .controlSize(.small)
        .task {
            await leftTabs.active.load()
            await rightTabs.active.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: .dopusNavigateIntent)) { note in
            guard let path = note.userInfo?["path"] as? String else { return }
            let paneKey = note.userInfo?["pane"] as? String
            let target = paneKey == "right" ? rightTabs : leftTabs
            activePane = paneKey == "right" ? .right : .left
            Task { await target.active.navigate(to: URL(fileURLWithPath: path)) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dopusCloudSettingsDidChange)) { _ in
            buttonBarSlots = PadButtonBarStore.loadSlots()
        }
        .sheet(isPresented: $showSearch) {
            PadSearchSheet(paneVM: activePaneVM)
        }
        .sheet(isPresented: $showSettings) {
            PadSettingsView(activePath: activePaneVM.currentURL.path)
        }
        .sheet(isPresented: $showOperationsSheet) {
            PadOperationsSheet(queue: opsQueue)
        }
        .alert("New Folder", isPresented: $showNewFolderPrompt) {
            TextField("Folder name", text: $newFolderName)
            Button("Create") {
                let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                Task { await activePaneVM.createNewFolder(name: name) }
                newFolderName = ""
            }
            Button("Cancel", role: .cancel) {
                newFolderName = ""
            }
        }
        .alert("Rename", isPresented: $showRenamePrompt) {
            TextField("New name", text: $renameText)
            Button("Save") {
                guard let entry = activePaneVM.selectedEntry else { return }
                let newName = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !newName.isEmpty else { return }
                Task { await activePaneVM.rename(entry, to: newName) }
                renameText = ""
            }
            Button("Cancel", role: .cancel) {
                renameText = ""
            }
        }
        .confirmationDialog("Move selected items to Trash?", isPresented: $showTrashConfirm) {
            Button("Move to Trash", role: .destructive) {
                let targets = activePaneVM.displayedEntries.filter {
                    !$0.isParentNavigation && activePaneVM.selectedIDs.contains($0.id)
                }
                guard !targets.isEmpty else { return }
                Task { await activePaneVM.moveToTrash(targets) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: - iPad: side-by-side panes

    private var dualPaneLayout: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if showFavorites {
                    FavoritesSidebarView(
                        favorites: favorites.favorites,
                        onSelectPath: { path in
                            Task {
                                await activePaneVM.navigate(to: URL(fileURLWithPath: path))
                            }
                        },
                        onRemoveFavorite: { id in
                            favorites.remove(id: id)
                        }
                    )
                    Divider()
                }

                paneColumn(tabbed: leftTabs, side: .left)
                Divider()
                paneColumn(tabbed: rightTabs, side: .right)
            }

            Divider()
            PadButtonBarView(slots: buttonBarSlots, onCommand: handlePadCommand)

            if !opsQueue.isEmpty {
                Divider()
                PadOperationsBar(queue: opsQueue) {
                    showOperationsSheet = true
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                Spacer()
                Button {
                    let src = activePane == .left ? leftTabs.active : rightTabs.active
                    let dst = activePane == .left ? rightTabs.active : leftTabs.active
                    startTransfer(from: src, to: dst, move: false)
                } label: { Label("Copy", systemImage: "doc.on.doc") }
                .disabled(activePaneVM.selectedIDs.isEmpty)

                Button {
                    let src = activePane == .left ? leftTabs.active : rightTabs.active
                    let dst = activePane == .left ? rightTabs.active : leftTabs.active
                    startTransfer(from: src, to: dst, move: true)
                } label: { Label("Move", systemImage: "arrow.right.doc.on.clipboard") }
                .disabled(activePaneVM.selectedIDs.isEmpty)

                Button {
                    activePaneVM.selectAll()
                } label: { Label("Select", systemImage: "checklist") }

                Button {
                    activePaneVM.invertSelection()
                } label: { Label("Invert", systemImage: "arrow.left.arrow.right") }

                Button {
                    renameText = activePaneVM.selectedEntry?.name ?? ""
                    showRenamePrompt = true
                } label: { Label("Rename", systemImage: "pencil") }
                .disabled(activePaneVM.selectedEntry == nil)

                Button {
                    showNewFolderPrompt = true
                } label: { Label("New Folder", systemImage: "folder.badge.plus") }

                Button(role: .destructive) {
                    showTrashConfirm = true
                } label: { Label("Trash", systemImage: "trash") }
                .disabled(activePaneVM.selectedEntry == nil)

                Button {
                    Task { await activePaneVM.goUp() }
                } label: { Label("Up", systemImage: "arrow.up") }
                Spacer()
            }
        }
        .labelStyle(.titleAndIcon)
    }

    // MARK: - iPhone: single NavigationStack pane

    private var singlePaneLayout: some View {
        VStack(spacing: 0) {
            paneColumn(tabbed: leftTabs, side: .left)
            Divider()
            PadButtonBarView(slots: buttonBarSlots, onCommand: handlePadCommand)
            if !opsQueue.isEmpty {
                Divider()
                PadOperationsBar(queue: opsQueue) {
                    showOperationsSheet = true
                }
            }
        }
    }

    private var activePaneVM: PaneViewModel {
        activePane == .left ? leftTabs.active : rightTabs.active
    }

    private var resolvedConflictPolicy: ConflictPolicy {
        let configured = ConflictPolicy(rawValue: defaultConflictPolicyRaw) ?? .rename
        return configured == .ask ? .rename : configured
    }

    private func handlePadCommand(_ command: UserCommand) {
        switch command {
        case .pane(let paneCmd):
            switch paneCmd {
            case .copyToOther:
                let src = activePane == .left ? leftTabs.active : rightTabs.active
                let dst = activePane == .left ? rightTabs.active : leftTabs.active
                startTransfer(from: src, to: dst, move: false)
            case .moveToOther:
                let src = activePane == .left ? leftTabs.active : rightTabs.active
                let dst = activePane == .left ? rightTabs.active : leftTabs.active
                startTransfer(from: src, to: dst, move: true)
            case .newFolder:
                showNewFolderPrompt = true
            case .rename:
                if let entry = activePaneVM.selectedEntry {
                    renameText = entry.name
                    showRenamePrompt = true
                }
            case .moveToTrash:
                if activePaneVM.selectedEntry != nil {
                    showTrashConfirm = true
                }
            case .viewFile:
                activePaneVM.openSelected()
            default:
                activePaneVM.dispatch(paneCmd)
            }
        case .navigate(let path):
            Task { await activePaneVM.navigate(to: URL(fileURLWithPath: path)) }
        case .shell:
            break
        }
    }

    private func startTransfer(from src: PaneViewModel, to dst: PaneViewModel, move: Bool) {
        let sources = src.selectedURLs()
        guard !sources.isEmpty else { return }
        let destination = dst.currentURL
        let policy = resolvedConflictPolicy
        let srcLabel = sources.count == 1 ? sources[0].lastPathComponent : "\(sources.count) items"

        var op = FileOperation(kind: move ? .move : .copy, description: "\(srcLabel) → \(destination.lastPathComponent)")
        op.state = .running
        op.totalItems = sources.count
        op.progress = 0.0
        op.startedAt = Date()
        opsQueue.add(op)
        let opID = op.id

        let task = Task {
            do {
                let stream = move
                    ? await fileSystem.moveItems(sources, to: destination, policy: policy)
                    : await fileSystem.copyItems(sources, to: destination, policy: policy)
                for try await update in stream {
                    opsQueue.update(id: opID) {
                        $0.progress = update.fraction
                        $0.currentItem = update.currentName
                        $0.completedItems = update.completedItems
                        $0.totalItems = update.totalItems
                        $0.completedBytes = update.completedBytes
                        $0.totalBytes = update.totalBytes
                    }
                }
                await src.load()
                if dst !== src { await dst.load() }
                opsQueue.update(id: opID) {
                    $0.progress = 1.0
                    $0.state = .completed
                    $0.completedAt = Date()
                }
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
            }
        }
        opsQueue.register(id: opID, task: task)
    }

    private func handleDroppedURLs(_ urls: [URL], into destination: URL) {
        guard !urls.isEmpty else { return }
        let policy = resolvedConflictPolicy
        var op = FileOperation(kind: .copy, description: "\(urls.count) dropped → \(destination.lastPathComponent)")
        op.state = .running
        op.totalItems = urls.count
        op.progress = 0.0
        op.startedAt = Date()
        opsQueue.add(op)
        let opID = op.id

        let task = Task {
            do {
                let stream = await fileSystem.copyItems(urls, to: destination, policy: policy)
                for try await update in stream {
                    opsQueue.update(id: opID) {
                        $0.progress = update.fraction
                        $0.currentItem = update.currentName
                        $0.completedItems = update.completedItems
                        $0.totalItems = update.totalItems
                        $0.completedBytes = update.completedBytes
                        $0.totalBytes = update.totalBytes
                    }
                }
                await leftTabs.active.load()
                await rightTabs.active.load()
                opsQueue.update(id: opID) {
                    $0.progress = 1.0
                    $0.state = .completed
                    $0.completedAt = Date()
                }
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
            }
        }
        opsQueue.register(id: opID, task: task)
    }

    @ViewBuilder
    private func paneColumn(tabbed: TabbedPane, side: PaneSide) -> some View {
        VStack(spacing: 0) {
            PadTabStrip(
                tabbed: tabbed,
                isActivePane: activePane == side,
                onActivatePane: { activePane = side }
            )

            PadPaneView(
                viewModel: tabbed.active,
                isActive: activePane == side,
                onActivate: { activePane = side },
                onDroppedURLs: { urls, destination in
                    handleDroppedURLs(urls, into: destination)
                }
            )
        }
    }
}

private enum PadButtonBarStore {
    static func loadSlots() -> [[ButtonSlot]] {
        if let data = UserDefaults.standard.data(forKey: "settings.buttonBarSlots"),
           let loaded = try? JSONDecoder().decode([[ButtonSlot]].self, from: data),
           !loaded.isEmpty {
            return loaded
        }
        return ButtonBarDefaults.slots()
    }
}

private struct PadButtonBarView: View {
    let slots: [[ButtonSlot]]
    let onCommand: (UserCommand) -> Void

    private var touchSlots: [ButtonSlot] {
        slots.flatMap { $0 }.filter { slot in
            switch slot.kind {
            case .pane, .navigate:
                return slot.hasAction
            case .none, .shell:
                return false
            }
        }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(touchSlots) { slot in
                    Button {
                        if let cmd = slot.userCommand {
                            onCommand(cmd)
                        }
                    } label: {
                        Text(slot.label)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(Color(UIColor.secondarySystemBackground))
    }
}

private struct PadOperationsBar: View {
    @ObservedObject var queue: OperationsQueue
    let onOpenSheet: () -> Void

    var body: some View {
        if let op = queue.firstRunning ?? queue.operations.last {
            HStack(spacing: 8) {
                Button(action: onOpenSheet) {
                    HStack(spacing: 8) {
                        Image(systemName: op.kind.icon)
                            .font(.caption)
                        Text(op.currentItem.isEmpty ? op.description : op.currentItem)
                            .font(.caption)
                            .lineLimit(1)
                        if case .running = op.state, let frac = op.progress {
                            ProgressView(value: frac)
                                .frame(width: 80)
                            Text("\(Int(frac * 100))%")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                if !op.state.isTerminal {
                    Button("Cancel") {
                        queue.cancel(id: op.id)
                    }
                    .font(.caption)
                } else {
                    Button("Clear") {
                        queue.dismissDone()
                    }
                    .font(.caption)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(UIColor.secondarySystemBackground))
        }
    }
}

private struct PadOperationsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var queue: OperationsQueue

    var body: some View {
        NavigationStack {
            List {
                ForEach(queue.operations) { op in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(op.kind.label)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            if !op.state.isTerminal {
                                Button("Cancel") { queue.cancel(id: op.id) }
                                    .font(.caption)
                            } else {
                                Button("Dismiss") { queue.dismiss(id: op.id) }
                                    .font(.caption)
                            }
                        }
                        Text(op.description)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if case .running = op.state, let frac = op.progress {
                            ProgressView(value: frac)
                        }
                        if case .failed(let msg) = op.state {
                            Text(msg)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Operations")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear Done") { queue.dismissDone() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct PadTabStrip: View {
    @ObservedObject var tabbed: TabbedPane
    let isActivePane: Bool
    let onActivatePane: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(tabbed.tabs.indices), id: \.self) { idx in
                    HStack(spacing: 6) {
                        Button {
                            onActivatePane()
                            tabbed.switchToTab(idx)
                        } label: {
                            Text(title(for: tabbed.tabs[idx]))
                                .lineLimit(1)
                        }
                        .buttonStyle(.bordered)
                        .tint(tabbed.activeTabIndex == idx && isActivePane ? .accentColor : nil)

                        if tabbed.tabs.count > 1 {
                            Button {
                                tabbed.closeTab(at: idx)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.caption2)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                    }
                }

                Button {
                    onActivatePane()
                    tabbed.newTab()
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .font(.caption)
        .background(Color(UIColor.secondarySystemBackground))
    }

    private func title(for vm: PaneViewModel) -> String {
        let name = URL(fileURLWithPath: vm.pathText).lastPathComponent
        return name.isEmpty ? vm.pathText : name
    }
}

private struct FavoritesSidebarView: View {
    let favorites: [Favorite]
    let onSelectPath: (String) -> Void
    let onRemoveFavorite: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Favorites")
                    .font(.headline)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)

            List(favorites) { favorite in
                HStack {
                    Button {
                        onSelectPath(favorite.path)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(favorite.name)
                            Text(favorite.path)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        onRemoveFavorite(favorite.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }
            .listStyle(.plain)
        }
        .frame(width: 260)
        .background(Color(UIColor.systemGroupedBackground))
    }
}

private struct PadSearchSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var paneVM: PaneViewModel

    @State private var query: String = ""
    @State private var results: [SearchMatch] = []
    @State private var isSearching = false

    private let searchActor = SearchActor()

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack {
                    TextField("Search file content", text: $query)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { runSearch() }

                    Button("Run") { runSearch() }
                        .buttonStyle(.borderedProminent)
                        .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if isSearching {
                    ProgressView("Searching")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if results.isEmpty {
                    ContentUnavailableView("No Results", systemImage: "magnifyingglass")
                } else {
                    List(results, id: \.file.id) { match in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(match.file.url.path)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text("Line \(match.lineNumber): \(match.lineText)")
                                .lineLimit(2)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            Task {
                                await paneVM.navigateTo(match.file.url)
                                dismiss()
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .padding()
            .navigationTitle("Search")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func runSearch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }

        results = []
        isSearching = true

        Task {
            defer { isSearching = false }
            do {
                for try await match in searchActor.searchContent(
                    pattern: NSRegularExpression.escapedPattern(for: q),
                    in: paneVM.currentURL,
                    options: SearchOptions()
                ) {
                    await MainActor.run {
                        results.append(match)
                    }
                }
            } catch {
                await MainActor.run {
                    results = []
                }
            }
        }
    }
}

private struct PadSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var favorites = FavoritesStore.shared
    @StateObject private var shellVariables = CoreShellVariablesStore.shared
    @StateObject private var fileTypeRules = CoreFileTypeRulesStore.shared
    @State private var showGitStatus = UserDefaults.standard.bool(forKey: "settings.showGitStatus")
    @State private var newVariableName = ""
    @State private var newVariableValue = ""
    @State private var newRuleName = ""
    @State private var newRuleExtension = ""
    @State private var newRuleAction: RuleActionKind = .quickLook
    let activePath: String

    var body: some View {
        NavigationStack {
            Form {
                Section("Favorites") {
                    Button("Add Current Folder") {
                        favorites.add(path: activePath)
                    }
                    ForEach(favorites.favorites) { fav in
                        HStack {
                            Text(fav.name)
                            Spacer()
                            Button(role: .destructive) {
                                favorites.remove(id: fav.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                        }
                    }
                }

                Section("Display") {
                    Toggle("Show Git Status", isOn: $showGitStatus)
                        .onChange(of: showGitStatus) { _, newValue in
                            UserDefaults.standard.set(newValue, forKey: "settings.showGitStatus")
                        }
                }

                Section("Shell Variables") {
                    TextField("Variable name", text: $newVariableName)
                    TextField("Value", text: $newVariableValue)
                    Button("Add / Update") {
                        let name = newVariableName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !name.isEmpty else { return }
                        shellVariables.set(name, to: newVariableValue)
                        newVariableName = ""
                        newVariableValue = ""
                    }

                    if shellVariables.variables.isEmpty {
                        Text("No shell variables configured.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(shellVariables.variables.keys.sorted(), id: \.self) { key in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(key)
                                        .font(.body.weight(.semibold))
                                    Text(shellVariables.variables[key] ?? "")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    shellVariables.remove(key)
                                } label: {
                                    Image(systemName: "trash")
                                }
                            }
                        }
                    }
                }

                Section("File Type Rules") {
                    TextField("Rule name", text: $newRuleName)
                    TextField("Extension (e.g. zip)", text: $newRuleExtension)
                    Picker("Action", selection: $newRuleAction) {
                        ForEach(RuleActionKind.allCases) { action in
                            Text(action.label).tag(action)
                        }
                    }
                    Button("Add Rule") {
                        fileTypeRules.addExtensionRule(
                            name: newRuleName,
                            extension: newRuleExtension,
                            action: newRuleAction.fileTypeAction
                        )
                        newRuleName = ""
                        newRuleExtension = ""
                        newRuleAction = .quickLook
                    }

                    if fileTypeRules.rules.isEmpty {
                        Text("No file type rules configured.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(fileTypeRules.rules) { rule in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(rule.name)
                                        .font(.body.weight(.semibold))
                                    Spacer()
                                    Toggle("Enabled", isOn: Binding(
                                        get: { rule.isEnabled },
                                        set: { fileTypeRules.setEnabled(id: rule.id, enabled: $0) }
                                    ))
                                    .labelsHidden()
                                    Button(role: .destructive) {
                                        fileTypeRules.remove(id: rule.id)
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                }
                                Text(ruleSummary(rule))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func ruleSummary(_ rule: FileTypeRule) -> String {
        let conditionText = rule.conditions.map { condition in
            switch condition {
            case .contentType(let t):
                return "UTI: \(t)"
            case .filenameGlob(let g):
                return "Glob: \(g)"
            case .sizeRange(let r):
                return "Size: \(r.lowerBound)-\(r.upperBound)"
            case .dateRange:
                return "Date range"
            case .hasExtension(let ext):
                return "*.\(ext)"
            }
        }.joined(separator: ", ")

        let actionText: String
        switch rule.action {
        case .quickLook:
            actionText = "Quick Look"
        case .archive:
            actionText = "Archive"
        case .openWith(let bundleID):
            actionText = "Open with \(bundleID)"
        case .runCommand(let template):
            actionText = "Command: \(template)"
        }

        return "\(conditionText) -> \(actionText)"
    }

    private enum RuleActionKind: String, CaseIterable, Identifiable {
        case quickLook
        case archive

        var id: String { rawValue }

        var label: String {
            switch self {
            case .quickLook: return "Quick Look"
            case .archive: return "Treat as Archive"
            }
        }

        var fileTypeAction: FileTypeAction {
            switch self {
            case .quickLook: return .quickLook
            case .archive: return .archive
            }
        }
    }
}
#endif
