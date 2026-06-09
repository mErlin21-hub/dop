#if canImport(UIKit)
import SwiftUI
import DOpusCore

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
        }
        .padding(48)
        .fileImporter(
            isPresented: $showPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                bookmarks.accept(url)
            }
        }
    }
}

// MARK: - File manager (dual-pane on iPad, single on iPhone)

struct PadFileManagerView: View {
    let rootURL: URL

    private let fileSystem = FileSystemActor()

    @StateObject private var leftTabs: TabbedPane
    @StateObject private var rightTabs: TabbedPane
    @State private var activePane: PaneSide = .left
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    private enum PaneSide { case left, right }

    init(rootURL: URL) {
        self.rootURL = rootURL
        let fs = FileSystemActor()
        _leftTabs  = StateObject(wrappedValue: TabbedPane(initialPath: rootURL.path, fileSystem: fs, paneLabel: "left"))
        _rightTabs = StateObject(wrappedValue: TabbedPane(initialPath: rootURL.path, fileSystem: fs, paneLabel: "right"))
    }

    var body: some View {
        Group {
            if UIDevice.current.userInterfaceIdiom == .pad {
                dualPaneLayout
            } else {
                singlePaneLayout
            }
        }
        .task {
            await leftTabs.active.load()
            await rightTabs.active.load()
        }
    }

    // MARK: - iPad: side-by-side panes

    private var dualPaneLayout: some View {
        HStack(spacing: 0) {
            PadPaneView(
                viewModel: leftTabs.active,
                isActive: activePane == .left,
                onActivate: { activePane = .left }
            )
            Divider()
            PadPaneView(
                viewModel: rightTabs.active,
                isActive: activePane == .right,
                onActivate: { activePane = .right }
            )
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
                    Task { await activePaneVM.goUp() }
                } label: { Label("Up", systemImage: "arrow.up") }
                Spacer()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - iPhone: single NavigationStack pane

    private var singlePaneLayout: some View {
        PadPaneView(
            viewModel: leftTabs.active,
            isActive: true,
            onActivate: {}
        )
    }

    private var activePaneVM: PaneViewModel {
        activePane == .left ? leftTabs.active : rightTabs.active
    }

    private func startTransfer(from src: PaneViewModel, to dst: PaneViewModel, move: Bool) {
        let sources = src.selectedURLs()
        guard !sources.isEmpty else { return }
        let destination = dst.currentURL
        Task {
            let stream = move
                ? await fileSystem.moveItems(sources, to: destination, policy: .ask)
                : await fileSystem.copyItems(sources, to: destination, policy: .ask)
            for try await _ in stream { }
            await src.load()
            await dst.load()
        }
    }
}
#endif
