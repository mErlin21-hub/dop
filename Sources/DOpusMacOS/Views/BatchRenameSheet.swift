import DOpusCore
import SwiftUI

/// Live preview multi-rename sheet (`⇧F2` / Context Menu) with pattern tokens,
/// find & replace (plain/regex), case transforms, counter controls, conflict checks, and Undo.
struct BatchRenameSheet: View {
    let urls: [URL]
    let lastRecord: BatchRenameRecord?
    let onApply: ([BatchRenamePreviewItem]) -> Void
    let onUndoLast: () -> Void
    let onCancel: () -> Void

    @State private var rule = BatchRenameRule()
    @State private var previewItems: [BatchRenamePreviewItem] = []

    private var changedCount: Int {
        previewItems.filter(\.changed).count
    }

    private var hasConflicts: Bool {
        previewItems.contains { $0.changed && $0.conflict != nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            controls
                .padding(14)
            Divider()
            previewList
            Divider()
            footer
        }
        .frame(minWidth: 720, minHeight: 520)
        .onAppear { recompute() }
        .onChange(of: rule) { _, _ in recompute() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "pencil.line")
                .foregroundStyle(Color.accentColor)
            Text("Batch Rename")
                .font(.headline)
            Text("(\(urls.count) items)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("Pattern:")
                    .frame(width: 68, alignment: .trailing)
                    .foregroundStyle(.secondary)
                TextField("[N]", text: $rule.pattern)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                HStack(spacing: 4) {
                    ForEach(["[N]", "[E]", "[C]", "[P]"], id: \.self) { token in
                        Button(token) {
                            rule.pattern += token
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .accessibilityLabel("Insert token \(token)")
                    }
                }
            }

            HStack(spacing: 10) {
                Text("Find:")
                    .frame(width: 68, alignment: .trailing)
                    .foregroundStyle(.secondary)
                TextField("Find text or regex", text: $rule.findText)
                    .textFieldStyle(.roundedBorder)
                Text("Replace:")
                    .foregroundStyle(.secondary)
                TextField("Replacement", text: $rule.replaceText)
                    .textFieldStyle(.roundedBorder)
                Toggle("Regex", isOn: $rule.useRegex)
                Toggle("Match case", isOn: $rule.caseSensitive)
            }

            HStack(spacing: 10) {
                Text("Prefix:")
                    .frame(width: 68, alignment: .trailing)
                    .foregroundStyle(.secondary)
                TextField("", text: $rule.prefix)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 130)
                Text("Suffix:")
                    .foregroundStyle(.secondary)
                TextField("", text: $rule.suffix)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 130)
                Text("Ext:")
                    .foregroundStyle(.secondary)
                TextField("keep", text: $rule.extensionOverride)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 80)
                Spacer()
                Picker("Case", selection: $rule.caseTransform) {
                    ForEach(RenameCaseTransform.allCases) { t in
                        Text(t.rawValue).tag(t)
                    }
                }
                .frame(width: 170)
            }

            HStack(spacing: 16) {
                Text("Counter:")
                    .frame(width: 68, alignment: .trailing)
                    .foregroundStyle(.secondary)
                Stepper("Start: \(rule.counterStart)", value: $rule.counterStart, in: 0...99999)
                Stepper("Step: \(rule.counterStep)", value: $rule.counterStep, in: 1...100)
                Stepper("Digits: \(rule.counterPadding)", value: $rule.counterPadding, in: 1...8)
                Spacer()
            }
        }
    }

    private var previewList: some View {
        List(previewItems) { item in
            HStack(spacing: 10) {
                Text(item.originalName)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "arrow.right")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)

                Text(item.proposedName)
                    .font(.system(size: 12, weight: item.changed ? .medium : .regular, design: .monospaced))
                    .foregroundStyle(item.conflict != nil ? .red : (item.changed ? .primary : .secondary))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let conflict = item.conflict {
                    Text(conflict)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.red)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.red.opacity(0.1))
                        .clipShape(Capsule())
                } else if item.changed {
                    Text("Renamed")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.12))
                        .clipShape(Capsule())
                } else {
                    Text("Unchanged")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(item.originalName) to \(item.proposedName)\(item.conflict.map { ", conflict: \($0)" } ?? "")")
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text("\(changedCount) of \(previewItems.count) items will be renamed")
                .font(.caption)
                .foregroundStyle(hasConflicts ? .red : .secondary)

            Spacer()

            if lastRecord != nil {
                Button("Undo Last") {
                    onUndoLast()
                }
            }

            Button("Cancel", action: onCancel)
                .keyboardShortcut(.cancelAction)

            Button("Rename \(changedCount) Items") {
                onApply(previewItems)
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .disabled(changedCount == 0 || hasConflicts)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func recompute() {
        previewItems = BatchRenameEngine.preview(urls: urls, rule: rule)
    }
}
