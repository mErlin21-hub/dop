import DOpusCore
import SwiftUI

private enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case appearance
    case transfers
    case shortcuts
    case advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general:   return "General"
        case .appearance: return "Appearance"
        case .transfers: return "Transfers"
        case .shortcuts: return "Shortcuts"
        case .advanced:  return "Advanced"
        }
    }

    var icon: String {
        switch self {
        case .general:   return "gear"
        case .appearance: return "paintbrush"
        case .transfers: return "arrow.left.arrow.right"
        case .shortcuts: return "keyboard"
        case .advanced:  return "wrench.and.screwdriver"
        }
    }
}

struct SettingsView: View {
    @State private var selection: SettingsSection? = .general

    @AppStorage("settings.showOperationLog") private var showOperationLog = true
    @AppStorage("settings.showSystemStatusFooter") private var showSystemStatusFooter = true
    @AppStorage("settings.showSelectedSummary") private var showSelectedSummary = true
    @AppStorage("settings.foldersFirst") private var foldersFirst = true
    @AppStorage("settings.defaultConflictPolicy") private var defaultConflictPolicy = ConflictPolicy.ask.rawValue
    @AppStorage("settings.confirmMoveToTrash") private var confirmMoveToTrash = true
    @AppStorage("settings.enableDebugOnLaunch") private var enableDebugOnLaunch = false
    @AppStorage("settings.buttonBarRows") private var buttonBarRows: Int = 4

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(SettingsSection.allCases) { section in
                        HStack(spacing: 12) {
                            Image(systemName: section.icon)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(selection == section ? Color.accentColor : Color.secondary)
                                .frame(width: 24, height: 24, alignment: .center)
                            Text(section.title)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(selection == section ? Color.accentColor : Color.primary)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                        .tag(section)
                    }
                }
                .listStyle(.sidebar)
                .frame(width: 180)
                .background(Color(NSColor.windowBackgroundColor))
                Spacer()
            }
            .frame(minWidth: 180, maxWidth: 220)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            Group {
                switch selection ?? .general {
                case .general:    generalView
                case .appearance: appearanceView
                case .transfers:  transfersView
                case .shortcuts:  shortcutsView
                case .advanced:   advancedView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(28)
        }
        .frame(minWidth: 720, minHeight: 460)
        .background(Color(NSColor.controlBackgroundColor))
    }

    private var generalView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("General")
                .font(.title2.weight(.semibold))

            Form {
                Toggle("Show operation log", isOn: $showOperationLog)
                Toggle("Show system status footer", isOn: $showSystemStatusFooter)
                Toggle("Show selected item summary", isOn: $showSelectedSummary)
                Toggle("Show folders before files", isOn: $foldersFirst)
            }
            .formStyle(.grouped)
        }
    }

    private var appearanceView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Appearance")
                .font(.title2.weight(.semibold))

            Form {
                Stepper(
                    "Button bar rows: \(buttonBarRows)",
                    value: $buttonBarRows,
                    in: 1...4
                )
            }
            .formStyle(.grouped)

            Text("Appearance options (themes, density, typography scale) will be added here.")
                .foregroundStyle(.secondary)
                .font(.caption)
        }
    }

    private var transfersView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Transfers")
                .font(.title2.weight(.semibold))

            Form {
                Picker("Default conflict policy", selection: $defaultConflictPolicy) {
                    ForEach(ConflictPolicy.allCases, id: \.rawValue) { policy in
                        Text(policy.label).tag(policy.rawValue)
                    }
                }

                Toggle("Confirm before Move to Trash", isOn: $confirmMoveToTrash)
            }
            .formStyle(.grouped)
        }
    }

    private var advancedView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Advanced")
                .font(.title2.weight(.semibold))

            Form {
                Toggle("Enable debug mode on launch (for scripts/CI)", isOn: $enableDebugOnLaunch)
            }
            .formStyle(.grouped)

            Text("Debug mode remains opt-in and is disabled by default for performance.")
                .foregroundStyle(.secondary)
                .font(.caption)
        }
    }

    // MARK: - Shortcuts

    private var shortcutsView: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Keyboard Shortcuts")
                    .font(.title2.weight(.semibold))
                Spacer()
                Button("Reset All") { KeyBindingsStore.shared.resetToDefaults() }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.red)
            }

            Text("Click \"Record\" then press the key combination you want. Esc cancels recording. Tab is reserved for pane switching and cannot be reassigned.")
                .foregroundStyle(.secondary)
                .font(.caption)

            let categories = ["File Operations", "Selection", "Navigation"]
            let grouped = Dictionary(grouping: PaneCommand.allCases, by: \.category)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(categories, id: \.self) { category in
                        if let commands = grouped[category] {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(category)
                                    .font(.headline)
                                    .foregroundStyle(.secondary)
                                    .padding(.bottom, 6)

                                ForEach(commands) { command in
                                    HStack {
                                        Text(command.label)
                                            .frame(minWidth: 200, alignment: .leading)
                                        Spacer()
                                        KeyRecorderView(command: command,
                                                        store: KeyBindingsStore.shared)
                                    }
                                    .padding(.vertical, 5)
                                    Divider()
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 8)
            }
        }
    }
}

// MARK: - Key recorder control

private struct KeyRecorderView: View {
    let command: PaneCommand
    @ObservedObject var store: KeyBindingsStore

    @State private var recording = false
    @State private var monitor: Any?

    private var currentBinding: KeyBinding? { store.bindings[command] }

    var body: some View {
        HStack(spacing: 6) {
            if recording {
                Text("Press any key…")
                    .foregroundStyle(.orange)
                    .frame(minWidth: 110, alignment: .leading)
                    .font(.system(.body, design: .monospaced))
                Button("Cancel") { stopRecording() }
                    .buttonStyle(.borderless)
            } else {
                Text(currentBinding?.displayString ?? "—")
                    .frame(minWidth: 110, alignment: .leading)
                    .foregroundStyle(currentBinding == nil ? .tertiary : .primary)
                    .font(.system(.body, design: .monospaced))
                Button("Record") { startRecording() }
                    .buttonStyle(.borderless)
                Button("Reset") {
                    store.setBinding(command.defaultBinding, for: command)
                }
                .buttonStyle(.borderless)
                .disabled(currentBinding == command.defaultBinding)
                .foregroundStyle(.secondary)
            }
        }
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {   // Esc = cancel
                stopRecording()
                return nil
            }
            store.setBinding(KeyBinding(event: event), for: command)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        recording = false
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
    }
}
