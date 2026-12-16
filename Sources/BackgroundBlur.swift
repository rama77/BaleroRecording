import AVFoundation
import CoreImage
import Vision

// All processing runs on the video output queue. Only the finished image reaches AppKit.
final class BackgroundBlur: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let segmentation: VNGeneratePersonSegmentationRequest = {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return request
    }()
    let queue = DispatchQueue(label: "balero.portrait", qos: .userInitiated)
    private var intensity = 0.0
    private var deliver: (@MainActor (CGImage?, Bool) -> Void)?
    private var lastTime = -Double.infinity

    func configure(_ amount: Double, deliver: (@MainActor (CGImage?, Bool) -> Void)?) {
        queue.async {
            self.intensity = amount
            self.deliver = deliver
            self.lastTime = -.infinity
        }
    }

    static func composite(_ image: CIImage, mask: CIImage?, amount: Double) -> CIImage {
        let bounds = image.extent
        let background = image.clampedToExtent()
            .applyingGaussianBlur(sigma: amount * bounds.width * 0.055)
            .cropped(to: bounds)
        guard let mask else { return background }
        let matte = mask.transformed(by: CGAffineTransform(scaleX: bounds.width / mask.extent.width,
                                                           y: bounds.height / mask.extent.height))
            .clampedToExtent().applyingGaussianBlur(sigma: 1.5).cropped(to: bounds)
        return image.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: background, kCIInputMaskImageKey: matte
        ])
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard intensity > 0, let deliver, let buffer = sampleBuffer.imageBuffer else { return }
        let time = sampleBuffer.presentationTimeStamp.seconds
        guard time < lastTime || time - lastTime >= 1.0 / 25 else { return }
        lastTime = time
        autoreleasepool {
            let raw = CIImage(cvPixelBuffer: buffer)
            let side = min(raw.extent.width, raw.extent.height)
            let scale = min(1, 640 / side)
            let x = (raw.extent.width - side) / 2
            let y = (raw.extent.height - side) / 2
            let image = raw.cropped(to: CGRect(x: x, y: y, width: side, height: side))
                .transformed(by: CGAffineTransform(translationX: -x, y: -y))
                .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            var mask: CIImage?
            do {
                try VNImageRequestHandler(ciImage: image, options: [:]).perform([segmentation])
                if let result = segmentation.results?.first { mask = CIImage(cvPixelBuffer: result.pixelBuffer) }
            } catch { mask = nil }
            let portrait = Self.composite(image, mask: mask, amount: intensity).oriented(.upMirrored)
            let frame = context.createCGImage(portrait, from: portrait.extent)
            let failed = mask == nil || frame == nil
            DispatchQueue.main.async { deliver(frame, failed) }
        }
    }
}
