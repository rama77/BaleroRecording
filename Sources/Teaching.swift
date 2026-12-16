import AppKit
import ScreenCaptureKit
import AVFoundation
import Accelerate

final class LevelMeter: NSObject, SCStreamOutput {
    let queue = DispatchQueue(label: "balero.levels")
    private var last = [Int: Double]()
    var report: (@MainActor (SCStream, Bool, Double) -> Void)?

    static func level(_ sample: CMSampleBuffer) -> Double {
        guard let desc = sample.formatDescription?.audioStreamBasicDescription,
              desc.mFormatID == kAudioFormatLinearPCM else { return 0 }
        var peak: Float = 0
        try? sample.withAudioBufferList { buffers, _ in
            for buffer in buffers {
                guard let pointer = buffer.mData else { continue }
                var value: Float = 0
                let length = vDSP_Length(buffer.mDataByteSize)
                if desc.mFormatFlags & kAudioFormatFlagIsFloat != 0 && desc.mBitsPerChannel == 32 {
                    vDSP_maxmgv(pointer.assumingMemoryBound(to: Float.self), 1, &value, length/4)
                } else if desc.mBitsPerChannel == 16 {
                    let samples = pointer.assumingMemoryBound(to: Int16.self)
                    for i in 0..<Int(length/2) { value = max(value, abs(Float(samples[i]))/32768) }
                } else if desc.mBitsPerChannel == 32 {
                    let samples = pointer.assumingMemoryBound(to: Int32.self)
                    for i in 0..<Int(length/4) { value = max(value, abs(Float(samples[i]))/2147483648) }
                }
                peak = max(value, peak)
            }
        }
        return max(0, min(1, 1 + 20 * log10(max(Double(peak), 0.0001)) / 55))
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - (last[type.rawValue] ?? 0) >= 0.07 else { return }
        last[type.rawValue] = now
        let level = Self.level(sample)
        Task { @MainActor in report?(stream, type == .microphone, level) }
    }
}

enum ZoomArea {
    static func crop(screen: CGRect, cursor: CGPoint) -> CGRect {
        let width = screen.width/2
        let height = screen.height/2
        let point = screen.contains(cursor) ? cursor : CGPoint(x: screen.midX, y: screen.midY)
        return CGRect(x: min(width, max(0, point.x-screen.minX-width/2)),
                      y: min(height, max(0, screen.maxY-point.y-height/2)), width: width, height: height)
    }
}

@MainActor final class BoxTool: NSView {
    private lazy var overlay: FloatingPanel = {
        let panel = floatingPanel()
        panel.acceptsInput = true
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.contentView = self
        return panel
    }()
    private var origin: CGPoint?
    private var box = CGRect.zero
    private var expiry: Task<Void,Never>?

    func toggle(on screen: NSScreen) {
        if overlay.isVisible { clear(); return }
        overlay.ignoresMouseEvents = false
        overlay.setFrame(screen.frame, display: true)
        overlay.makeKeyAndOrderFront(nil)
        overlay.orderFrontRegardless()
        NSCursor.crosshair.set()
        expire(after: 15)
    }
    private func expire(after seconds: Int) {
        expiry?.cancel()
        expiry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            self?.clear()
        }
    }
    func clear() {
        expiry?.cancel()
        origin = nil
        box = .zero
        needsDisplay = true
        if overlay.isVisible { overlay.orderOut(nil); NSCursor.arrow.set() }
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func cancelOperation(_ sender: Any?) { clear() }
    override func rightMouseDown(with event: NSEvent) { clear() }
    override func mouseDown(with event: NSEvent) { origin = event.locationInWindow }
    override func mouseDragged(with event: NSEvent) {
        guard let origin else { return }
        let point = event.locationInWindow
        box = CGRect(x: min(origin.x,point.x), y: min(origin.y,point.y),
                     width: abs(origin.x-point.x), height: abs(origin.y-point.y))
        needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        mouseDragged(with: event)
        guard box.width > 4, box.height > 4 else { clear(); return }
        overlay.ignoresMouseEvents = true
        overlay.resignKey()
        NSCursor.arrow.set()
        expire(after: 6)
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.01).setFill()
        dirtyRect.fill(using: .copy)
        guard !box.isEmpty else { return }
        let path = NSBezierPath(roundedRect: box, xRadius: 7, yRadius: 7)
        NSColor.black.withAlphaComponent(0.45).setStroke()
        path.lineWidth = 7
        path.stroke()
        NSColor.systemYellow.setStroke()
        path.lineWidth = 4
        path.stroke()
    }
}
