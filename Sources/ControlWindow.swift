import AppKit

@MainActor final class ControlWindow: NSWindow {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 360, height: 670),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable],
                   backing: .buffered, defer: false)
        title = "Balero"
        isReleasedWhenClosed = false
        isRestorable = false
        tabbingMode = .disallowed
        contentMinSize = NSSize(width: 360, height: 270)
        contentMaxSize = NSSize(width: 360, height: 1100)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        appearance = NSAppearance(named: .darkAqua)
        backgroundColor = NSColor(srgbRed: 0.095, green: 0.105, blue: 0.13, alpha: 1)
        level = .floating
    }

    // Keep the same window number so ScreenCaptureKit continues to exclude it.
    override func performClose(_ sender: Any?) {
        orderOut(nil)
    }

    static func placement(in area: CGRect, height: CGFloat) -> CGRect {
        let h = min(area.height, max(320, height))
        return CGRect(x: floor(area.midX - 180), y: floor(area.midY - h/2), width: 360, height: h)
    }

    func keepOnScreen(fallback: NSScreen?) {
        guard let area = (screen ?? fallback)?.visibleFrame else { return }
        if !area.contains(frame) {
            setFrame(Self.placement(in: area, height: frame.height), display: true)
        }
    }

    func present(on target: NSScreen?) {
        guard contentView != nil else { return }
        if NSApp.isHidden { NSApp.unhide(nil) }
        if isMiniaturized { deminiaturize(nil) }
        if let area = target?.visibleFrame {
            setFrame(Self.placement(in: area, height: max(698,frame.height)), display: false)
        }
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        orderFrontRegardless()
    }
}
