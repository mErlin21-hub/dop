import SwiftUI

/// Collapsible single-row interactive shell bar (`⌘⇧L`) mirroring Total Commander's
/// bottom command line. Output routes into `OperationsDrawer` via `CommandEngineActor`.
struct CommandPromptBarView: View {
    let directoryName: String
    let selectedFilename: String?
    let onRunCommand: (String) -> Void
    let onEscape: () -> Void

    @State private var commandText: String = ""
    @State private var history: [String] = []
    @State private var historyIndex: Int = -1
    @FocusState private var inputFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: "terminal")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Text("\(directoryName.isEmpty ? "/" : directoryName) $")
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: 170, alignment: .trailing)

            TextField("Run shell command (supports {f}, {F}, {s}, {d})…", text: $commandText)
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: .monospaced))
                .focused($inputFocused)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color(NSColor.textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(inputFocused ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.12), lineWidth: 1)
                )
                .accessibilityIdentifier("commandBar.field")
                .onSubmit { runCurrent() }
                .onKeyPress(.upArrow) {
                    stepHistory(older: true)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    stepHistory(older: false)
                    return .handled
                }
                .onKeyPress(.escape) {
                    inputFocused = false
                    onEscape()
                    return .handled
                }

            Button("+ File") {
                guard let name = selectedFilename, !name.isEmpty else { return }
                let escaped = name.contains(" ") ? "\"\(name)\"" : name
                if commandText.isEmpty || commandText.hasSuffix(" ") {
                    commandText += escaped
                } else {
                    commandText += " \(escaped)"
                }
                inputFocused = true
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(selectedFilename == nil)
            .help("Append active pane's selected filename")

            Button("Run") {
                runCurrent()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(commandText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color(NSColor.windowBackgroundColor))
    }

    private func runCurrent() {
        let cmd = commandText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        history.removeAll { $0 == cmd }
        history.insert(cmd, at: 0)
        if history.count > 50 {
            history = Array(history.prefix(50))
        }
        historyIndex = -1
        commandText = ""
        onRunCommand(cmd)
    }

    private func stepHistory(older: Bool) {
        guard !history.isEmpty else { return }
        if older {
            let next = min(historyIndex + 1, history.count - 1)
            historyIndex = next
            commandText = history[next]
        } else {
            if historyIndex <= 0 {
                historyIndex = -1
                commandText = ""
            } else {
                historyIndex -= 1
                commandText = history[historyIndex]
            }
        }
    }
}
