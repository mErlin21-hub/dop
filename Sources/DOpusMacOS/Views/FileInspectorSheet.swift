import AppKit
import DOpusCore
import SwiftUI

/// Native Get Info / Inspector sheet (`⌘I`) with recursive folder sizes,
/// live POSIX `chmod` editor, Finder tags, extended attributes, and CryptoKit SHA-256 / MD5 checksums.
struct FileInspectorSheet: View {
    let url: URL
    let onMetadataChanged: () -> Void
    let onClose: () -> Void

    @State private var inspection: FileInspection?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var statusMessage: String?

    @State private var permBits: Int = 0
    @State private var octalText: String = "0644"
    @State private var tags: [String] = []

    @State private var isHashing = false
    @State private var sha256: String?
    @State private var md5: String?
    @State private var verifyInput: String = ""
    @State private var hashTask: Task<Void, Never>?

    private var parsedOctal: Int? {
        let trimmed = octalText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty,
              let parsed = Int(trimmed, radix: 8),
              (0...0o777).contains(parsed) else {
            return nil
        }
        return parsed
    }

    private var isOctalValid: Bool {
        parsedOctal != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            if isLoading {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("Inspecting…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let info = inspection {
                header(info)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        generalSection(info)
                        permissionsSection(info)
                        tagsSection
                        xattrSection(info)
                        if !info.isDirectory {
                            checksumSection(info)
                        }
                    }
                    .padding(16)
                }
                Divider()
                footer(info)
            } else {
                Text(errorMessage ?? "Unable to inspect item.")
                    .foregroundStyle(.red)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                HStack {
                    Spacer()
                    Button("Close", action: onClose)
                        .keyboardShortcut(.cancelAction)
                }
                .padding(12)
            }
        }
        .frame(minWidth: 520, minHeight: 540)
        .accessibilityIdentifier("sheet.inspector")
        .task(id: url) { await load() }
        .onDisappear {
            hashTask?.cancel()
            hashTask = nil
        }
    }

    private func header(_ info: FileInspection) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: info.url.path))
                .resizable()
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(info.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(info.kindDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(info.url.path, forType: .string)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func generalSection(_ info: FileInspection) -> some View {
        GroupBox("General") {
            VStack(alignment: .leading, spacing: 6) {
                infoRow("Path", info.url.path, monospaced: true)
                infoRow("Size", formattedSize(info))
                if let count = info.itemCount {
                    infoRow("Items", "\(count) files")
                }
                if let created = info.creationDate {
                    infoRow("Created", created.formatted(date: .abbreviated, time: .standard))
                }
                if let modified = info.modificationDate {
                    infoRow("Modified", modified.formatted(date: .abbreviated, time: .standard))
                }
                infoRow("UTI", info.contentTypeIdentifier, monospaced: true)
                if let owner = info.ownerName, let group = info.groupName {
                    infoRow("Owner", "\(owner):\(group)")
                }
                if let target = info.symlinkTarget {
                    infoRow("Target", target, monospaced: true)
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func permissionsSection(_ info: FileInspection) -> some View {
        GroupBox("Permissions (chmod)") {
            VStack(alignment: .leading, spacing: 10) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow {
                        Text("").frame(width: 60)
                        Text("Read").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text("Write").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text("Execute").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    permRow("Owner", readBit: 0o400, writeBit: 0o200, execBit: 0o100)
                    permRow("Group", readBit: 0o040, writeBit: 0o020, execBit: 0o010)
                    permRow("Others", readBit: 0o004, writeBit: 0o002, execBit: 0o001)
                }

                HStack(spacing: 10) {
                    Text("Octal:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("0644", text: $octalText)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .frame(width: 80)
                        .onChange(of: octalText) { _, _ in
                            if let parsed = parsedOctal {
                                permBits = parsed
                            }
                        }
                    Button("Apply Permissions") {
                        applyPermissions(info.url)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(!isOctalValid)
                    if !isOctalValid {
                        Text("Enter 0000–0777 (octal)")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    Spacer()
                }
            }
            .padding(6)
        }
    }

    private func permRow(_ label: String, readBit: Int, writeBit: Int, execBit: Int) -> some View {
        GridRow {
            Text(label).font(.caption).foregroundStyle(.secondary).frame(width: 60, alignment: .leading)
            permToggle(readBit)
            permToggle(writeBit)
            permToggle(execBit)
        }
    }

    private func permToggle(_ bit: Int) -> some View {
        Toggle("", isOn: Binding(
            get: { (permBits & bit) != 0 },
            set: { enabled in
                if enabled { permBits |= bit } else { permBits &= ~bit }
                octalText = String(format: "%04o", permBits & 0o777)
            }
        ))
        .labelsHidden()
    }

    private var tagsSection: some View {
        GroupBox("Tags") {
            HStack(spacing: 6) {
                ForEach(FinderTagColor.allCases, id: \.rawValue) { tag in
                    let active = tags.contains(tag.rawValue)
                    Button {
                        toggleTag(tag.rawValue)
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(tag.color)
                                .frame(width: 8, height: 8)
                            Text(tag.rawValue)
                                .font(.caption)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(active ? tag.color.opacity(0.18) : Color.primary.opacity(0.05))
                        .overlay(
                            Capsule().stroke(active ? tag.color : Color.clear, lineWidth: 1)
                        )
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .padding(6)
        }
    }

    private func xattrSection(_ info: FileInspection) -> some View {
        GroupBox("Extended Attributes (xattr)") {
            VStack(alignment: .leading, spacing: 4) {
                if info.extendedAttributes.isEmpty {
                    Text("None")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(info.extendedAttributes, id: \.self) { attr in
                        Text(attr)
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func checksumSection(_ info: FileInspection) -> some View {
        GroupBox("Checksums") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button {
                        startHashCalculation(info.url)
                    } label: {
                        if isHashing {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("Calculate SHA-256 & MD5")
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isHashing)
                    Spacer()
                }

                if let sha256 {
                    hashRow("SHA-256", sha256)
                }
                if let md5 {
                    hashRow("MD5", md5)
                }

                if sha256 != nil || md5 != nil {
                    HStack(spacing: 8) {
                        TextField("Verify hash…", text: $verifyInput)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11, design: .monospaced))
                        let cleaned = verifyInput.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        if !cleaned.isEmpty {
                            let matches = cleaned == sha256?.lowercased() || cleaned == md5?.lowercased()
                            Text(matches ? "Match" : "Mismatch")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(matches ? .green : .red)
                        }
                    }
                }
            }
            .padding(6)
        }
    }

    private func hashRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 58, alignment: .leading)
            Text(value)
                .font(.system(size: 10.5, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(value, forType: .string)
            }
            .buttonStyle(.borderless)
            .font(.caption)
        }
    }

    private func infoRow(_ label: String, _ value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 68, alignment: .leading)
            Text(value)
                .font(monospaced ? .system(size: 11, design: .monospaced) : .caption)
                .textSelection(.enabled)
                .lineLimit(2)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
    }

    private func footer(_ info: FileInspection) -> some View {
        HStack {
            if let statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Close", action: onClose)
                .keyboardShortcut(.cancelAction)
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func formattedSize(_ info: FileInspection) -> String {
        let formatted = ByteCountFormatter.string(fromByteCount: info.size, countStyle: .file)
        return "\(formatted) (\(info.size) bytes)"
    }

    private func load() async {
        hashTask?.cancel()
        hashTask = nil
        isHashing = false
        sha256 = nil
        md5 = nil
        verifyInput = ""
        statusMessage = nil
        isLoading = true
        errorMessage = nil
        do {
            let info = try await FileInspectorService.inspect(url, calculateFolderSize: true)
            guard !Task.isCancelled else { return }
            inspection = info
            permBits = info.posixPermissions
            octalText = info.octalPermissions
            tags = info.tags
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func applyPermissions(_ targetURL: URL) {
        guard let bits = parsedOctal else {
            statusMessage = "Invalid octal permissions (expected 0000–0777)."
            return
        }
        permBits = bits
        do {
            try FileInspectorService.setPermissions(bits, on: targetURL)
            statusMessage = "Permissions updated to \(String(format: "%04o", bits & 0o777))."
            onMetadataChanged()
        } catch {
            statusMessage = "Failed: \(error.localizedDescription)"
        }
    }

    private func toggleTag(_ tag: String) {
        var updated = tags
        if updated.contains(tag) {
            updated.removeAll { $0 == tag }
        } else {
            updated.append(tag)
        }
        do {
            try (url as NSURL).setResourceValue(updated, forKey: .tagNamesKey)
            tags = updated
            statusMessage = "Tags updated."
            onMetadataChanged()
        } catch {
            statusMessage = "Tag update failed: \(error.localizedDescription)"
        }
    }

    private func startHashCalculation(_ targetURL: URL) {
        hashTask?.cancel()
        isHashing = true
        statusMessage = nil
        hashTask = Task {
            do {
                let hashes = try await FileInspectorService.computeHashes(for: targetURL)
                guard !Task.isCancelled else { return }
                sha256 = hashes.sha256
                md5 = hashes.md5
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                statusMessage = "Checksum failed: \(error.localizedDescription)"
            }
            if !Task.isCancelled {
                isHashing = false
            }
        }
    }
}
