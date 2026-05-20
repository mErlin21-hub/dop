import SwiftUI

private enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case appearance
    case transfers
    case advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general:
            return "General"
        case .appearance:
            return "Appearance"
        case .transfers:
            return "Transfers"
        case .advanced:
            return "Advanced"
        }
    }

    var icon: String {
        switch self {
        case .general:
            return "gear"
        case .appearance:
            return "paintbrush"
        case .transfers:
            return "arrow.left.arrow.right"
        case .advanced:
            return "wrench.and.screwdriver"
        }
    }
}

struct SettingsView: View {
    @State private var selection: SettingsSection? = .general

    @AppStorage("settings.showOperationLog") private var showOperationLog = true
    @AppStorage("settings.showSystemStatusFooter") private var showSystemStatusFooter = true
    @AppStorage("settings.showSelectedSummary") private var showSelectedSummary = true
    @AppStorage("settings.defaultConflictPolicy") private var defaultConflictPolicy = ConflictPolicy.ask.rawValue
    @AppStorage("settings.confirmMoveToTrash") private var confirmMoveToTrash = true
    @AppStorage("settings.enableDebugOnLaunch") private var enableDebugOnLaunch = false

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
                case .general:
                    generalView
                case .appearance:
                    appearanceView
                case .transfers:
                    transfersView
                case .advanced:
                    advancedView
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
            }
            .formStyle(.grouped)
        }
    }

    private var appearanceView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Appearance")
                .font(.title2.weight(.semibold))

            Text("Appearance options will be added here (themes, density, typography scale).")
                .foregroundStyle(.secondary)
                .font(.body)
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
}
