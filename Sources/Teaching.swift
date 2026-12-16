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

enum ZoomMode: String, CaseIterable {
    case manual = "Manual", click = "Al hacer clic", dwell = "Al detener el puntero"
}

struct ZoomTracker {
    var anchor: CGPoint?
    var since = 0.0
    var pressed = false
    var engaged = false

    enum Action: Equatable { case focus(CGPoint), reset }

    mutating func sample(point: CGPoint?, down: Bool, time: Double, mode: ZoomMode) -> Action? {
        defer { pressed = down }
        guard let point, mode != .manual else {
            anchor = nil
            defer { engaged = false }
            return engaged ? .reset : nil
        }
        let distance = anchor.map { hypot(point.x - $0.x, point.y - $0.y) } ?? .infinity
        if mode == .click && down && !pressed {
            anchor = point
            since = time
            engaged = true
            return .focus(point)
        }
        if mode == .click {
            if engaged && (time - since >= 2.5 || distance > 180) {
                engaged = false
                return .reset
            }
        } else if distance > (engaged ? 70 : 7) || down {
            anchor = point
            since = time
            defer { engaged = false }
            if engaged { return .reset }
        } else if !engaged && time - since >= 1.2 {
            engaged = true
            return .focus(point)
        }
        return nil
    }
}
