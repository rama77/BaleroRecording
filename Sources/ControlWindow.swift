import AppKit

@MainActor final class ControlWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 360, height: 670),
                   styleMask: [.nonactivatingPanel, .titled, .closable, .miniaturizable, .resizable],
                   backing: .buffered, defer: false)
        title = "Balero"
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isRestorable = false
        tabbingMode = .disallowed
        contentMinSize = NSSize(width: 360, height: 270)
        contentMaxSize = NSSize(width: 360, height: 1100)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications]
        appearance = NSAppearance(named: .darkAqua)
        backgroundColor = NSColor(srgbRed: 0.095, green: 0.105, blue: 0.13, alpha: 1)
        level = .floating
    }

    private var recorderView: NSView?
    private var originalFrame = CGRect.zero
    private var onBack: (() -> Void)?
    var browsing: Bool { recorderView != nil }

    func showLibrary(_ view: NSView, back: @escaping () -> Void) {
        guard !browsing, let area = (screen ?? NSScreen.main)?.visibleFrame else { return }
        recorderView = contentView
        originalFrame = frame
        onBack = back
        title = "Balero · Grabaciones"
        level = .normal
        contentMaxSize = CGSize(width:10000,height:10000)
        contentMinSize = CGSize(width:min(830,area.width),height:min(645,area.height-30))
        let w = min(1210,area.width), h = min(820,area.height)
        contentView = view
        setFrame(CGRect(x:floor(area.midX-w/2),y:floor(area.midY-h/2),width:w,height:h),display:true)
        makeKeyAndOrderFront(nil)
    }
    func showRecorder() {
        guard let recorderView else { return }
        let area = screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? originalFrame
        self.recorderView = nil
        onBack = nil
        title = "Balero"
        level = .floating
        contentMinSize = CGSize(width:360,height:270)
        contentMaxSize = CGSize(width:360,height:1100)
        contentView = recorderView
        setFrame(area.contains(originalFrame) ? originalFrame : Self.placement(in:area,height:originalFrame.height),display:true)
    }

    // Keep the same window number so ScreenCaptureKit continues to exclude it.
    private(set) var dismissal = 0
    override func miniaturize(_ sender: Any?) {
        dismissal += 1
        super.miniaturize(sender)
    }
    override func performClose(_ sender: Any?) {
        if let onBack { onBack(); return }
        dismissal += 1
        orderOut(nil)
    }

    static func placement(in area: CGRect, height: CGFloat) -> CGRect {
        let h = min(area.height, max(320, height))
        return CGRect(x: floor(area.midX - 180), y: floor(area.midY - h/2), width: 360, height: h)
    }

    func keepOnScreen(fallback: NSScreen?) {
        guard let area = (screen ?? fallback)?.visibleFrame else { return }
        if browsing {
            setFrame(constrainFrameRect(frame,to:screen ?? fallback),display:true)
            return
        }
        if !area.contains(frame) {
            setFrame(Self.placement(in: area, height: frame.height), display: true)
        }
    }

    func present(on target: NSScreen?) {
        if let onBack { onBack() }
        guard contentView != nil else { return }
        if NSApp.isHidden { NSApp.unhide(nil) }
        if isMiniaturized { deminiaturize(nil) }
        if !browsing, let area = target?.visibleFrame {
            setFrame(Self.placement(in: area, height: max(698,frame.height)), display: false)
        }
        if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        makeKeyAndOrderFront(nil)
        orderFrontRegardless()
        if !browsing, let target, screen != target {
            setFrame(Self.placement(in:target.visibleFrame,height:frame.height),display:true)
        }
    }
}
