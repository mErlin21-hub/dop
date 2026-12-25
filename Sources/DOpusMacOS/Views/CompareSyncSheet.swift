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

    let leftDir: URL
    let rightDir: URL
    let includeHidden: Bool
    let onSelectDifferences: (Set<String>, Set<String>) -> Void
    let onSyncLeftToRight: ([URL]) -> Void
    let onSyncRightToLeft: ([URL]) -> Void
    let onClose: () -> Void

    @State private var entries: [CompareEntry] = []
    @State private var filter: FilterMode = .all
    @State private var verifyChecksum = false
    @State private var isComparing = false
    @State private var errorMessage: String?
    @State private var compareTask: Task<Void, Never>?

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

    private var leftToRightURLs: [URL] {
        entries
            .filter { $0.status == .leftOnly || $0.status == .leftNewer || $0.status == .different }
            .compactMap { $0.leftEntry?.url }
    }

    private var rightToLeftURLs: [URL] {
        entries
            .filter { $0.status == .rightOnly || $0.status == .rightNewer || $0.status == .different }
            .compactMap { $0.rightEntry?.url }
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
        .frame(minWidth: 800, minHeight: 520)
        .accessibilityIdentifier("sheet.compare")
        .onAppear { scheduleCompare() }
        .onDisappear {
            compareTask?.cancel()
            compareTask = nil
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
                    Text("vs")
                        .foregroundStyle(.tertiary)
                    Text("Right: \(rightDir.path)")
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Picker("Filter", selection: $filter) {
                ForEach(FilterMode.allCases) { f in
                    Text(f.rawValue).tag(f)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 440)

            Toggle("Verify SHA-256", isOn: $verifyChecksum)
                .onChange(of: verifyChecksum) { _, _ in
                    scheduleCompare()
                }

            Spacer()

            Button {
                scheduleCompare()
            } label: {
                Label("Re-compare", systemImage: "arrow.clockwise")
            }
            .disabled(isComparing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var content: some View {
        if isComparing {
            VStack(spacing: 8) {
                ProgressView()
                Text("Comparing directories…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            Text(errorMessage)
                .foregroundStyle(.red)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if filteredEntries.isEmpty {
            Text("No items match the current filter.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(filteredEntries) { entry in
                HStack(spacing: 10) {
                    // Left column
                    sideCell(entry.leftEntry, isDir: entry.isDirectory)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    // Status indicator
                    statusBadge(entry.status)
                        .frame(width: 96)

                    // Right column
                    sideCell(entry.rightEntry, isDir: entry.isDirectory)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(entry.name), \(statusDescription(entry.status))")
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
        }
    }

    @ViewBuilder
    private func sideCell(_ entry: FileEntry?, isDir: Bool) -> some View {
        if let entry {
            HStack(spacing: 6) {
                Image(systemName: isDir ? "folder.fill" : "doc")
                    .foregroundStyle(isDir ? Color.accentColor : Color.secondary)
                    .font(.system(size: 11))
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.name)
                        .font(.system(size: 12))
                        .lineLimit(1)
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
            Text("\(diffCount) differences across \(entries.count) items")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            Button("Select Differences in Panes") {
                let leftIDs = Set(entries.filter { $0.status != .identical }.compactMap { $0.leftEntry?.id })
                let rightIDs = Set(entries.filter { $0.status != .identical }.compactMap { $0.rightEntry?.id })
                onSelectDifferences(leftIDs, rightIDs)
                onClose()
            }
            .disabled(diffCount == 0)

            Button("Sync Left → Right (\(leftToRightURLs.count))") {
                onSyncLeftToRight(leftToRightURLs)
                onClose()
            }
            .disabled(leftToRightURLs.isEmpty)

            Button("Sync Right → Left (\(rightToLeftURLs.count))") {
                onSyncRightToLeft(rightToLeftURLs)
                onClose()
            }
            .disabled(rightToLeftURLs.isEmpty)

            Button("Close", action: onClose)
                .keyboardShortcut(.cancelAction)
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func scheduleCompare() {
        compareTask?.cancel()
        let left = leftDir
        let right = rightDir
        let hidden = includeHidden
        let checksum = verifyChecksum
        compareTask = Task {
            isComparing = true
            errorMessage = nil
            do {
                let result = try await DirectoryCompareEngine.compare(
                    leftDir: left,
                    rightDir: right,
                    includeHidden: hidden,
                    verifyChecksum: checksum
                )
                guard !Task.isCancelled else { return }
                entries = result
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
}
