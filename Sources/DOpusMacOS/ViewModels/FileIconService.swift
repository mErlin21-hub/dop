import AppKit
import Foundation
import QuickLookThumbnailing
import SwiftUI

enum FileIconStyle: String, CaseIterable, Identifiable, Codable {
    case sfSymbols = "sfSymbols"
    case nativeIcons = "nativeIcons"
    case thumbnails = "thumbnails"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sfSymbols:   return "SF Symbols"
        case .nativeIcons: return "Native macOS Icons"
        case .thumbnails:  return "Quick Look Thumbnails"
        }
    }
}

/// NSCache-backed provider for native macOS icons and Quick Look thumbnails.
@MainActor
final class FileIconService {
    static let shared = FileIconService()

    private let iconCache = NSCache<NSString, NSImage>()
    private let thumbCache = NSCache<NSString, NSImage>()

    private init() {
        iconCache.countLimit = 500
        thumbCache.countLimit = 500
    }

    func nativeIcon(for url: URL) -> NSImage {
        let key = url.path as NSString
        if let cached = iconCache.object(forKey: key) {
            return cached
        }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 16, height: 16)
        iconCache.setObject(icon, forKey: key)
        return icon
    }

    func cachedThumbnail(for url: URL, modificationDate: Date?) -> NSImage? {
        let key = cacheKey(for: url, modificationDate: modificationDate)
        return thumbCache.object(forKey: key)
    }

    func loadThumbnail(for url: URL, modificationDate: Date?) async -> NSImage {
        let key = cacheKey(for: url, modificationDate: modificationDate)
        if let cached = thumbCache.object(forKey: key) {
            return cached
        }

        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: 32, height: 32),
            scale: 2.0,
            representationTypes: [.thumbnail]
        )

        let generated: NSImage? = await withCheckedContinuation { continuation in
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
                continuation.resume(returning: representation?.nsImage)
            }
        }

        let image = generated ?? nativeIcon(for: url)
        thumbCache.setObject(image, forKey: key)
        return image
    }

    private func cacheKey(for url: URL, modificationDate: Date?) -> NSString {
        let stamp = modificationDate?.timeIntervalSince1970 ?? 0
        return "\(url.path)#\(Int(stamp))" as NSString
    }
}

/// Renders either a cached native icon or an async Quick Look thumbnail for a file list row.
struct FileRowIconView: View {
    let url: URL
    let modificationDate: Date?
    let useThumbnail: Bool

    @State private var image: NSImage?
    @State private var loadedKey: String = ""

    private var taskKey: String {
        "\(url.path)|\(modificationDate?.timeIntervalSince1970 ?? 0)|\(useThumbnail)"
    }

    var body: some View {
        let display = (loadedKey == taskKey ? image : nil)
            ?? (useThumbnail ? FileIconService.shared.cachedThumbnail(for: url, modificationDate: modificationDate) : nil)
            ?? FileIconService.shared.nativeIcon(for: url)
        Image(nsImage: display)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: 16, height: 16)
            .task(id: taskKey) {
                guard useThumbnail else {
                    image = nil
                    loadedKey = taskKey
                    return
                }
                let expectedKey = taskKey
                if loadedKey != expectedKey {
                    image = nil
                }
                let loaded = await FileIconService.shared.loadThumbnail(for: url, modificationDate: modificationDate)
                guard !Task.isCancelled else { return }
                loadedKey = expectedKey
                image = loaded
            }
    }
}
