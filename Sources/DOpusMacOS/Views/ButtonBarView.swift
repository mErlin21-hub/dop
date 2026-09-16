import DOpusCore
import SwiftUI
import AppKit

/// Enhanced button bar view with full command execution integration.
/// Renders 4 rows × 10 columns of customizable function-key buttons.
/// Each button can trigger pane commands, shell scripts, or navigation.
///
/// Usage:
///   ButtonBarView(onCommand: { cmd in ... })
///
/// The button layout and configuration is managed by ButtonBarStore.
/// Right-click any button to edit or clear it.
package struct ButtonBarView: View {
    /// Called when a button is clicked. Caller is responsible for handling the command.
    package let onCommand: (UserCommand) -> Void

    @ObservedObject private var store = ButtonBarStore.shared
    @AppStorage("settings.buttonBarRows") private var rowCount: Int = 4
    @State private var editingCoord: SlotCoord?

    /// Function key modifier labels by row (F1–F10, ⇧F1–⇧F10, ⌥F1–⌥F10, ⌃F1–⌃F10).
    private static let rowModifiers = ["", "⇧", "⌥", "⌃"]

    package init(onCommand: @escaping (UserCommand) -> Void) {
        self.onCommand = onCommand
    }

    package var body: some View {
        VStack(spacing: 1) {
            ForEach(0..<min(rowCount, store.rows.count), id: \.self) { rowIdx in
                let mod = Self.rowModifiers[min(rowIdx, Self.rowModifiers.count - 1)]
                HStack(spacing: 1) {
                    ForEach(0..<ButtonBarStore.numCols, id: \.self) { colIdx in
                        let slot = store.rows[rowIdx][colIdx]
                        let keyLabel = "\(mod)F\(colIdx + 1)"
                        
                        FnKeyButtonView(
                            keyLabel: keyLabel,
                            label: slot.label,
                            hasAction: slot.hasAction,
                            color: slot.colorHex.flatMap { Color(hex: $0) }
                        ) {
                            if let cmd = slot.userCommand {
                                onCommand(cmd)
                            }
                        }
                        .contextMenu {
                            Button("Edit \(keyLabel)\u{2026}") {
                                editingCoord = SlotCoord(row: rowIdx, col: colIdx)
                            }
                            if slot.kind != .none {
                                Divider()
                                Button("Clear") {
                                    store.updateSlot(row: rowIdx, col: colIdx, with: ButtonSlot())
                                }
                            }
                            Divider()
                            Button("Reset Row \(rowIdx + 1) to Defaults") {
                                store.resetRow(rowIdx)
                            }
                        }
                    }
                }
                .frame(height: 28)
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
        .sheet(item: $editingCoord) { coord in
            ButtonSlotEditSheet(
                row: coord.row,
                col: coord.col,
                original: store.rows[coord.row][coord.col]
            ) { updated in
                store.updateSlot(row: coord.row, col: coord.col, with: updated)
                editingCoord = nil
            } onCancel: {
                editingCoord = nil
            }
        }
    }

    private struct SlotCoord: Identifiable {
        let row: Int
        let col: Int
        var id: String { "\(row)-\(col)" }
    }
}

// MARK: - Individual button component

private struct FnKeyButtonView: View {
    let keyLabel: String
    let label: String
    let hasAction: Bool
    let color: Color?
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack {
                // Background with optional color tint
                Group {
                    if let tint = color {
                        tint.opacity(isHovered ? 0.50 : 0.30)
                    } else if isHovered && hasAction {
                        Color.accentColor.opacity(0.12)
                    } else {
                        Color.secondary.opacity(0.06)
                    }
                }

                // Key shortcut badge in top-left corner
                VStack {
                    HStack {
                        Text(keyLabel)
                            .font(.system(size: 7, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.leading, 3)
                            .padding(.top, 2)
                        Spacer()
                    }
                    Spacer()
                }

                // Command label — centred
                Text(label)
                    .font(.system(size: 11, weight: hasAction ? .medium : .regular))
                    .foregroundStyle(hasAction ? .primary : .tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, 4)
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

// Color.init(hex:) is defined in ButtonBarStore and is available via ButtonBarStore import
