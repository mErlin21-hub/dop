import DOpusCore
import SwiftUI

/// Side-by-side directory compare and one-click sync sheet (`⌘D`).
struct CompareSyncSheet: View {
    private enum FilterMode: String, CaseIterable, Identifiable {
        case all = "All"
        case differences = "Differences"
        case leftOnly = "Left Only"
        case rightOnly = "Right Only"
        case newerOrDifferent = "Newer / Diff"
        var id: String { rawValue }
    }

    private enum SyncDirection: Sendable {
        case leftToRight
        case rightToLeft

        var isLeftToRight: Bool { self == .leftToRight }
    }

    private struct DiffPair: Identifiable {
        let id: String
        let leftURL: URL
        let rightURL: URL
    }

    private struct PendingMirror {
        let direction: SyncDirection
        let copyEntries: [CompareEntry]
        let orphanURLs: [URL]
        let totalOrphanEntryCount: Int
    }

    let leftDir: URL
    let rightDir: URL
    let includeHidden: Bool
    let onSelectDifferences: (Set<String>, Set<String>) -> Void
    let onSyncLeftToRight: ([URL]) -> Void
    let onSyncRightToLeft: ([URL]) -> Void
    let onClose: () -> Void

    @State private var entries: [CompareEntry] = []
    @State private var includedIDs: Set<String> = []
    @State private var filter: FilterMode = .all
    @State private var verifyChecksum = false
    @State private var recursive = false
    @State private var excludePatternsText = ".git, .DS_Store"
    @State private var mirrorMode = false
    @State private var isComparing = false
    @State private var isSyncing = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    @State private var compareTask: Task<Void, Never>?
    @State private var diffTarget: DiffPair?
    @State private var pendingMirror: PendingMirror?
    @State private var showMirrorConfirmation = false

    private var excludePatterns: [String] {
        excludePatternsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var filteredEntries: [CompareEntry] {
        switch filter {
        case .all:
            return entries
        case .differences:
            return entries.filter { $0.status != .identical }
        case .leftOnly:
            return entries.filter { $0.status == .leftOnly }
        case .rightOnly:
            return entries.filter { $0.status == .rightOnly }
        case .newerOrDifferent:
            return entries.filter { $0.status == .leftNewer || $0.status == .rightNewer || $0.status == .different }
        }
    }

    private var leftToRightEntries: [CompareEntry] {
        entries.filter {
            includedIDs.contains($0.id) &&
                ($0.status == .leftOnly || $0.status == .leftNewer || $0.status == .different) &&
                $0.leftEntry != nil
        }
    }

    private var rightToLeftEntries: [CompareEntry] {
        entries.filter {
            includedIDs.contains($0.id) &&
                ($0.status == .rightOnly || $0.status == .rightNewer || $0.status == .different) &&
                $0.rightEntry != nil
        }
    }

    private var leftToRightOrphans: [URL] {
        DirectoryCompareEngine.orphanURLs(in: entries, mirrorLeftToRight: true)
    }

    private var rightToLeftOrphans: [URL] {
        DirectoryCompareEngine.orphanURLs(in: entries, mirrorLeftToRight: false)
    }

    private var canSyncLeftToRight: Bool {
        !leftToRightEntries.isEmpty || (mirrorMode && !leftToRightOrphans.isEmpty)
    }

    private var canSyncRightToLeft: Bool {
        !rightToLeftEntries.isEmpty || (mirrorMode && !rightToLeftOrphans.isEmpty)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            toolbar
            Divider()
            content
            Divider()
            footer
        }
        .frame(minWidth: 860, idealWidth: 960, maxWidth: 1080, minHeight: 540, idealHeight: 580)
        .accessibilityIdentifier("sheet.compare")
        .onAppear { scheduleCompare() }
        .onDisappear {
            compareTask?.cancel()
            compareTask = nil
        }
        .sheet(item: $diffTarget) { pair in
            FileDiffSheet(
                leftURL: pair.leftURL,
                rightURL: pair.rightURL,
                onClose: { diffTarget = nil }
            )
        }
        .alert("Move Orphans to Trash?", isPresented: $showMirrorConfirmation, presenting: pendingMirror) { pending in
            Button("Move to Trash & Sync", role: .destructive) {
                executeSync(
                    direction: pending.direction,
                    copyEntries: pending.copyEntries,
                    orphanURLsToTrash: pending.orphanURLs
                )
            }
            Button("Cancel", role: .cancel) {
                pendingMirror = nil
            }
        } message: { pending in
            let side = pending.direction.isLeftToRight ? "right" : "left"
            let itemWord = pending.orphanURLs.count == 1 ? "item" : "items"
            if pending.totalOrphanEntryCount > pending.orphanURLs.count {
                Text("Mirror mode will move \(pending.orphanURLs.count) orphan \(itemWord) (\(pending.totalOrphanEntryCount) total entries including folder contents) on the \(side) side to the Trash before syncing.")
            } else {
                Text("Mirror mode will move \(pending.orphanURLs.count) orphan \(itemWord) on the \(side) side to the Trash before syncing.")
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Label("Compare & Sync Panes", systemImage: "rectangle.on.rectangle.angled")
                    .font(.headline)
                HStack(spacing: 8) {
                    Text("Left: \(leftDir.path)")
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    Text("vs")
                        .foregroundStyle(.tertiary)
                        .fixedSize()
                    Text("Right: \(rightDir.path)")
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if let statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var toolbar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Picker("Filter", selection: $filter) {
                    ForEach(FilterMode.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 440)

                Spacer()

                Button("Check Diffs") {
                    includedIDs = Set(entries.filter { $0.status != .identical }.map(\.id))
                }
                .controlSize(.small)
                .disabled(entries.isEmpty)

                Button("Clear") {
                    includedIDs.removeAll()
                }
                .controlSize(.small)
                .disabled(includedIDs.isEmpty)

                Button {
                    scheduleCompare()
                } label: {
                    Label("Re-compare", systemImage: "arrow.clockwise")
                }
                .disabled(isComparing || isSyncing)
            }

            HStack(spacing: 14) {
                Toggle("Subfolders", isOn: $recursive)
                    .onChange(of: recursive) { _, _ in
                        scheduleCompare()
                    }

                Toggle("Verify SHA-256", isOn: $verifyChecksum)
                    .onChange(of: verifyChecksum) { _, _ in
                        scheduleCompare()
                    }

                HStack(spacing: 6) {
                    Text("Exclude:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField(".git, .DS_Store", text: $excludePatternsText)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11.5, design: .monospaced))
                        .frame(minWidth: 160, maxWidth: 260)
                        .onSubmit {
                            scheduleCompare()
                        }
                }

                Spacer()

                Toggle("Mirror (Delete Orphans)", isOn: $mirrorMode)
                    .foregroundStyle(mirrorMode ? Color.red : Color.primary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var content: some View {
        if isComparing || isSyncing {
            VStack(spacing: 8) {
                ProgressView()
                Text(isSyncing ? "Syncing files…" : "Comparing directories…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: 8) {
                Text(errorMessage)
                    .foregroundStyle(.red)
                Button("Retry") {
                    scheduleCompare()
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if filteredEntries.isEmpty {
            Text("No items match the current filter.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(filteredEntries) { entry in
                let canDiff = entry.leftEntry != nil && entry.rightEntry != nil && !entry.isDirectory
                HStack(spacing: 10) {
                    // Inclusion checkbox
                    Toggle(
                        "Include \(entry.name)",
                        isOn: Binding(
                            get: { includedIDs.contains(entry.id) },
                            set: { isOn in
                                if isOn {
                                    includedIDs.insert(entry.id)
                                } else {
                                    includedIDs.remove(entry.id)
                                }
                            }
                        )
                    )
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .disabled(entry.status == .identical)
                    .frame(width: 20)

                    // Left column
                    sideCell(entry.leftEntry, displayName: entry.name, isDir: entry.isDirectory)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    // Status indicator
                    statusBadge(entry.status)
                        .frame(width: 88)

                    // Right column
                    sideCell(entry.rightEntry, displayName: entry.name, isDir: entry.isDirectory)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    // Diff button
                    if let left = entry.leftEntry, let right = entry.rightEntry, !entry.isDirectory {
                        Button("Diff") {
                            diffTarget = DiffPair(id: entry.id, leftURL: left.url, rightURL: right.url)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .frame(width: 48)
                        .accessibilityLabel("Diff \(entry.name)")
                    } else {
                        Spacer()
                            .frame(width: 48)
                    }
                }
                .padding(.vertical, 2)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    if canDiff, let left = entry.leftEntry, let right = entry.rightEntry {
                        diffTarget = DiffPair(id: entry.id, leftURL: left.url, rightURL: right.url)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("\(entry.name), \(statusDescription(entry.status))")
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
        }
    }

    @ViewBuilder
    private func sideCell(_ entry: FileEntry?, displayName: String, isDir: Bool) -> some View {
        if let entry {
            HStack(spacing: 6) {
                Image(systemName: isDir ? "folder.fill" : "doc")
                    .foregroundStyle(isDir ? Color.accentColor : Color.secondary)
                    .font(.system(size: 11))
                VStack(alignment: .leading, spacing: 1) {
                    Text(displayName)
                        .font(.system(size: 12))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if !isDir {
                        Text("\(entry.sizeText) · \(entry.modifiedText)")
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } else {
            Text("—")
                .foregroundStyle(.quaternary)
        }
    }

    private func statusBadge(_ status: CompareStatus) -> some View {
        let (label, color) = statusMeta(status)
        return Text(label)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }

    private func statusMeta(_ status: CompareStatus) -> (String, Color) {
        switch status {
        case .leftOnly:  return ("Left →", .blue)
        case .rightOnly: return ("← Right", .purple)
        case .leftNewer: return ("Newer →", .green)
        case .rightNewer: return ("← Newer", .orange)
        case .different: return ("≠ Diff", .red)
        case .identical: return ("= Same", .secondary)
        }
    }

    private func statusDescription(_ status: CompareStatus) -> String {
        switch status {
        case .leftOnly:  return "only in left pane"
        case .rightOnly: return "only in right pane"
        case .leftNewer: return "newer in left pane"
        case .rightNewer: return "newer in right pane"
        case .different: return "different"
        case .identical: return "identical"
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            let diffCount = entries.filter { $0.status != .identical }.count
            Text("\(diffCount) differences · \(includedIDs.count) checked · \(entries.count) items")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            Button("Select Differences in Panes") {
                let leftIDs = Set(entries.filter { $0.status != .identical }.compactMap { $0.leftEntry?.id })
                let rightIDs = Set(entries.filter { $0.status != .identical }.compactMap { $0.rightEntry?.id })
                onSelectDifferences(leftIDs, rightIDs)
                onClose()
            }
            .disabled(diffCount == 0 || isSyncing)

            let l2rLabel = mirrorMode
                ? "Mirror Left → Right (\(leftToRightEntries.count))"
                : "Sync Left → Right (\(leftToRightEntries.count))"
            Button(l2rLabel) {
                requestSync(direction: .leftToRight)
            }
            .disabled(!canSyncLeftToRight || isComparing || isSyncing)

            let r2lLabel = mirrorMode
                ? "Mirror Right → Left (\(rightToLeftEntries.count))"
                : "Sync Right → Left (\(rightToLeftEntries.count))"
            Button(r2lLabel) {
                requestSync(direction: .rightToLeft)
            }
            .disabled(!canSyncRightToLeft || isComparing || isSyncing)

            Button("Close", action: onClose)
                .keyboardShortcut(.cancelAction)
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func requestSync(direction: SyncDirection) {
        let copyEntries = direction.isLeftToRight ? leftToRightEntries : rightToLeftEntries
        if mirrorMode {
            let allOrphans = DirectoryCompareEngine.orphanURLs(
                in: entries,
                mirrorLeftToRight: direction.isLeftToRight
            )
            let topOrphans = Self.topLevelOrphanURLs(from: allOrphans)
            if !topOrphans.isEmpty {
                pendingMirror = PendingMirror(
                    direction: direction,
                    copyEntries: copyEntries,
                    orphanURLs: topOrphans,
                    totalOrphanEntryCount: allOrphans.count
                )
                showMirrorConfirmation = true
                return
            }
        }
        executeSync(direction: direction, copyEntries: copyEntries, orphanURLsToTrash: [])
    }

    private func executeSync(
        direction: SyncDirection,
        copyEntries: [CompareEntry],
        orphanURLsToTrash: [URL]
    ) {
        pendingMirror = nil

        // Fast path for non-recursive sync without orphan deletions: reuse existing ContentView transfer callbacks.
        if !recursive && orphanURLsToTrash.isEmpty {
            let urls = copyEntries.compactMap { direction.isLeftToRight ? $0.leftEntry?.url : $0.rightEntry?.url }
            if direction.isLeftToRight {
                onSyncLeftToRight(urls)
            } else {
                onSyncRightToLeft(urls)
            }
            onClose()
            return
        }

        let sourceRoot = direction.isLeftToRight ? leftDir : rightDir
        let destRoot = direction.isLeftToRight ? rightDir : leftDir
        let shouldCopyInPlace = recursive

        Task {
            isSyncing = true
            errorMessage = nil
            statusMessage = nil

            do {
                let trashedCount = try await Task.detached(priority: .userInitiated) { () -> Int in
                    let fm = FileManager.default
                    var trashed = 0
                    for url in orphanURLsToTrash {
                        try Task.checkCancellation()
                        guard fm.fileExists(atPath: url.path) else { continue }
                        try fm.trashItem(at: url, resultingItemURL: nil)
                        trashed += 1
                    }

                    if shouldCopyInPlace {
                        try Self.copyEntriesPreservingRelativePaths(
                            copyEntries,
                            isLeftToRight: direction.isLeftToRight,
                            sourceRoot: sourceRoot,
                            destRoot: destRoot,
                            fm: fm
                        )
                    }
                    return trashed
                }.value

                guard !Task.isCancelled else { return }

                if !shouldCopyInPlace {
                    let urls = copyEntries.compactMap { direction.isLeftToRight ? $0.leftEntry?.url : $0.rightEntry?.url }
                    if !urls.isEmpty {
                        if direction.isLeftToRight {
                            onSyncLeftToRight(urls)
                        } else {
                            onSyncRightToLeft(urls)
                        }
                        onClose()
                        return
                    }
                }

                isSyncing = false
                if trashedCount > 0 {
                    statusMessage = "Synced \(copyEntries.count), trashed \(trashedCount) orphan(s)."
                } else {
                    statusMessage = "Synced \(copyEntries.count) item(s)."
                }
                scheduleCompare()
            } catch is CancellationError {
                isSyncing = false
            } catch {
                isSyncing = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func scheduleCompare() {
        compareTask?.cancel()
        let left = leftDir
        let right = rightDir
        let hidden = includeHidden
        let checksum = verifyChecksum
        let isRecursive = recursive
        let patterns = excludePatterns

        compareTask = Task {
            isComparing = true
            errorMessage = nil
            do {
                let result = try await DirectoryCompareEngine.compare(
                    leftDir: left,
                    rightDir: right,
                    includeHidden: hidden,
                    verifyChecksum: checksum,
                    recursive: isRecursive,
                    excludePatterns: patterns
                )
                guard !Task.isCancelled else { return }
                entries = result
                includedIDs = Set(result.filter { $0.status != .identical }.map(\.id))
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
            if !Task.isCancelled {
                isComparing = false
            }
        }
    }

    /// Filters out orphan URLs whose ancestor directory is already included in `urls`,
    /// so `trashItem` is called once per orphan subtree.
    nonisolated private static func topLevelOrphanURLs(from urls: [URL]) -> [URL] {
        let sorted = urls.sorted {
            $0.standardizedFileURL.pathComponents.count < $1.standardizedFileURL.pathComponents.count
        }
        var kept: [URL] = []
        var keptPrefixes: [String] = []
        for url in sorted {
            let path = url.standardizedFileURL.path
            let isDescendant = keptPrefixes.contains { prefix in
                path == prefix || path.hasPrefix(prefix + "/")
            }
            if !isDescendant {
                kept.append(url)
                keptPrefixes.append(path)
            }
        }
        return kept
    }

    nonisolated private static func copyEntriesPreservingRelativePaths(
        _ entries: [CompareEntry],
        isLeftToRight: Bool,
        sourceRoot: URL,
        destRoot: URL,
        fm: FileManager
    ) throws {
        // Process shallower paths first so copying a whole orphan directory skips its already-copied children.
        let sorted = entries.sorted {
            $0.name.split(separator: "/").count < $1.name.split(separator: "/").count
        }
        var copiedDirectoryPrefixes: [String] = []

        for entry in sorted {
            try Task.checkCancellation()
            let relPath = entry.name
            if copiedDirectoryPrefixes.contains(where: { relPath.hasPrefix($0 + "/") }) {
                continue
            }

            guard let sourceEntry = isLeftToRight ? entry.leftEntry : entry.rightEntry else {
                continue
            }
            let srcURL = sourceEntry.url
            let dstURL = destRoot.appendingPathComponent(relPath)

            // Guard against path mismatch.
            guard srcURL.standardizedFileURL.path.hasPrefix(sourceRoot.standardizedFileURL.path) else {
                continue
            }

            let parentDir = dstURL.deletingLastPathComponent()
            if !fm.fileExists(atPath: parentDir.path) {
                try fm.createDirectory(at: parentDir, withIntermediateDirectories: true)
            }

            if sourceEntry.isDirectory {
                if !fm.fileExists(atPath: dstURL.path) {
                    try fm.copyItem(at: srcURL, to: dstURL)
                    copiedDirectoryPrefixes.append(relPath)
                } else {
                    var isDir: ObjCBool = false
                    fm.fileExists(atPath: dstURL.path, isDirectory: &isDir)
                    if !isDir.boolValue {
                        try fm.trashItem(at: dstURL, resultingItemURL: nil)
                        try fm.copyItem(at: srcURL, to: dstURL)
                        copiedDirectoryPrefixes.append(relPath)
                    }
                }
            } else {
                if fm.fileExists(atPath: dstURL.path) {
                    var isDir: ObjCBool = false
                    fm.fileExists(atPath: dstURL.path, isDirectory: &isDir)
                    if isDir.boolValue {
                        try fm.trashItem(at: dstURL, resultingItemURL: nil)
                        try fm.copyItem(at: srcURL, to: dstURL)
                    } else {
                        let stagedURL = parentDir.appendingPathComponent(".dopus-sync-\(UUID().uuidString)")
                        try fm.copyItem(at: srcURL, to: stagedURL)
                        _ = try fm.replaceItemAt(dstURL, withItemAt: stagedURL)
                    }
                } else {
                    try fm.copyItem(at: srcURL, to: dstURL)
                }
            }
        }
    }
}
