import DOpusCore
import SwiftUI

/// Tier 1 — always-visible one-line summary of the operations queue.
/// Disappears when there are no operations. Tapping the chevron expands the drawer.
struct CompactOperationStrip: View {
    @ObservedObject var queue: OperationsQueue
    @Binding var isExpanded: Bool

    var body: some View {
        if queue.isEmpty { EmptyView() } else { strip }
    }

    private var strip: some View {
        HStack(spacing: 8) {
            // Icon + kind label
            if let op = activeDisplayOperation {
                Image(systemName: op.kind.icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 14)

                // Primary status text
                Group {
                    switch op.state {
                    case .running:
                        if op.progress != nil {
                            Text("\(op.kind.label)  \(op.currentItem.isEmpty ? op.description : op.currentItem)")
                                .lineLimit(1)
                                .truncationMode(.middle)
                        } else {
                            Text("\(op.kind.label)  \(op.description)")
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    case .queued:
                        Text("\(op.kind.label)  \(op.description)  — queued")
                            .lineLimit(1)
                            .truncationMode(.middle)
                    case .completed:
                        Text("\(op.kind.label) completed")
                            .lineLimit(1)
                    case .failed(let e):
                        Text("Failed: \(e)")
                            .lineLimit(1)
                            .foregroundStyle(.red)
                    case .cancelled:
                        Text("\(op.kind.label) cancelled")
                            .lineLimit(1)
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(primaryForeground(for: op))

                // Inline progress bar — indeterminate when progress is nil (e.g. shell commands)
                if case .running = op.state {
                    if let frac = op.progress {
                        ProgressView(value: frac)
                            .progressViewStyle(.linear)
                            .frame(width: 90)
                            .scaleEffect(x: 1, y: 0.6)
                        if op.totalBytes > 0 {
                            Text("\(formatBytes(op.completedBytes)) / \(formatBytes(op.totalBytes))")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Text("\(Int(frac * 100))%")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 34, alignment: .trailing)
                    } else {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .frame(width: 90)
                            .scaleEffect(x: 1, y: 0.6)
                    }
                }
            }

            Spacer(minLength: 0)

            // Queued badge
            if queue.queuedCount > 0 {
                Text("+\(queue.queuedCount) queued")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(Capsule())
            }

            // Clear done button
            if queue.operations.allSatisfy({ $0.state.isTerminal }) {
                Button("Clear") { queue.dismissDone() }
                    .font(.system(size: 10))
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
            }

            // Expand/collapse chevron
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() }
            } label: {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .padding(.trailing, 2)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color(NSColor.windowBackgroundColor))
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private var activeDisplayOperation: FileOperation? {
        queue.firstRunning
            ?? queue.operations.last(where: { if case .failed = $0.state { return true }; return false })
            ?? queue.operations.last
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func primaryForeground(for op: FileOperation) -> Color {
        if case .failed = op.state { return .red }
        return .primary
    }
}
