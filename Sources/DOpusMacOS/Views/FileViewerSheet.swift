import AppKit
import DOpusCore
import SwiftUI
import UniformTypeIdentifiers

/// Built-in modal file inspector supporting Text, Hex, and Image previews (`F4`).
struct FileViewerSheet: View {
    private enum ViewMode: String, CaseIterable, Identifiable {
        case text = "Text"
        case hex = "Hex"
        case image = "Image"
        var id: String { rawValue }
    }

    let entry: FileEntry
    let onClose: () -> Void
    let onQuickLook: () -> Void

    @State private var mode: ViewMode = .text
    @State private var isLoading = true
    @State private var textContent: String = ""
    @State private var textTruncated = false
    @State private var hexLines: [String] = []
    @State private var hexTruncated = false
    @State private var previewImage: NSImage?
    @State private var errorMessage: String?

    nonisolated private static let maxTextBytes = 2 * 1024 * 1024
    nonisolated private static let maxHexBytes = 256 * 1024

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(NSColor.textBackgroundColor))
            Divider()
            footer
        }
        .frame(minWidth: 720, minHeight: 520)
        .task(id: entry.url) {
            await loadPreview()
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "doc.text.magnifyingglass")
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(subtitleText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Picker("", selection: $mode) {
                ForEach(ViewMode.allCases) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 210)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            ProgressView("Loading…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            switch mode {
            case .text:
                textView
            case .hex:
                hexView
            case .image:
                imageView
            }
        }
    }

    private var textView: some View {
        VStack(spacing: 0) {
            if textTruncated {
                HStack {
                    Text("Showing first 2 MB of file.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Color.orange.opacity(0.08))
            }
            ScrollView([.vertical, .horizontal]) {
                Text(textContent)
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(12)
            }
        }
    }

    private var hexView: some View {
        VStack(spacing: 0) {
            if hexTruncated {
                HStack {
                    Text("Showing first 256 KB of file.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Color.orange.opacity(0.08))
            }
            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(hexLines.indices, id: \.self) { idx in
                        Text(hexLines[idx])
                            .font(.system(size: 11.5, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(12)
            }
        }
    }

    @ViewBuilder
    private var imageView: some View {
        if let previewImage {
            ScrollView([.horizontal, .vertical]) {
                Image(nsImage: previewImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 1600, maxHeight: 1200)
                    .padding(16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Text("Not a previewable image.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text(entry.url.path)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.head)
            Spacer()
            if mode == .text && !textContent.isEmpty {
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(textContent, forType: .string)
                }
            }
            Button("Quick Look") {
                onQuickLook()
            }
            Button("Open in Default App") {
                NSWorkspace.shared.open(entry.url)
            }
            Button("Close") {
                onClose()
            }
            .keyboardShortcut(.cancelAction)
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var subtitleText: String {
        var parts: [String] = [entry.kindText, entry.sizeText]
        if mode == .image, let img = previewImage {
            parts.append("\(Int(img.size.width))×\(Int(img.size.height)) px")
        }
        return parts.joined(separator: " · ")
    }

    private func loadPreview() async {
        isLoading = true
        errorMessage = nil
        let targetURL = entry.url
        let isImageUTI = entry.contentType.conforms(to: .image)

        let result = await Task.detached(priority: .userInitiated) { () -> LoadedPreview in
            do {
                let handle = try FileHandle(forReadingFrom: targetURL)
                defer { try? handle.close() }
                let textData = try handle.read(upToCount: Self.maxTextBytes + 1) ?? Data()
                let isTextTruncated = textData.count > Self.maxTextBytes
                let clippedTextData = isTextTruncated ? textData.prefix(Self.maxTextBytes) : textData[...]
                let utf8Text = String(data: Data(clippedTextData), encoding: .utf8)

                let hexData = textData.prefix(Self.maxHexBytes)
                let isHexTruncated = textData.count > Self.maxHexBytes
                let formattedHex = Self.formatHexDump(Data(hexData))

                return LoadedPreview(
                    text: utf8Text,
                    textTruncated: isTextTruncated,
                    hexLines: formattedHex,
                    hexTruncated: isHexTruncated,
                    error: nil
                )
            } catch {
                return LoadedPreview(
                    text: nil,
                    textTruncated: false,
                    hexLines: [],
                    hexTruncated: false,
                    error: error.localizedDescription
                )
            }
        }.value

        if isImageUTI, let img = NSImage(contentsOf: targetURL) {
            previewImage = img
        } else {
            previewImage = NSImage(contentsOf: targetURL)
        }

        if let err = result.error {
            errorMessage = err
        } else {
            if let text = result.text {
                textContent = text
                textTruncated = result.textTruncated
            } else {
                textContent = "(Binary file — switch to Hex view)"
                textTruncated = false
            }
            hexLines = result.hexLines
            hexTruncated = result.hexTruncated

            if isImageUTI && previewImage != nil {
                mode = .image
            } else if result.text != nil {
                mode = .text
            } else {
                mode = .hex
            }
        }
        isLoading = false
    }

    private struct LoadedPreview: Sendable {
        let text: String?
        let textTruncated: Bool
        let hexLines: [String]
        let hexTruncated: Bool
        let error: String?
    }

    nonisolated private static func formatHexDump(_ data: Data) -> [String] {
        var lines: [String] = []
        let bytes = Array(data)
        lines.reserveCapacity((bytes.count + 15) / 16)
        var offset = 0
        while offset < bytes.count {
            let end = min(offset + 16, bytes.count)
            let chunk = bytes[offset..<end]
            var hexPart = ""
            var asciiPart = ""
            for i in 0..<16 {
                if i < chunk.count {
                    let b = chunk[chunk.startIndex + i]
                    hexPart += String(format: "%02x ", b)
                    asciiPart.append((b >= 0x20 && b <= 0x7e) ? Character(UnicodeScalar(b)) : ".")
                } else {
                    hexPart += "   "
                }
                if i == 7 { hexPart += " " }
            }
            lines.append(String(format: "%08x: %@ |%@|", offset, hexPart, asciiPart))
            offset = end
        }
        return lines
    }
}
