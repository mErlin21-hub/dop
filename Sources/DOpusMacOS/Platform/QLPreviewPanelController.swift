import Foundation
import QuickLookUI
import Combine
import DOpusCore

final class QLPreviewPanelController: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    
    private var previewPanel: QLPreviewPanel?
    private var selectedURLs: [URL] = []
    private var currentIndex: Int = 0
    
    static let shared = QLPreviewPanelController()
    
    override init() {
        super.init()
        setupPreviewPanel()
    }
    
    private func setupPreviewPanel() {
        previewPanel = QLPreviewPanel.shared()
        previewPanel?.dataSource = self
        previewPanel?.delegate = self
    }
    
    func showPreview(for urls: [URL], selectedIndex: Int = 0) {
        guard !urls.isEmpty else { return }
        self.selectedURLs = urls
        self.currentIndex = min(selectedIndex, urls.count - 1)
        
        previewPanel?.reloadData()
        previewPanel?.makeKeyAndOrderFront(nil)
    }
    
    func updatePreview(with urls: [URL]) {
        self.selectedURLs = urls
        self.currentIndex = 0
        previewPanel?.reloadData()
    }
    
    func togglePreviewPanel() {
        guard let panel = previewPanel else { return }
        
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.makeKeyAndOrderFront(nil)
        }
    }
    
    // MARK: - QLPreviewPanelDataSource
    
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        return selectedURLs.count
    }
    
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        guard index >= 0 && index < selectedURLs.count else { return nil }
        return selectedURLs[index] as QLPreviewItem
    }
    
    // MARK: - QLPreviewPanelDelegate
    
    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        // Handle keyboard navigation through previews
        if event.type == .keyDown {
            switch event.keyCode {
            case 123:  // Left arrow
                if currentIndex > 0 {
                    currentIndex -= 1
                    panel.reloadData()
                    return true
                }
            case 124:  // Right arrow
                if currentIndex < selectedURLs.count - 1 {
                    currentIndex += 1
                    panel.reloadData()
                    return true
                }
            default:
                break
            }
        }
        return false
    }
    
    func previewPanel(_ panel: QLPreviewPanel!, sourceFrameOnScreenFor item: (any QLPreviewItem)!) -> NSRect {
        // Return frame where preview originated from
        return NSRect(x: 100, y: 100, width: 100, height: 100)
    }
    
    func previewPanel(_ panel: QLPreviewPanel!, transitionImageFor item: (any QLPreviewItem)!, contentRect: UnsafeMutablePointer<NSRect>!) -> NSImage! {
        // Return thumbnail image for smooth transition
        let url = item as? URL ?? selectedURLs.first
        if let url = url {
            let workspace = NSWorkspace.shared
            return workspace.icon(forFile: url.path)
        }
        return nil
    }
}

// MARK: - Extension for FileEntry Quick Look

extension FileEntry {
    var canPreview: Bool {
        // Common previewable types
        let previewableTypes = ["com.adobe.pdf", "public.image", "public.video", "public.audio"]
        
        for typeID in previewableTypes {
            if contentType.conforms(to: UTType(typeID) ?? .data) {
                return true
            }
        }
        
        // Check common extensions
        let ext = url.pathExtension.lowercased()
        let previewableExts = ["pdf", "jpg", "jpeg", "png", "gif", "webp", "mov", "mp4", "m4v", "mp3", "m4a", "txt", "md"]
        return previewableExts.contains(ext)
    }
}
