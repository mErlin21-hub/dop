import DOpusCore
import SwiftUI

/// Modal sheet for editing one button bar slot.
/// Presented by `ButtonBarView` when the user right-clicks a slot and chooses "Edit…".
struct ButtonSlotEditSheet: View {

    let row: Int     // 0-based
    let col: Int     // 0-based
    let original: ButtonSlot
    let onSave: (ButtonSlot) -> Void
    let onCancel: () -> Void

    @State private var label: String
    @State private var kind: ButtonSlot.SlotKind
    @State private var selectedPaneCmd: PaneCommand
    @State private var shellTemplate: String
    @State private var useCustomColor: Bool
    @State private var slotColor: Color
    @State private var openInTerminal: Bool
    @State private var navigatePath: String

    init(
        row: Int, col: Int,
        original: ButtonSlot,
        onSave: @escaping (ButtonSlot) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.row = row
        self.col = col
        self.original = original
        self.onSave = onSave
        self.onCancel = onCancel
        _label           = State(initialValue: original.label)
        _kind            = State(initialValue: original.kind)
        _selectedPaneCmd = State(
            initialValue: PaneCommand(rawValue: original.paneCommandRaw) ?? .copyToOther
        )
        _shellTemplate   = State(initialValue: original.shellTemplate)
        _useCustomColor  = State(initialValue: original.colorHex != nil)
        _slotColor       = State(
            initialValue: original.colorHex.flatMap { Color(hex: $0) } ?? .accentColor
        )
        _openInTerminal  = State(initialValue: original.openInTerminal)
        _navigatePath    = State(initialValue: original.navigatePath)
    }

    // MARK: - Body

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            form
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            Divider()
            footer
        }
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Sections

    private static let rowModifiers = ["", "⇧", "⌥", "⌃"]

    private var keyLabel: String {
        let mod = Self.rowModifiers[min(max(row, 0), Self.rowModifiers.count - 1)]
        return "\(mod)F\(col + 1)"
    }

    private var canSave: Bool {
        switch kind {
        case .none, .pane:
            return true
        case .shell:
            return !shellTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .navigate:
            return !navigatePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Configure \(keyLabel)")
                    .font(.headline)
                Text("Row \(row + 1), column \(col + 1)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Label
            row(label: "Label") {
                HStack(spacing: 6) {
                    TextField("Button label", text: $label)
                        .textFieldStyle(.roundedBorder)
                    if kind == .pane {
                        Button("↑") { label = selectedPaneCmd.label }
                            .help("Fill from command name")
                            .buttonStyle(.borderless)
                    }
                }
            }

            // Type
            row(label: "Type") {
                Picker("", selection: $kind) {
                    Text("None").tag(ButtonSlot.SlotKind.none)
                    Text("Built-in").tag(ButtonSlot.SlotKind.pane)
                    Text("Shell").tag(ButtonSlot.SlotKind.shell)
                    Text("Navigate").tag(ButtonSlot.SlotKind.navigate)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            // Built-in command picker
            if kind == .pane {
                row(label: "Command") {
                    Picker("", selection: $selectedPaneCmd) {
                        ForEach(paneCommandGroups, id: \.category) { group in
                            Section(group.category) {
                                ForEach(group.commands) { cmd in
                                    Text(cmd.label).tag(cmd)
                                }
                            }
                        }
                    }
                    .labelsHidden()
                }
            }

            // Color
            row(label: "Color") {
                HStack(spacing: 10) {
                    Toggle("", isOn: $useCustomColor)
                        .toggleStyle(.switch)
                        .labelsHidden()
                    if useCustomColor {
                        ColorPicker("", selection: $slotColor, supportsOpacity: false)
                            .labelsHidden()
                            .frame(width: 44)
                    } else {
                        Text("Default")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // Navigate path
            if kind == .navigate {
                row(label: "Path") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            TextField("e.g.  ~/Documents", text: $navigatePath)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.body, design: .monospaced))
                            Button("Browse…") { browseForFolder() }
                        }
                        HStack(spacing: 8) {
                            ForEach([
                                ("~", "Home"),
                                ("~/Desktop", "Desktop"),
                                ("~/Documents", "Documents"),
                                ("~/Downloads", "Downloads"),
                            ], id: \.0) { path, name in
                                Button(name) { navigatePath = path }
                                    .buttonStyle(.borderless)
                                    .font(.caption)
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                }
            }

            // Shell template (supports multi-line chaining & {r:Prompt})
            if kind == .shell {
                row(label: "Template") {
                    VStack(alignment: .leading, spacing: 6) {
                        TextEditor(text: $shellTemplate)
                            .font(.system(.body, design: .monospaced))
                            .frame(height: 68)
                            .padding(4)
                            .background(Color(NSColor.textBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(Color.primary.opacity(0.18), lineWidth: 1)
                            )
                        Text("One command per line to chain commands sequentially.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        tokenReference
                    }
                }
                row(label: "Terminal") {
                    Toggle("Run in new Terminal window", isOn: $openInTerminal)
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            Button("Clear Slot") {
                label = ""; kind = .none
                shellTemplate = ""
                useCustomColor = false
                openInTerminal = false
                navigatePath = ""
            }
            .foregroundStyle(.secondary)
            Spacer()
            Button("Cancel", action: onCancel)
                .keyboardShortcut(.cancelAction)
            Button("Save") { save() }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // MARK: - Helpers

    @ViewBuilder
    private func row<Content: View>(label labelText: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(labelText)
                .frame(width: 72, alignment: .trailing)
                .foregroundStyle(.secondary)
            content()
        }
    }

    private var tokenReference: some View {
        let row1: [(String, String)] = [
            ("{f}", "filename"), ("{F}", "all names"),
            ("{p}", "path"),     ("{P}", "all paths"),
        ]
        let row2: [(String, String)] = [
            ("{s}", "source"),   ("{d}", "dest"),
            ("{v:name}", "var"), ("{r:Prompt}", "ask"),
        ]
        return VStack(alignment: .leading, spacing: 5) {
            tokenRow(row1)
            tokenRow(row2)
        }
    }

    private func tokenRow(_ tokens: [(String, String)]) -> some View {
        HStack(spacing: 14) {
            ForEach(tokens, id: \.0) { token, desc in
                VStack(alignment: .leading, spacing: 1) {
                    Text(token)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.primary)
                    Text(desc)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private struct CommandGroup {
        let category: String
        let commands: [PaneCommand]
    }

    private var paneCommandGroups: [CommandGroup] {
        Dictionary(grouping: PaneCommand.allCases, by: \.category)
            .map { CommandGroup(category: $0.key, commands: $0.value.sorted { $0.label < $1.label }) }
            .sorted { $0.category < $1.category }
    }

    private func browseForFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Select"
        if panel.runModal() == .OK, let url = panel.url {
            navigatePath = url.path
        }
    }

    private func save() {
        var updated = original
        updated.label           = label.trimmingCharacters(in: .whitespaces)
        updated.kind            = kind
        updated.paneCommandRaw  = kind == .pane  ? selectedPaneCmd.rawValue : ""
        updated.shellTemplate   = kind == .shell ? shellTemplate : ""
        updated.colorHex        = useCustomColor ? slotColor.hexString() : nil
        updated.openInTerminal   = kind == .shell ? openInTerminal : false
        updated.navigatePath     = kind == .navigate ? navigatePath.trimmingCharacters(in: .whitespaces) : ""
        onSave(updated)
    }
}
