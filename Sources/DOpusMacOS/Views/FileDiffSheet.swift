import AppKit
import DOpusCore
import SwiftUI

/// Native SwiftUI side-by-side split text diff viewer sheet.
struct FileDiffSheet: View {
    let leftURL: URL
    let rightURL: URL
    let onClose: () -> Void

    @State private var result: TextDiffResult?
    @State private var isLoading = true
    @State private var isBinaryError = false
    @State private var errorMessage: String?
    @State private var ignoreWhitespace = false
    @State private var ignoreCase = false
    @State private var currentDiffCursor: Int?

    private struct ReloadKey: Equatable {
        let leftURL: URL
        let rightURL: URL
        let ignoreWhitespace: Bool
        let ignoreCase: Bool
    }

    private var reloadKey: ReloadKey {
        ReloadKey(
            leftURL: leftURL,
            rightURL: rightURL,
            ignoreWhitespace: ignoreWhitespace,
            ignoreCase: ignoreCase
        )
    }

    private var diffRowIDs: [Int] {
        result?.rows.filter { $0.kind != .unchanged }.map(\.id) ?? []
    }

    private var focusedRowID: Int? {
        guard let cursor = currentDiffCursor, diffRowIDs.indices.contains(cursor) else { return nil }
        return diffRowIDs[cursor]
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                header
                Divider()
                toolbar(proxy: proxy)
                Divider()
                columnHeaders
                Divider()
                content
                Divider()
                footer
            }
            .frame(minWidth: 880, idealWidth: 960, maxWidth: 1080, minHeight: 540, idealHeight: 600)
            .accessibilityIdentifier("sheet.diff")
            .task(id: reloadKey) {
                await loadDiff()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.left.arrow.right.square")
                .font(.title3)
                .foregroundStyle(Color.accentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(leftURL.lastPathComponent)  ↔  \(rightURL.lastPathComponent)")
                    .font(.headline)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Text("Left: \(leftURL.path)")
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("vs")
                        .foregroundStyle(.tertiary)
                    Text("Right: \(rightURL.path)")
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()

            if let summary = result?.summary {
                diffStatsBadge(summary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func diffStatsBadge(_ summary: DiffSummary) -> some View {
        HStack(spacing: 6) {
            Text("+\(summary.added)")
                .foregroundStyle(.green)
            Text("/")
                .foregroundStyle(.tertiary)
            Text("-\(summary.removed)")
                .foregroundStyle(.red)
            Text("/")
                .foregroundStyle(.tertiary)
            Text("~\(summary.changed)")
                .foregroundStyle(.orange)
        }
        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color.secondary.opacity(0.10))
        .clipShape(Capsule())
        .accessibilityLabel("\(summary.added) added, \(summary.removed) removed, \(summary.changed) changed")
    }

    private func toolbar(proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 12) {
            Toggle("Ignore Whitespace", isOn: $ignoreWhitespace)
            Toggle("Ignore Case", isOn: $ignoreCase)

            Spacer()

            if !diffRowIDs.isEmpty {
                let positionText = currentDiffCursor.map { "\($0 + 1) / \(diffRowIDs.count)" } ?? "0 / \(diffRowIDs.count)"
                Text(positionText)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Button {
                navigateDiff(step: -1, proxy: proxy)
            } label: {
                Label("Prev Diff", systemImage: "chevron.up")
            }
            .keyboardShortcut(.upArrow, modifiers: .option)
            .disabled(diffRowIDs.isEmpty)

            Button {
                navigateDiff(step: 1, proxy: proxy)
            } label: {
                Label("Next Diff", systemImage: "chevron.down")
            }
            .keyboardShortcut(.downArrow, modifiers: .option)
            .disabled(diffRowIDs.isEmpty)

            Button("Close", action: onClose)
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var columnHeaders: some View {
        HStack(spacing: 0) {
            Text(leftURL.lastPathComponent)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)

            Divider()

            Text(rightURL.lastPathComponent)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(NSColor.controlBackgroundColor))
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            VStack(spacing: 8) {
                ProgressView()
                Text("Comparing files…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(NSColor.textBackgroundColor))
        } else if isBinaryError {
            VStack(spacing: 10) {
                Image(systemName: "doc.badge.gearshape")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("Binary file — text diff unavailable")
                    .font(.headline)
                if let errorMessage {
                    Text(errorMessage)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(NSColor.textBackgroundColor))
        } else if let errorMessage {
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.title2)
                    .foregroundStyle(.orange)
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(NSColor.textBackgroundColor))
        } else if let result {
            VStack(spacing: 0) {
                if result.summary.totalChanges == 0 {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(result.rows.isEmpty ? "Both files are empty and identical." : "Files are identical under current diff options.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.green.opacity(0.08))
                }

                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(result.rows) { row in
                            diffRowView(row, isFocused: row.id == focusedRowID)
                                .id(row.id)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .background(Color(NSColor.textBackgroundColor))
            }
        }
    }

    private func diffRowView(_ row: DiffRow, isFocused: Bool) -> some View {
        HStack(spacing: 0) {
            sideLineCell(
                lineNumber: row.leftLineNumber,
                text: row.leftText,
                background: leftBackground(for: row.kind),
                marker: leftMarker(for: row.kind),
                markerColor: leftMarkerColor(for: row.kind)
            )
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()

            sideLineCell(
                lineNumber: row.rightLineNumber,
                text: row.rightText,
                background: rightBackground(for: row.kind),
                marker: rightMarker(for: row.kind),
                markerColor: rightMarkerColor(for: row.kind)
            )
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay(alignment: .leading) {
            if isFocused {
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: 3)
            }
        }
        .overlay {
            if isFocused {
                Rectangle()
                    .strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1)
            }
        }
    }

    private func sideLineCell(
        lineNumber: Int?,
        text: String,
        background: Color,
        marker: String,
        markerColor: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Text(lineNumber.map(String.init) ?? "")
                .font(.system(size: 11, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
                .frame(width: 44, alignment: .trailing)
                .padding(.trailing, 6)
                .padding(.vertical, 1.5)

            Text(marker)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(markerColor)
                .frame(width: 14, alignment: .center)
                .padding(.vertical, 1.5)

            Text(text.isEmpty ? " " : text)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 8)
                .padding(.vertical, 1.5)
        }
        .background(background)
    }

    private func leftBackground(for kind: DiffRowKind) -> Color {
        switch kind {
        case .unchanged: return .clear
        case .added:     return Color.secondary.opacity(0.05)
        case .removed:   return Color.red.opacity(0.14)
        case .changed:   return Color.orange.opacity(0.14)
        }
    }

    private func rightBackground(for kind: DiffRowKind) -> Color {
        switch kind {
        case .unchanged: return .clear
        case .added:     return Color.green.opacity(0.14)
        case .removed:   return Color.secondary.opacity(0.05)
        case .changed:   return Color.orange.opacity(0.14)
        }
    }

    private func leftMarker(for kind: DiffRowKind) -> String {
        switch kind {
        case .removed: return "-"
        case .changed: return "~"
        default:       return " "
        }
    }

    private func rightMarker(for kind: DiffRowKind) -> String {
        switch kind {
        case .added:   return "+"
        case .changed: return "~"
        default:       return " "
        }
    }

    private func leftMarkerColor(for kind: DiffRowKind) -> Color {
        switch kind {
        case .removed: return .red
        case .changed: return .orange
        default:       return .clear
        }
    }

    private func rightMarkerColor(for kind: DiffRowKind) -> Color {
        switch kind {
        case .added:   return .green
        case .changed: return .orange
        default:       return .clear
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if let result {
                Text("\(result.rows.count) lines · \(result.summary.totalChanges) changed rows")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("Shortcuts: ⌥↑ Prev · ⌥↓ Next · Esc Close")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func navigateDiff(step: Int, proxy: ScrollViewProxy) {
        let ids = diffRowIDs
        guard !ids.isEmpty else { return }

        let nextCursor: Int
        if let current = currentDiffCursor {
            nextCursor = (current + step + ids.count) % ids.count
        } else {
            nextCursor = step > 0 ? 0 : ids.count - 1
        }
        currentDiffCursor = nextCursor
        let targetID = ids[nextCursor]
        withAnimation(.easeInOut(duration: 0.15)) {
            proxy.scrollTo(targetID, anchor: .center)
        }
    }

    private func loadDiff() async {
        isLoading = true
        isBinaryError = false
        errorMessage = nil
        currentDiffCursor = nil

        do {
            let computed = try await TextDiffEngine.diffFiles(
                leftURL: leftURL,
                rightURL: rightURL,
                ignoreWhitespace: ignoreWhitespace,
                ignoreCase: ignoreCase
            )
            guard !Task.isCancelled else { return }
            result = computed
        } catch is CancellationError {
            return
        } catch let diffError as TextDiffError {
            guard !Task.isCancelled else { return }
            result = nil
            if case .binaryFile = diffError {
                isBinaryError = true
            }
            errorMessage = diffError.localizedDescription
        } catch {
            guard !Task.isCancelled else { return }
            result = nil
            errorMessage = error.localizedDescription
        }

        if !Task.isCancelled {
            isLoading = false
        }
    }
}
