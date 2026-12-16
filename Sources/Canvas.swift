import AppKit

enum Tool: String, CaseIterable {
    case zoom = "Zoom", pen = "Lápiz", box = "Recuadro", arrow = "Flecha"
    case focus = "Foco", cover = "Cubrir", oval = "Óvalo", text = "Texto"

    var icon: String {
        switch self {
        case .zoom: return "plus.magnifyingglass"
        case .pen: return "pencil"
        case .box: return "rectangle"
        case .arrow: return "arrow.up.right"
        case .focus: return "circle.dotted"
        case .cover: return "rectangle.fill"
        case .oval: return "oval"
        case .text: return "textformat"
        }
    }
    var hint: String {
        switch self {
        case .zoom: return "Hacé clic donde quieras ampliar el video"
        case .pen: return "Arrastrá para dibujar sobre la pantalla"
        case .box: return "Arrastrá para enmarcar una zona"
        case .arrow: return "Arrastrá hacia lo que querés señalar"
        case .focus: return "Arrastrá para iluminar una zona y oscurecer el resto"
        case .cover: return "Arrastrá para tapar una zona fija con negro"
        case .oval: return "Arrastrá para rodear una zona"
        case .text: return "Hacé clic, escribí y pulsá Retorno"
        }
    }
}

private struct Stroke {
    let tool: Tool
    let start: CGPoint
    var end: CGPoint
    let color: NSColor
    let width: CGFloat
    var path = NSBezierPath()
    var text = ""

    var rect: CGRect {
        CGRect(x: min(start.x,end.x), y: min(start.y,end.y),
               width: abs(end.x-start.x), height: abs(end.y-start.y))
    }

    func render(in bounds: CGRect) {
        let shape: NSBezierPath
        switch tool {
        case .zoom: return
        case .text:
            let label = text.isEmpty ? "▏" : text
            label.draw(at: start, withAttributes: [.font: NSFont.boldSystemFont(ofSize: 16 + 3*width),
                        .foregroundColor: color, .backgroundColor: NSColor.black.withAlphaComponent(0.78)])
            return
        case .focus:
            shape = NSBezierPath(rect: bounds)
            shape.appendRect(rect)
            shape.windingRule = .evenOdd
            NSColor.black.withAlphaComponent(0.65).setFill()
            shape.fill()
            return
        case .cover:
            NSColor.black.setFill()
            rect.fill()
            return
        case .box: shape = NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5)
        case .oval: shape = NSBezierPath(ovalIn: rect)
        case .pen: shape = path
        case .arrow:
            shape = NSBezierPath()
            shape.move(to: start)
            shape.line(to: end)
            let angle = atan2(start.y-end.y, start.x-end.x)
            let length = min(12 + width*2, hypot(rect.width, rect.height)*0.45)
            for offset in [-0.5, 0.5] {
                shape.move(to: end)
                shape.line(to: CGPoint(x: end.x + cos(angle+offset)*length, y: end.y + sin(angle+offset)*length))
            }
        }
        shape.lineCapStyle = .round
        shape.lineJoinStyle = .round
        NSColor.black.withAlphaComponent(0.45).setStroke()
        shape.lineWidth = width + 2
        shape.stroke()
        color.setStroke()
        shape.lineWidth = width
        shape.stroke()
    }
}

@MainActor final class Canvas: NSView {
    private lazy var overlay: FloatingPanel = {
        let p = floatingPanel()
        p.acceptsInput = true
        p.hasShadow = false
        p.contentView = self
        return p
    }()
    private var strokes = [Stroke]()
    private var draft: Stroke?
    private var tool: Tool?
    var color = NSColor.systemYellow
    var width: CGFloat = 4
    var done: ((CGPoint?) -> Void)?
    var count: Int { strokes.count }

    func arm(_ tool: Tool, on screen: NSScreen) {
        draft = nil
        self.tool = tool
        overlay.setFrame(screen.frame, display: true)
        overlay.ignoresMouseEvents = false
        overlay.makeKeyAndOrderFront(nil)
        overlay.makeFirstResponder(self)
        overlay.orderFrontRegardless()
        needsDisplay = true
    }
    func cancel() {
        draft = nil
        tool = nil
        overlay.ignoresMouseEvents = true
        overlay.resignKey()
        if strokes.isEmpty { overlay.orderOut(nil) }
        NSCursor.arrow.set()
        needsDisplay = true
    }
    func clear() { strokes.removeAll(); cancel() }
    func undo() { _ = strokes.popLast(); cancel() }
    private func finish(_ point: CGPoint? = nil) {
        if let draft {
            if draft.tool == .focus { strokes.removeAll { $0.tool == .focus } }
            strokes.append(draft)
        }
        cancel()
        done?(point)
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func cancelOperation(_ sender: Any?) { draft = nil; finish() }
    override func rightMouseDown(with event: NSEvent) { cancelOperation(nil) }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { cancelOperation(nil); return }
        guard tool == .text, draft != nil else { return }
        switch event.keyCode {
        case 36, 76:
            if draft?.text.isEmpty == true { draft = nil }
            finish()
        case 51: if draft?.text.isEmpty == false { draft?.text.removeLast() }
        default:
            if let value = event.characters, event.modifierFlags.intersection([.command,.control]).isEmpty {
                draft?.text += value
            }
        }
        needsDisplay = true
    }
    override func mouseDown(with event: NSEvent) {
        guard let tool, tool != .zoom else { return }
        let p = event.locationInWindow
        draft = Stroke(tool: tool, start: p, end: p, color: color, width: width)
        draft?.path.move(to: p)
        needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) {
        draft?.end = event.locationInWindow
        if tool == .pen { draft?.path.line(to: event.locationInWindow) }
        needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        guard let tool, tool != .text else { return }
        if tool == .zoom { finish(overlay.convertPoint(toScreen: event.locationInWindow)); return }
        mouseDragged(with: event)
        if let r = draft?.rect, tool != .pen && (tool == .arrow ? hypot(r.width,r.height) < 4 : min(r.width,r.height) < 4) {
            draft = nil
        }
        finish()
    }
    override func draw(_ dirtyRect: NSRect) {
        (tool == nil ? NSColor.clear : NSColor.black.withAlphaComponent(0.01)).setFill()
        dirtyRect.fill(using: .copy)
        for stroke in strokes { stroke.render(in: bounds) }
        draft?.render(in: bounds)
    }
}
