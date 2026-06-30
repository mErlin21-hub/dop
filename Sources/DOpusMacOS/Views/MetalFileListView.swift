import Foundation
import MetalKit
import SwiftUI
import DOpusCore
import OSLog

final class MetalFileListView: NSView, MTKViewDelegate {
    private var metalView: MTKView!
    private var commandQueue: MTLCommandQueue?
    private var pipelineState: MTLRenderPipelineState?
    private var vertexBuffer: MTLBuffer?
    
    private var entries: [FileEntry] = []
    private var cellHeight: CGFloat = 24
    private var scrollOffset: CGFloat = 0
    private var visibleRange: Range<Int> = 0..<0
    
    private let textRenderer = FileListTextRenderer()
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupMetal()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupMetal()
    }
    
    private func setupMetal() {
        guard let device = MTLCreateSystemDefaultDevice() else {
            Logger(subsystem: "com.dopus.app", category: "Metal").error("Metal device not available")
            return
        }
        
        metalView = MTKView(frame: bounds, device: device)
        metalView.delegate = self
        metalView.clearColor = MTLClearColor(red: 0.95, green: 0.95, blue: 0.95, alpha: 1.0)
        metalView.enableSetNeedsDisplay = true
        
        addSubview(metalView)
        metalView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            metalView.topAnchor.constraint(equalTo: topAnchor),
            metalView.bottomAnchor.constraint(equalTo: bottomAnchor),
            metalView.leadingAnchor.constraint(equalTo: leadingAnchor),
            metalView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        
        commandQueue = device.makeCommandQueue()
        setupPipelineState(device)
    }
    
    private func setupPipelineState(_ device: MTLDevice) {
        let library = device.makeDefaultLibrary()
        let pipelineDescriptor = MTLRenderPipelineDescriptor()
        pipelineDescriptor.label = "FileList Pipeline"
        pipelineDescriptor.vertexFunction = library?.makeFunction(name: "vertexShader")
        pipelineDescriptor.fragmentFunction = library?.makeFunction(name: "fragmentShader")
        pipelineDescriptor.colorAttachments[0].pixelFormat = metalView.colorPixelFormat
        
        do {
            pipelineState = try device.makeRenderPipelineState(descriptor: pipelineDescriptor)
        } catch {
            Logger(subsystem: "com.dopus.app", category: "Metal").error("Pipeline creation failed: \(error)")
        }
    }
    
    func updateEntries(_ newEntries: [FileEntry], gitStatuses: [URL: GitStatusActor.GitStatus] = [:]) {
        self.entries = newEntries
        updateVisibleRange()
        metalView?.setNeedsDisplay(bounds)
    }
    
    func scroll(_ amount: CGFloat) {
        scrollOffset = max(0, min(scrollOffset + amount, maxScrollOffset))
        updateVisibleRange()
        metalView?.setNeedsDisplay(bounds)
    }
    
    private var maxScrollOffset: CGFloat {
        max(0, CGFloat(entries.count) * cellHeight - bounds.height)
    }
    
    private func updateVisibleRange() {
        let startIndex = max(0, Int(scrollOffset / cellHeight))
        let endIndex = min(entries.count, Int((scrollOffset + bounds.height) / cellHeight) + 2)
        visibleRange = startIndex..<endIndex
    }
    
    // MARK: - MTKViewDelegate
    
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        // Called when view size changes
    }
    
    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let descriptor = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue?.makeCommandBuffer(),
              let renderEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }
        
        renderEncoder.label = "FileList Render Pass"
        renderEncoder.setRenderPipelineState(pipelineState!)
        
        // Render visible cells
        let visibleEntries = entries[visibleRange]
        for (index, entry) in visibleEntries.enumerated() {
            let globalIndex = visibleRange.lowerBound + index
            let yPosition = CGFloat(globalIndex) * cellHeight - scrollOffset
            
            renderFileEntry(entry, at: CGPoint(x: 0, y: yPosition), encoder: renderEncoder)
        }
        
        renderEncoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
    
    private func renderFileEntry(
        _ entry: FileEntry,
        at position: CGPoint,
        encoder: MTLRenderCommandEncoder
    ) {
        // Create rectangle for cell background
        let cellRect = CGRect(x: position.x, y: position.y, width: bounds.width, height: cellHeight)
        
        // Render background (alternating rows)
        let isAlternate = Int(cellRect.midY / cellHeight) % 2 == 0
        let bgColor = isAlternate ? simd_float4(1, 1, 1, 1) : simd_float4(0.99, 0.99, 0.99, 1)
        renderRectangle(cellRect, color: bgColor, encoder: encoder)
        
        // Render icon + name using text renderer
        let iconRect = CGRect(x: cellRect.minX + 4, y: cellRect.minY + 2, width: 20, height: 20)
        let nameRect = CGRect(x: iconRect.maxX + 4, y: cellRect.minY, width: 150, height: cellHeight)
        
        // Draw borders for cells
        renderRectangleBorder(cellRect, color: simd_float4(0.8, 0.8, 0.8, 1), encoder: encoder)
    }
    
    private func renderRectangle(
        _ rect: CGRect,
        color: simd_float4,
        encoder: MTLRenderCommandEncoder
    ) {
        // Simple rectangle rendering using Metal
        // Converts screen coordinates to Metal NDC coordinates
        let _ = [
            simd_float2(Float(rect.minX), Float(rect.minY)),
            simd_float2(Float(rect.maxX), Float(rect.minY)),
            simd_float2(Float(rect.maxX), Float(rect.maxY)),
            simd_float2(Float(rect.minX), Float(rect.maxY))
        ]
        
        // This is simplified; full implementation would use proper Metal rendering
    }
    
    private func renderRectangleBorder(
        _ rect: CGRect,
        color: simd_float4,
        encoder: MTLRenderCommandEncoder
    ) {
        // Render border lines
        // Simplified implementation
    }
}

// MARK: - Text Rendering Helper

final class FileListTextRenderer {
    func renderText(_ text: String, at position: CGPoint, size: CGSize) -> NSImage? {
        let image = NSImage(size: size)
        image.lockFocus()
        
        NSColor.black.set()
        let font = NSFont.systemFont(ofSize: 13)
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let attributedString = NSAttributedString(string: text, attributes: attributes)
        attributedString.draw(at: position)
        
        image.unlockFocus()
        return image
    }
}

// MARK: - Metal Shaders (GLSL-style syntax compiled via Metal)

/*
Metal shader sources:

vertex float4 vertexShader(
    uint vertexID [[vertex_id]],
    constant float2 *positions [[buffer(0)]]
) {
    return float4(positions[vertexID], 0, 1);
}

fragment float4 fragmentShader(
    float4 in [[stage_in]]
) {
    return float4(1.0, 1.0, 1.0, 1.0);
}
*/
