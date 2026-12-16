import AppKit

final class FloatingPanel: NSPanel {
    var acceptsInput = false
    override var canBecomeKey: Bool { acceptsInput }
}

@MainActor func floatingPanel(interactive: Bool = false) -> FloatingPanel {
    let p = FloatingPanel(contentRect: interactive ? NSRect(x: 0, y: 0, width: 360, height: 640) : .zero, styleMask: interactive ? [.borderless] : [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    p.isOpaque = false
    p.backgroundColor = .clear
    p.hasShadow = true
    p.hidesOnDeactivate = false
    p.isReleasedWhenClosed = false
    p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    p.level = interactive ? .floating : .statusBar
    return p
}
