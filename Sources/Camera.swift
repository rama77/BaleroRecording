import AppKit
@preconcurrency import AVFoundation

final class Bubble: NSView {
    let portrait = CALayer()
    let preview = AVCaptureVideoPreviewLayer()
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        preview.videoGravity = .resizeAspectFill
        preview.backgroundColor = NSColor.black.cgColor
        preview.borderColor = NSColor.white.withAlphaComponent(0.9).cgColor
        preview.borderWidth = 3
        preview.masksToBounds = true
        layer?.addSublayer(preview)
        portrait.isHidden = true
        portrait.backgroundColor = preview.backgroundColor
        portrait.borderWidth = preview.borderWidth
        portrait.borderColor = preview.borderColor
        portrait.masksToBounds = true
        layer?.addSublayer(portrait)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        portrait.frame = bounds
        portrait.cornerRadius = bounds.width / 2
        preview.frame = bounds
        preview.cornerRadius = bounds.width / 2
        CATransaction.commit()
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

@MainActor final class Camera {
    let panel = floatingPanel()
    private let bubble = Bubble(frame: .zero)
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "balero.camera")
    private let processor = BackgroundBlur()
    private let output = AVCaptureVideoDataOutput()
    private var revision = 0
    var blurError: (Bool) -> Void = { _ in }

    func setBlur(_ amount: Double) {
        revision += 1
        let token = revision
        let enabled = amount > 0 && panel.isVisible
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bubble.preview.isHidden = enabled
        bubble.portrait.isHidden = !enabled
        if !enabled { bubble.portrait.contents = nil }
        CATransaction.commit()
        blurError(false)
        guard enabled else {
            processor.configure(0, deliver: nil)
            return
        }
        guard !session.outputs.isEmpty else {
            blurError(true)
            return
        }
        processor.configure(amount) { [weak self] frame, failed in
            guard let self, token == self.revision else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.bubble.portrait.contents = frame
            CATransaction.commit()
            self.blurError(failed)
        }
    }

    init() {
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.setSampleBufferDelegate(processor, queue: processor.queue)
        panel.contentView = bubble
        panel.level = .floating
        panel.title = "Cámara de Balero"
    }
    func show(_ device: AVCaptureDevice, on screen: NSScreen, size: CGFloat, blur: Double) throws {
        try queue.sync {
            if (session.inputs.first as? AVCaptureDeviceInput)?.device.uniqueID != device.uniqueID {
                let input = try AVCaptureDeviceInput(device: device)
                session.beginConfiguration()
                defer { session.commitConfiguration() }
                session.inputs.forEach { session.removeInput($0) }
                guard session.canAddInput(input) else { throw Message("No se pudo conectar la cámara.") }
                session.addInput(input)
                if session.outputs.isEmpty && session.canAddOutput(output) { session.addOutput(output) }
                if let video = output.connection(with: .video), video.isVideoMirroringSupported {
                    video.automaticallyAdjustsVideoMirroring = false
                    video.isVideoMirrored = false
                }
            }
        }
        if bubble.preview.session == nil { bubble.preview.session = session }
        if let connection = bubble.preview.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        bubble.portrait.contents = nil
        defer { setBlur(blur) }
        if panel.isVisible { return }
        let area = screen.visibleFrame
        panel.setFrame(NSRect(x: area.minX+24, y: area.minY+24, width: size, height: size), display: true)
        panel.orderFrontRegardless()
        queue.async { [session] in session.startRunning() }
    }
    func hide() {
        panel.orderOut(nil)
        setBlur(0)
        queue.async { [session] in session.stopRunning() }
    }
    func resize(_ size: CGFloat) {
        let frame = panel.frame
        let area = panel.screen?.visibleFrame ?? frame
        let x = max(area.minX, min(area.maxX-size, frame.midX-size/2))
        let y = max(area.minY, min(area.maxY-size, frame.midY-size/2))
        panel.setFrame(NSRect(x: x, y: y, width: size, height: size), display: true)
    }
}
