import SwiftUI
import AppKit

/// Total-Commander-style function-key button bar spanning the full window width.
/// Four configurable rows of 10 slots each; row 1 has default TC-style assignments.
struct BottomButtonBar: View {
    let onTrigger: (UserCommand) -> Void

    @AppStorage("settings.buttonBarRows") private var rowCount: Int = 4

    typealias Slot = (fKey: Int, label: String, command: UserCommand?)

    static let defaultRows: [[Slot]] = [
        // Row 1 — TC defaults
        [(1, "",        nil),
         (2, "Rename",  .pane(.rename)),
         (3, "View",    .pane(.quickLook)),
         (4, "Edit",    nil),
         (5, "Copy",    .pane(.copyToOther)),
         (6, "Move",    .pane(.moveToOther)),
         (7, "New Dir", .pane(.newFolder)),
         (8, "Delete",  .pane(.moveToTrash)),
         (9, "",        nil),
         (10,"",        nil)],
        // Row 2 — blank / configurable
        [(1,"",nil),(2,"",nil),(3,"",nil),(4,"",nil),(5,"",nil),
         (6,"",nil),(7,"",nil),(8,"",nil),(9,"",nil),(10,"",nil)],
        // Row 3 — blank / configurable
        [(1,"",nil),(2,"",nil),(3,"",nil),(4,"",nil),(5,"",nil),
         (6,"",nil),(7,"",nil),(8,"",nil),(9,"",nil),(10,"",nil)],
        // Row 4 — blank / configurable
        [(1,"",nil),(2,"",nil),(3,"",nil),(4,"",nil),(5,"",nil),
         (6,"",nil),(7,"",nil),(8,"",nil),(9,"",nil),(10,"",nil)],
    ]

    var body: some View {
        VStack(spacing: 1) {
            ForEach(Array(Self.defaultRows.prefix(max(1, rowCount)).enumerated()), id: \.offset) { rowIdx, row in
                HStack(spacing: 1) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, slot in
                        FnKeyButton(fKey: slot.fKey, label: slot.label, hasAction: slot.command != nil) {
                            if let cmd = slot.command { onTrigger(cmd) }
                        }
                    }
                }
                .frame(height: 28)
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
    }
}

private struct FnKeyButton: View {
    let fKey: Int
    let label: String
    let hasAction: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topLeading) {
                Group {
                    if isHovered && hasAction {
                        Color.accentColor.opacity(0.12)
                    } else {
                        Color.secondary.opacity(0.06)
                    }
                }

                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Text("F\(fKey)")
                            .font(.system(size: 8, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.leading, 4)
                            .padding(.top, 2)
                        Spacer()
                    }
                    Spacer(minLength: 0)
                    Text(label)
                        .font(.system(size: 11))
                        .foregroundStyle(hasAction ? .primary : .tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.horizontal, 3)
                        .padding(.bottom, 3)
                }
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .frame(height: 28)
        .overlay(
            Rectangle()
                .stroke(Color.secondary.opacity(0.18), lineWidth: 0.5)
        )
        .onHover { isHovered = $0 }
    }
}
