import DOpusCore
import SwiftUI

/// Sheet for splitting a large file into sequential parts with a SHA-256 manifest,
/// or combining `.001`, `.002`, … parts back into the original file.
struct FileSplitCombineSheet: View {
    private enum Mode: String, CaseIterable, Identifiable {
        case split = "Split"
        case combine = "Combine"
        var id: String { rawValue }
    }

    private enum PartSizePreset: String, CaseIterable, Identifiable {
        case mb10 = "10 MB"
        case mb50 = "50 MB"
        case mb100 = "100 MB"
        case mb700 = "700 MB"
        case gb4 = "4 GB"
        case custom = "Custom MB"

        var id: String { rawValue }

        var bytes: Int64? {
            switch self {
            case .mb10:   return 10 * 1024 * 1024
            case .mb50:   return 50 * 1024 * 1024
            case .mb100:  return 100 * 1024 * 1024
            case .mb700:  return 700 * 1024 * 1024
            case .gb4:    return 4 * 1024 * 1024 * 1024
            case .custom: return nil
            }
        }
    }

    let targetURL: URL
    let defaultOutputDirectory: URL
    let onCompleted: () -> Void
    let onClose: () -> Void

    @State private var mode: Mode
    @State private var preset: PartSizePreset = .mb100
    @State private var customMBText: String = "25"
    @State private var verifyManifest: Bool = true
    @State private var isWorking: Bool = false
    @State private var progress: Double = 0
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    @State private var activeTask: Task<Void, Never>?

    private let sourceFileSize: Int64
    private let discoveredParts: SplitPartDiscovery?

    init(
        targetURL: URL,
        defaultOutputDirectory: URL,
        onCompleted: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.targetURL = targetURL
        self.defaultOutputDirectory = defaultOutputDirectory
        self.onCompleted = onCompleted
        self.onClose = onClose

        let isPart = FileSplitService.isSplitPartURL(targetURL)
        self._mode = State(initialValue: isPart ? .combine : .split)
        self.discoveredParts = isPart ? FileSplitService.discoverParts(from: targetURL) : nil
        let size = (try? targetURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        self.sourceFileSize = Int64(size)
    }

    private var resolvedPartSizeBytes: Int64? {
        if let fixed = preset.bytes {
            return fixed
        }
        guard let mb = Double(customMBText.trimmingCharacters(in: .whitespaces)), mb > 0 else {
            return nil
        }
        return Int64(mb * 1024 * 1024)
    }

    private var estimatedPartCount: Int? {
        guard let partBytes = resolvedPartSizeBytes, partBytes > 0 else { return nil }
        guard sourceFileSize > 0 else { return 1 }
        return max(1, Int((sourceFileSize + partBytes - 1) / partBytes))
    }

    private var canStart: Bool {
        guard !isWorking else { return false }
        switch mode {
        case .split:
            return resolvedPartSizeBytes != nil
        case .combine:
            return discoveredParts != nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Mode", selection: $mode) {
                        ForEach(Mode.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .disabled(isWorking)

                    if mode == .split {
                        splitControls
                    } else {
                        combineControls
                    }

                    outputDirectoryRow

                    if isWorking || progress > 0 {
                        progressSection
                    }

                    if let statusMessage {
                        Label(statusMessage, systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                .padding(18)
            }
            Divider()
            footer
        }
        .frame(width: 500, height: 390)
        .accessibilityIdentifier("sheet.splitCombine")
        .onDisappear {
            activeTask?.cancel()
            activeTask = nil
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: mode == .split ? "scissors" : "square.stack.3d.down.right")
                .font(.title3)
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(mode == .split ? "Split File" : "Combine Split Parts")
                    .font(.headline)
                Text(targetURL.lastPathComponent)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var splitControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Part Size")
                .font(.subheadline.weight(.medium))

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 95), spacing: 8)], spacing: 8) {
                ForEach(PartSizePreset.allCases) { option in
                    Button {
                        preset = option
                    } label: {
                        Text(option.rawValue)
                            .font(.caption.weight(preset == option ? .semibold : .regular))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(preset == option ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.1))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(preset == option ? Color.accentColor : Color.clear, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(isWorking)
                }
            }

            if preset == .custom {
                HStack(spacing: 8) {
                    Text("Custom size (MB):")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("e.g. 25", text: $customMBText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 110)
                        .disabled(isWorking)
                }
            }

            HStack {
                Text("Source size:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(formatBytes(sourceFileSize))
                    .font(.caption.monospacedDigit())
                Spacer()
                Text("Estimated parts:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(estimatedPartCount.map(String.init) ?? "—")
                    .font(.caption.monospacedDigit().weight(.semibold))
            }
            .padding(.top, 2)
        }
    }

    private var combineControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let discoveredParts {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                    GridRow {
                        Text("Base filename:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(discoveredParts.baseName)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    GridRow {
                        Text("Detected parts:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("\(discoveredParts.partURLs.count) parts (\(formatBytes(discoveredParts.totalBytes)))")
                            .font(.caption.monospacedDigit())
                    }
                    GridRow {
                        Text("Manifest:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(discoveredParts.manifestExists ? discoveredParts.manifestURL.lastPathComponent : "Not found")
                            .font(.caption)
                            .foregroundStyle(discoveredParts.manifestExists ? .primary : .secondary)
                    }
                }
            } else {
                Label(
                    "Select a `.001` (or numbered) split part file to auto-detect parts.",
                    systemImage: "info.circle"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Toggle("Verify SHA-256 manifest", isOn: $verifyManifest)
                .font(.subheadline)
                .disabled(isWorking || discoveredParts?.manifestExists != true)
        }
    }

    private var outputDirectoryRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Output Directory")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Text(defaultOutputDirectory.path)
                .font(.caption.monospaced())
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.08)))
        }
    }

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            ProgressView(value: progress)
                .progressViewStyle(.linear)
            HStack {
                Text(isWorking ? (mode == .split ? "Splitting…" : "Combining…") : "Finished")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var footer: some View {
        HStack {
            Button(isWorking ? "Cancel" : "Close") {
                if isWorking {
                    activeTask?.cancel()
                } else {
                    onClose()
                }
            }
            .keyboardShortcut(.cancelAction)

            Spacer()

            Button(mode == .split ? "Split File" : "Combine Parts") {
                startOperation()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .disabled(!canStart)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    private func startOperation() {
        errorMessage = nil
        statusMessage = nil
        progress = 0
        isWorking = true

        let target = targetURL
        let outputDir = defaultOutputDirectory
        let currentMode = mode
        let partBytes = resolvedPartSizeBytes ?? 0
        let shouldVerify = verifyManifest

        activeTask = Task {
            do {
                switch currentMode {
                case .split:
                    let result = try await FileSplitService.split(
                        fileURL: target,
                        into: outputDir,
                        partSizeBytes: partBytes
                    ) { value in
                        Task { @MainActor in
                            progress = value
                        }
                    }
                    guard !Task.isCancelled else { return }
                    statusMessage = "Created \(result.partURLs.count) parts and \(result.manifestURL.lastPathComponent)."
                    onCompleted()

                case .combine:
                    let combinedURL = try await FileSplitService.combine(
                        firstPartURL: target,
                        to: outputDir,
                        verifyManifest: shouldVerify
                    ) { value in
                        Task { @MainActor in
                            progress = value
                        }
                    }
                    guard !Task.isCancelled else { return }
                    statusMessage = "Combined into \(combinedURL.lastPathComponent)."
                    onCompleted()
                }
            } catch is CancellationError {
                progress = 0
                errorMessage = "Operation cancelled."
            } catch {
                errorMessage = error.localizedDescription
            }
            isWorking = false
            activeTask = nil
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
