import DOpusCore
import SwiftUI

/// Tier 2 — full expandable operations drawer showing all queued/active/done cards.
struct OperationsDrawer: View {
    @ObservedObject var queue: OperationsQueue

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 1) {
                ForEach(queue.operations) { op in
                    OperationCard(op: op, onCancel: { queue.cancel(id: op.id) },
                                  onDismiss: { queue.dismiss(id: op.id) })
                }
            }
        }
        .frame(minHeight: 160, maxHeight: 360)
        .background(Color(NSColor.controlBackgroundColor))
    }
}

// MARK: - Individual operation card

private struct OperationCard: View {
    let op: FileOperation
    let onCancel: () -> Void
    let onDismiss: () -> Void

    @State private var showOutput = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Header row
            HStack(spacing: 8) {
                statusIcon
                    .frame(width: 16)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(op.kind.label)
                            .font(.system(size: 12, weight: .semibold))
                        Text(op.description)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    if case .running = op.state, !op.currentItem.isEmpty {
                        HStack(spacing: 8) {
                            Text(op.currentItem)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            if op.totalBytes > 0 {
                                Text("\(ByteCountFormatter.string(fromByteCount: op.completedBytes, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: op.totalBytes, countStyle: .file))")
                                    .font(.system(size: 10, design: .monospaced))
                            }
                        }
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    }

                    if case .failed(let msg) = op.state {
                        Text(msg)
                            .font(.system(size: 10))
                            .foregroundStyle(.red)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 0)

                // Items count
                if op.totalItems > 0 {
                    Text("\(op.completedItems)/\(op.totalItems)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                // State badge
                stateBadge

                // Cancel / Dismiss button
                if !op.state.isTerminal {
                    Button { onCancel() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                } else {
                    Button { onDismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tertiary)
                }
            }

            // Progress bar — determinate when fraction is known, indeterminate otherwise
            if case .running = op.state {
                if let frac = op.progress {
                    HStack(spacing: 8) {
                        ProgressView(value: frac)
                            .progressViewStyle(.linear)
                            .scaleEffect(x: 1, y: 0.7)
                        Text("\(Int(frac * 100))%")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 34, alignment: .trailing)
                    }
                    .padding(.leading, 24)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .scaleEffect(x: 1, y: 0.7)
                        .padding(.leading, 24)
                }
            }

            // Shell output (expandable)
            if !op.output.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { showOutput.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: showOutput ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9))
                        Text("Output (\(op.output.count) lines)")
                            .font(.system(size: 10))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.leading, 24)
                }
                .buttonStyle(.plain)

                if showOutput {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 1) {
                            ForEach(op.output.indices, id: \.self) { i in
                                Text(op.output[i])
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(6)
                    }
                    .frame(minHeight: 80, maxHeight: 180)
                    .background(Color(NSColor.textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .padding(.leading, 24)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(cardBackground)
    }

    private var cardBackground: some View {
        Group {
            if case .failed = op.state {
                Color.red.opacity(0.06)
            } else if case .running = op.state {
                Color.accentColor.opacity(0.04)
            } else {
                Color(NSColor.windowBackgroundColor)
            }
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch op.state {
        case .queued:
            Image(systemName: "clock")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        case .running:
            Image(systemName: op.kind.icon)
                .font(.system(size: 12))
                .foregroundStyle(Color.accentColor)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.green)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.red)
        case .cancelled:
            Image(systemName: "minus.circle")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var stateBadge: some View {
        switch op.state {
        case .queued:
            Text("Queued")
                .font(.system(size: 9))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.secondary.opacity(0.12))
                .clipShape(Capsule())
                .foregroundStyle(.secondary)
        case .running:
            EmptyView()
        case .completed:
            Text("Done")
                .font(.system(size: 9))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.green.opacity(0.12))
                .clipShape(Capsule())
                .foregroundStyle(.green)
        case .cancelled:
            Text("Cancelled")
                .font(.system(size: 9))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.secondary.opacity(0.10))
                .clipShape(Capsule())
                .foregroundStyle(.secondary)
        case .failed:
            EmptyView()
        }
    }
}
