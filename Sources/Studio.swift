import SwiftUI
import Carbon.HIToolbox

enum WheelShortcut: String, CaseIterable {
    case tools = "⌃⌥T", control = "⌃⌥ Espacio", shift = "⇧⌥ Espacio", off = "Desactivado"
    var modifiers: Int {
        optionKey | (self == .control || self == .tools ? controlKey : self == .shift ? shiftKey : 0)
    }
}

@MainActor final class Studio: ObservableObject {
    unowned let model: Recorder
    let panel = floatingPanel()
    let canvas = Canvas(frame: .zero)
    @Published var active: Tool?
    @Published var palette = false
    @Published var wheel = false
    @Published var hint = ""
    @Published var ink = 0
    @Published var thickness: CGFloat = 4
    @Published var conflict = false
    let inks: [NSColor] = [.systemYellow,.systemRed,.systemMint,.white]
    private var key: EventHotKeyRef?
    private var home: CGRect?
    private var lastAction = Date.distantPast
    var activeSession: Bool { model.presenting || (model.phase == .live && !model.hideOnStart && !model.audioOnly) }

    init(_ model: Recorder) {
        self.model = model
        panel.level = .popUpMenu
        canvas.done = { [weak self] point in
            guard let self else { return }
            self.active = nil
            self.lastAction = Date()
            if let point { self.model.setZoom(point) }
        }
    }
    func register() {
        if let key { UnregisterEventHotKey(key); self.key = nil }
        conflict = false
        guard activeSession, model.wheelShortcut != .off else { return }
        let id = EventHotKeyID(signature: 0x42414C45, id: 8)
        conflict = RegisterEventHotKey(UInt32(model.wheelShortcut == .tools ? kVK_ANSI_T : kVK_Space), UInt32(model.wheelShortcut.modifiers),
                                      id, GetApplicationEventTarget(), 0, &key) != noErr
    }
    func show(reset: Bool = false) {
        guard let screen = model.screen ?? NSScreen.main else { return }
        if reset { home = nil; wheel = false; palette = false }
        // AppKit supplies an empty NSView even for a new borderless panel.
        if !(panel.contentView is NSHostingView<StudioBar>) {
            let host = NSHostingView(rootView: StudioBar(studio: self, model: model))
            host.sizingOptions = []
            panel.contentView = host
        }
        layout(on: screen)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.orderFrontRegardless()
    }
    private func layout(on screen: NSScreen) {
        hint = ""
        let cursor = NSEvent.mouseLocation
        let size = wheel ? CGSize(width: 300,height: 300) : CGSize(width: model.presenting ? 468 : 592,height: palette ? 114 : 76)
        let area = (wheel ? NSScreen.screens.first { $0.frame.contains(cursor) } : home.flatMap { rect in
            NSScreen.screens.first { $0.frame.contains(CGPoint(x: rect.midX,y: rect.midY)) }
        })?.visibleFrame ?? screen.visibleFrame
        let center = wheel ? cursor : CGPoint(x: home?.midX ?? area.midX, y: (home?.minY ?? area.minY+18)+size.height/2)
        let x = max(area.minX,min(center.x-size.width/2,area.maxX-size.width))
        let y = max(area.minY,min(center.y-size.height/2,area.maxY-size.height))
        panel.setFrame(CGRect(origin: CGPoint(x:x,y:y),size:size), display:true)
    }
    func toggleWheel() {
        guard activeSession else { return }
        if !wheel {
            home = panel.frame
            cancel()
        }
        wheel.toggle()
        show()
    }
    func setPalette(_ visible: Bool) {
        if !wheel { home = panel.frame }
        wheel = false
        palette = visible
        show()
    }
    func choose(_ tool: Tool) {
        guard activeSession, let screen = model.screen else { return }
        if active == tool { cancel(); setPalette(false); return }
        cancel()
        setPalette(tool != .zoom)
        if tool == .zoom {
            model.zoomMode = .manual
            if model.zoomed { model.setZoom(nil); return }
        }
        active = tool
        canvas.color = inks[ink]
        canvas.width = thickness
        canvas.arm(tool, on: screen)
        panel.orderFrontRegardless()
    }
    func cancel() {
        active = nil
        canvas.cancel()
    }
    func close() {
        cancel()
        canvas.clear()
        panel.orderOut(nil)
        wheel = false
        palette = false
        register()
    }
    func autoTarget() -> CGPoint? {
        let p = NSEvent.mouseLocation
        guard active == nil, !wheel, Date().timeIntervalSince(lastAction) > 0.4,
              model.screen?.frame.contains(p) == true,
              ![panel,model.controls,model.camera.panel].contains(where: { $0.isVisible && $0.frame.contains(p) }) else { return nil }
        return p
    }
}

private struct StudioBar: View {
    @ObservedObject var studio: Studio
    @ObservedObject var model: Recorder
    let mint = Color(red:0.48,green:0.91,blue:0.76)
    let background = Color(red:0.09,green:0.1,blue:0.13)
    var tools: [Tool] { Tool.allCases.filter { !model.presenting || $0 != .zoom } }
    var paused: Bool { model.phase == .paused }
    var enabled: Bool { studio.activeSession }
    var guidance: String {
        if !studio.hint.isEmpty { return studio.hint }
        if let active = studio.active { return active.hint + "   ·   Esc para cancelar" }
        if paused { return "En pausa   ·   Usá ▶ para continuar" }
        if !enabled { return model.phase.rawValue + "…" }
        if !model.note.isEmpty && !model.presenting { return model.note }
        let shortcut = studio.conflict ? "Atajo ocupado" : model.wheelShortcut == .off ? "" : model.wheelShortcut.rawValue
        return (model.presenting ? "Presentación sin grabar" : "Zoom · " + model.zoomMode.rawValue) + "     /     Menú circular  " + shortcut
    }

    func button(_ icon: String, _ title: String, _ key: String = "", selected: Bool = false,
                tint: Color = .white, action: @escaping () -> Void) -> some View {
        let label = key.isEmpty || model.missingKeys.contains(key) ? title : title + "   ⌃⌥" + key
        return Button(action: action) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium))
                .foregroundStyle(selected ? background : tint)
                .frame(width: 32,height: 32)
                .background(selected ? mint : Color.white.opacity(studio.hint == label ? 0.18 : 0.04), in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label)
            .onHover { over in
                if over { studio.hint = label } else if studio.hint == label { studio.hint = "" }
            }
    }
    func toolButton(_ t: Tool) -> some View {
        let out = t == .zoom && model.zoomed
        return button(out ? "minus.magnifyingglass" : t.icon, out ? "Volver al encuadre completo" : t.rawValue + " · " + t.hint,
                      t == .box ? "D" : t == .zoom ? "Z" : "", selected: studio.active == t || out) { studio.choose(t) }
            .disabled(!enabled || (t == .zoom && model.switching))
    }
    var drawing: some View {
        HStack(spacing: 5) {
            toolButton(.oval)
            toolButton(.text)
            Divider()
            ForEach(studio.inks.indices, id: \.self) { i in
                Button {
                    studio.ink = i
                    studio.canvas.color = studio.inks[i]
                } label: {
                    Circle().fill(Color(nsColor:studio.inks[i])).frame(width:17,height:17).padding(3)
                        .overlay(Circle().stroke(studio.ink == i ? .white : .clear))
                }.buttonStyle(.plain).accessibilityLabel(["Amarillo","Rojo","Menta","Blanco"][i])
            }
            Divider()
            ForEach([CGFloat(2),4,8], id: \.self) { width in
                Button {
                    studio.thickness = width
                    studio.canvas.width = width
                } label: {
                    Circle().fill(studio.thickness == width ? mint : Color.gray).frame(width:width+3,height:width+3).frame(width:22,height:28).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Grosor " + String(Int(width)))
            }
            Divider()
            button("arrow.uturn.backward","Deshacer el último dibujo") { studio.cancel(); studio.canvas.undo() }
            button("trash","Borrar todos los dibujos") { studio.cancel(); studio.canvas.clear() }
            button("xmark","Cerrar herramientas de dibujo") { studio.cancel(); studio.setPalette(false) }
        }.frame(height:32)
    }
    var bar: some View {
        VStack(spacing:6) {
            HStack(spacing: 4) {
                Image(systemName:"line.3.horizontal").foregroundStyle(.secondary).frame(width:22,height:32).overlay(PanelGrip())
                    .onHover { studio.hint = $0 ? "Arrastrá desde acá para mover la barra" : "" }
                if !model.presenting {
                    Text(clockText(model.seconds)).font(.system(size:12,weight:.medium,design:.monospaced)).foregroundStyle(paused ? .yellow : mint)
                    button(paused ? "play.fill" : "pause.fill",paused ? "Continuar" : "Pausar","P") { model.togglePause() }.disabled(!enabled && !paused)
                    button("stop.fill","Detener y guardar","R",tint:.red) { model.stop() }.disabled(!enabled && !paused)
                    Divider()
                }
                ForEach(tools.filter { $0 != .oval && $0 != .text },id: \.self) { t in toolButton(t) }
                button("paintpalette","Colores, grosor, óvalo, texto y borrador",selected:studio.palette) {
                    studio.cancel(); studio.setPalette(!studio.palette)
                }.disabled(!enabled)
                if !model.presenting {
                    button("camera","Guardar captura y marcador","S") { model.snapshot() }.disabled(!enabled || model.takingShot)
                    button("bookmark","Marcar este momento","M") { model.mark() }.disabled(!enabled)
                }
                button("circle.grid.2x2","Abrir menú circular") { studio.toggleWheel() }.disabled(!enabled)
                if model.presenting {
                    button("xmark","Finalizar presentación",tint:.red) { model.presentation(false) }
                } else {
                    button("ellipsis","Mostrar controles y pantallas") { studio.cancel(); model.controls.present(on: studio.panel.screen) }
                }
            }.frame(height:32)
            if studio.palette { drawing }
            Text(guidance).font(.system(size:12)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(background,in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(.white.opacity(0.18)))
    }
    var radial: some View {
        ZStack {
            Circle().fill(background).overlay(Circle().strokeBorder(.white.opacity(0.18)))
            ForEach(Array(tools.enumerated()),id: \.element) { i,t in
                let angle = Double(i)*2*Double.pi/Double(tools.count)
                VStack(spacing:2) {
                    toolButton(t)
                    Text(t.rawValue).font(.caption)
                }.offset(x:108*sin(angle),y: -108*cos(angle))
            }
            VStack {
                button("xmark","Volver a la barra") { studio.toggleWheel() }
                Text(studio.hint.isEmpty ? "Elegí una herramienta" : studio.hint).font(.caption)
                    .multilineTextAlignment(.center).frame(width:125,height:50)
            }
        }
    }
    var body: some View {
        Group { if studio.wheel { radial } else { bar } }
            .environment(\.colorScheme,.dark).foregroundStyle(.white)
    }
}
