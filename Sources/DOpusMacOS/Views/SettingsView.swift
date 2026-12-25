import DOpusCore
import SwiftUI
import AppKit
import UniformTypeIdentifiers

private enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case appearance
    case transfers
    case shortcuts
    case fileTypes
    case scripting
#if DEBUG
    case advanced
#endif

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general:   return "General"
        case .appearance: return "Appearance"
        case .transfers: return "Transfers"
        case .shortcuts: return "Shortcuts"
        case .fileTypes: return "File Types"
        case .scripting: return "Scripting"
    #if DEBUG
        case .advanced:  return "Advanced"
    #endif
        }
    }

    var icon: String {
        switch self {
        case .general:   return "gear"
        case .appearance: return "paintbrush"
        case .transfers: return "arrow.left.arrow.right"
        case .shortcuts: return "keyboard"
        case .fileTypes: return "doc.richtext"
        case .scripting: return "scroll"
    #if DEBUG
        case .advanced:  return "wrench.and.screwdriver"
    #endif
        }
    }
}

struct SettingsView: View {
    @State private var selection: SettingsSection? = .general
    @ObservedObject private var fileTypeRules = CoreFileTypeRulesStore.shared
    @ObservedObject private var shellVars = CoreShellVariablesStore.shared
    @ObservedObject private var columnsStore = TableColumnsStore.shared

    @State private var newRuleName = ""
    @State private var newRuleMatchType: RuleMatchType = .ext
    @State private var newRulePattern = ""
    @State private var newRuleActionType: RuleActionType = .openWith
    @State private var newRuleBundleID = ""
    @State private var newRuleCommand = ""

    @State private var newVarName = ""
    @State private var newVarValue = ""

    private enum RuleMatchType: String, CaseIterable, Identifiable {
        case ext = "Extension"
        case glob = "Filename Glob"
        var id: String { rawValue }
    }

    private enum RuleActionType: String, CaseIterable, Identifiable {
        case openWith = "Open With App"
        case runCommand = "Run Shell Command"
        case quickLook = "Quick Look"
        case archive = "Treat as Archive"
        var id: String { rawValue }
    }

    @AppStorage("settings.showOperationLog") private var showOperationLog = true
    @AppStorage("settings.showSystemStatusFooter") private var showSystemStatusFooter = true
    @AppStorage("settings.showSelectedSummary") private var showSelectedSummary = true
    @AppStorage("settings.foldersFirst") private var foldersFirst = true
    @AppStorage("settings.showHiddenFiles") private var showHiddenFiles = false
    @AppStorage("settings.showGitStatus") private var showGitStatus = true
    @AppStorage("settings.showCommandBar") private var showCommandBar = false
    @AppStorage("settings.showMenuBarExtra") private var showMenuBarExtra = false
    @AppStorage("settings.fileIconStyle") private var fileIconStyle = FileIconStyle.sfSymbols.rawValue
    @AppStorage("settings.defaultConflictPolicy") private var defaultConflictPolicy = ConflictPolicy.ask.rawValue
    @AppStorage("settings.confirmMoveToTrash") private var confirmMoveToTrash = true
    @AppStorage("settings.verifyCopyChecksum") private var verifyCopyChecksum = false
    @AppStorage("settings.sequentialTransfers") private var sequentialTransfers = false
    @AppStorage("settings.transferSpeedLimitMBps") private var transferSpeedLimitMBps = 0
#if DEBUG
    @AppStorage("settings.enableDebugOnLaunch") private var enableDebugOnLaunch = false
#endif
    @AppStorage("settings.buttonBarRows") private var buttonBarRows: Int = 4
    @State private var recordingCommand: PaneCommand?
    @State private var shortcutWarning: String?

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
                .accessibilityIdentifier("settings.sidebar")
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
                case .fileTypes:  fileTypesView
                case .scripting:  scriptingView
#if DEBUG
                case .advanced:   advancedView
#endif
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
                Toggle("Show hidden files (⌘⇧.)", isOn: $showHiddenFiles)
                Toggle("Show Git status badges", isOn: $showGitStatus)
                Toggle("Show interactive command bar (⌘⇧L)", isOn: $showCommandBar)
                Toggle("Show DOpus in menu bar", isOn: $showMenuBarExtra)
            }
            .formStyle(.grouped)
        }
    }

    private var appearanceView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Appearance")
                .font(.title2.weight(.semibold))

            Form {
                Section(header: Text("File List")) {
                    Picker("File list icons", selection: $fileIconStyle) {
                        ForEach(FileIconStyle.allCases) { style in
                            Text(style.title).tag(style.rawValue)
                        }
                    }
                }

                Section(header: Text("Button Bar")) {
                    Stepper(
                        "Button bar rows: \(buttonBarRows)",
                        value: $buttonBarRows,
                        in: 1...4
                    )
                }

                Section(header: Text("File List Columns")) {
                    ForEach(TableColumnsStore.ColumnID.toggleable) { column in
                        Toggle(
                            column.title,
                            isOn: Binding(
                                get: { columnsStore.isVisible(column) },
                                set: { columnsStore.setVisible($0, for: column) }
                            )
                        )
                    }

                    HStack {
                        Text("Tip: Right-click any column header to show/hide columns, or drag headers to reorder them.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Reset Columns to Default") {
                            columnsStore.resetToDefaults()
                        }
                    }
                }
            }
            .formStyle(.grouped)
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
                Toggle("Verify SHA-256 checksum after copy", isOn: $verifyCopyChecksum)
                Toggle("Queue transfers sequentially", isOn: $sequentialTransfers)
                Stepper(
                    transferSpeedLimitMBps == 0
                        ? "Speed limit: Unlimited"
                        : "Speed limit: \(transferSpeedLimitMBps) MB/s",
                    value: $transferSpeedLimitMBps,
                    in: 0...500,
                    step: 5
                )
            }
            .formStyle(.grouped)
        }
    }

#if DEBUG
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
#endif

    // MARK: - File Types

    private var canAddRule: Bool {
        let pattern = newRulePattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !pattern.isEmpty else { return false }
        switch newRuleActionType {
        case .openWith:
            return !newRuleBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .runCommand:
            return !newRuleCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .quickLook, .archive:
            return true
        }
    }

    private var fileTypesView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("File Types")
                .font(.title2.weight(.semibold))

            Text("Define custom rules for file type detection and actions. Rules are evaluated top-to-bottom by priority when opening files.")
                .foregroundStyle(.secondary)
                .font(.caption)

            Form {
                Section(header: Text("Archive Formats")) {
                    Text("Built-in browsing & extraction: .zip, .tar, .tar.gz, .tar.bz2, .tar.xz, .7z")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section(header: Text("Add Rule")) {
                    TextField("Rule name (optional)", text: $newRuleName)

                    Picker("Match", selection: $newRuleMatchType) {
                        ForEach(RuleMatchType.allCases) { matchType in
                            Text(matchType.rawValue).tag(matchType)
                        }
                    }

                    TextField(
                        newRuleMatchType == .ext ? "Extension (e.g. pdf, md)" : "Glob pattern (e.g. *.log, README*)",
                        text: $newRulePattern
                    )

                    Picker("Action", selection: $newRuleActionType) {
                        ForEach(RuleActionType.allCases) { actionType in
                            Text(actionType.rawValue).tag(actionType)
                        }
                    }

                    switch newRuleActionType {
                    case .openWith:
                        HStack {
                            TextField("Bundle ID (e.g. com.apple.TextEdit)", text: $newRuleBundleID)
                            Button("Choose App…") {
                                chooseApplicationForRule()
                            }
                        }
                    case .runCommand:
                        TextField("Command template (e.g. open -a Preview {p})", text: $newRuleCommand)
                        Text("Supports tokens: {f} filename, {p} path, {s} source dir, {d} dest dir, {v:name} variable.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    case .quickLook, .archive:
                        EmptyView()
                    }

                    HStack {
                        Spacer()
                        Button("Add Rule") {
                            addCustomRule()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!canAddRule)
                    }
                }

                Section(header: Text("Custom Rules")) {
                    if fileTypeRules.rules.isEmpty {
                        Text("No custom rules defined yet. Matching falls back to built-in archive detection and the default macOS app.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(fileTypeRules.rules.enumerated()), id: \.element.id) { index, rule in
                            HStack(spacing: 10) {
                                Toggle("", isOn: Binding(
                                    get: { rule.isEnabled },
                                    set: { fileTypeRules.setEnabled(id: rule.id, enabled: $0) }
                                ))
                                .labelsHidden()

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(rule.name)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(rule.isEnabled ? .primary : .secondary)
                                    Text("\(conditionSummary(for: rule.conditions)) → \(actionSummary(for: rule.action))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                Button {
                                    fileTypeRules.move(fromOffsets: IndexSet(integer: index), toOffset: index - 1)
                                } label: {
                                    Image(systemName: "chevron.up")
                                }
                                .buttonStyle(.borderless)
                                .disabled(index == 0)
                                .help("Move rule higher priority")

                                Button {
                                    fileTypeRules.move(fromOffsets: IndexSet(integer: index), toOffset: index + 2)
                                } label: {
                                    Image(systemName: "chevron.down")
                                }
                                .buttonStyle(.borderless)
                                .disabled(index == fileTypeRules.rules.count - 1)
                                .help("Move rule lower priority")

                                Button(role: .destructive) {
                                    fileTypeRules.remove(id: rule.id)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .help("Remove rule")
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    private func chooseApplicationForRule() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Choose"
        if panel.runModal() == .OK,
           let url = panel.url,
           let bundleID = Bundle(url: url)?.bundleIdentifier {
            newRuleBundleID = bundleID
        }
    }

    private func addCustomRule() {
        let rawPattern = newRulePattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawPattern.isEmpty else { return }

        let condition: MatchCondition
        switch newRuleMatchType {
        case .ext:
            let cleaned = rawPattern
                .lowercased()
                .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            guard !cleaned.isEmpty else { return }
            condition = .hasExtension(cleaned)
        case .glob:
            condition = .filenameGlob(rawPattern)
        }

        let action: FileTypeAction
        switch newRuleActionType {
        case .openWith:
            let bundleID = newRuleBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !bundleID.isEmpty else { return }
            action = .openWith(bundleID: bundleID)
        case .runCommand:
            let template = newRuleCommand.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !template.isEmpty else { return }
            action = .runCommand(template: template)
        case .quickLook:
            action = .quickLook
        case .archive:
            action = .archive
        }

        fileTypeRules.addRule(name: newRuleName, condition: condition, action: action)
        newRuleName = ""
        newRulePattern = ""
        newRuleBundleID = ""
        newRuleCommand = ""
    }

    private func conditionSummary(for conditions: [MatchCondition]) -> String {
        conditions.map { condition in
            switch condition {
            case .hasExtension(let ext): return "*.\(ext)"
            case .filenameGlob(let glob): return glob
            case .contentType(let uti): return uti
            case .sizeRange(let range): return "\(range.lowerBound)–\(range.upperBound) B"
            case .dateRange: return "Date range"
            }
        }.joined(separator: " & ")
    }

    private func actionSummary(for action: FileTypeAction) -> String {
        switch action {
        case .openWith(let bundleID): return "Open with \(bundleID)"
        case .runCommand(let template): return "Run: \(template)"
        case .quickLook: return "Quick Look"
        case .archive: return "Open as archive"
        }
    }

    // MARK: - Scripting

    private var scriptingView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Scripting & Automation")
                .font(.title2.weight(.semibold))

            Form {
                Section(header: Text("Environment Variables")) {
                    Text("Define variables expanded as {v:name} in button bar shell commands and file type command rules.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        TextField("Variable name", text: $newVarName)
                        TextField("Value", text: $newVarValue)
                        Button {
                            shellVars.set(newVarName, to: newVarValue)
                            newVarName = ""
                            newVarValue = ""
                        } label: {
                            Image(systemName: "plus")
                        }
                        .disabled(newVarName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .help("Add or update variable")
                    }

                    if shellVars.variables.isEmpty {
                        Text("No custom variables defined yet.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(shellVars.variables.keys.sorted(), id: \.self) { key in
                            HStack(spacing: 8) {
                                Text("{v:\(key)}")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Text(shellVars.variables[key] ?? "")
                                    .font(.system(.body, design: .monospaced))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Button(role: .destructive) {
                                    shellVars.remove(key)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .help("Remove \(key)")
                            }
                        }
                    }
                }

                Section(header: Text("Shortcuts Integration")) {
                    Text("Available App Intents: Copy Files, Move Files, Delete Files, Navigate, Search Files (Spotlight), and Create Archive (.zip).")
                        .font(.caption)
                    Text("Compose them in the Shortcuts app, Siri, or Focus automations.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section(header: Text("Scripting & Shell Automation")) {
                    Text("Button bar slots and file type rules run shell templates via CommandEngineActor with token expansion ({f}, {F}, {p}, {P}, {s}, {d}, {v:name}).")
                        .font(.caption)
                    Text("DOpus exposes AppleScript commands via DOpus.sdef (copy files, move files, delete files, make directory, navigate, search files) handled natively by DOpus.app.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
    }

    // MARK: - Shortcuts

    private var shortcutsView: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Keyboard Shortcuts")
                    .font(.title2.weight(.semibold))
                Spacer()
                Button("Reset All") {
                    recordingCommand = nil
                    shortcutWarning = nil
                    KeyBindingsStore.shared.resetToDefaults()
                }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.red)
            }

            Text("Click \"Record\" then press the key combination you want. Esc cancels recording. Tab, ⌘T, ⌘W, ⌘B, ⌘J, ⌘K, ⌘D, ⌘I, ⌘⇧B, ⌘⇧L, ⌘⇧R, ⌘⇧., ⌘,, ⌘⇧/, ⇧Space, Esc, and ⌘1–9 are reserved.")
                .foregroundStyle(.secondary)
                .font(.caption)

            if let shortcutWarning {
                Text(shortcutWarning)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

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
                                        KeyRecorderView(
                                            command: command,
                                            store: KeyBindingsStore.shared,
                                            recordingCommand: $recordingCommand,
                                            warningMessage: $shortcutWarning
                                        )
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
        .onDisappear {
            recordingCommand = nil
            shortcutWarning = nil
        }
    }
}

// MARK: - Key recorder control

private struct KeyRecorderView: View {
    let command: PaneCommand
    @ObservedObject var store: KeyBindingsStore
    @Binding var recordingCommand: PaneCommand?
    @Binding var warningMessage: String?

    @State private var monitor: Any?

    private var isRecording: Bool { recordingCommand == command }
    private var currentBinding: KeyBinding? { store.bindings[command] }

    var body: some View {
        HStack(spacing: 6) {
            if isRecording {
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
                Button("Clear") {
                    warningMessage = nil
                    store.setBinding(nil, for: command)
                }
                .buttonStyle(.borderless)
                .disabled(currentBinding == nil)
                .foregroundStyle(.secondary)
                Button("Reset") {
                    warningMessage = nil
                    store.setBinding(command.defaultBinding, for: command)
                }
                .buttonStyle(.borderless)
                .disabled(currentBinding == command.defaultBinding)
                .foregroundStyle(.secondary)
            }
        }
        .onChange(of: recordingCommand) { _, newValue in
            if newValue != command {
                removeMonitor()
            }
        }
        .onDisappear {
            if isRecording {
                stopRecording()
            } else {
                removeMonitor()
            }
        }
    }

    private func startRecording() {
        warningMessage = nil
        recordingCommand = command
        removeMonitor()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard recordingCommand == command,
                  event.window === NSApp.keyWindow else { return event }
            if event.keyCode == 53 {   // Esc = cancel
                stopRecording()
                return nil
            }
            let candidate = KeyBinding(event: event)
            if KeyBindingsStore.isReserved(candidate) {
                warningMessage = "\(candidate.displayString) is reserved by DOpus and cannot be reassigned."
            } else {
                warningMessage = nil
                store.setBinding(candidate, for: command)
            }
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if recordingCommand == command {
            recordingCommand = nil
        }
        removeMonitor()
    }

    private func removeMonitor() {
        if let m = monitor {
            NSEvent.removeMonitor(m)
            monitor = nil
        }
    }
}
