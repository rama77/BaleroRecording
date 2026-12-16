import SwiftUI
import AVFoundation
import Carbon.HIToolbox

@main @MainActor final class App: NSObject, NSApplicationDelegate {
    let model = Recorder()
    var keys = [EventHotKeyRef]()
    private var statusItem: NSStatusItem?

    private var panelHeight: CGFloat = 640

    private var pointerScreen: NSScreen? {
        let point = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
    }

    private func fitPanel(on screen: NSScreen?, center: Bool) {
        guard let area = screen?.visibleFrame else { return }
        let panel = model.controls
        let h = min(panelHeight, area.height - 12)
        let x = center ? area.midX - 180 : min(max(area.minX, panel.frame.minX), area.maxX - 360)
        let y = center ? area.midY - h/2 : min(max(area.minY, panel.frame.maxY - h), area.maxY - h)
        let frame = NSRect(x: x.rounded(), y: y.rounded(), width: 360, height: h)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    @objc func togglePanel() {
        let panel = model.controls
        if panel.isVisible && panel.occlusionState.contains(.visible) && !NSApp.isHidden {
            panel.orderOut(nil)
        } else { showPanel() }
    }

    @objc func showPanel() {
        let panel = model.controls
        guard panel.contentView != nil else { return }
        let target = pointerScreen
        if NSApp.isHidden { NSApp.unhide(nil) }
        if panel.isMiniaturized { panel.deminiaturize(nil) }
        fitPanel(on: target, center: true)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        panel.displayIfNeeded()
    }

    static func main() {
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let icon = Bundle.main.url(forResource: "Balero", withExtension: "icns") {
            NSApp.applicationIconImage = NSImage(contentsOf: icon)
        }
        let menu = NSMenu()
        let submenu = NSMenu()
        let item = NSMenuItem()
        menu.addItem(item)
        item.submenu = submenu
        submenu.addItem(withTitle: "Salir de Balero", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        submenu.insertItem(withTitle: "Mostrar controles", action: #selector(showPanel), keyEquivalent: "1", at: 0).target = self
        NSApp.mainMenu = menu
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = status
        if let button = status.button {
            button.image = NSImage(systemSymbolName: "record.circle", accessibilityDescription: "Controles de Balero")
            button.toolTip = "Balero · Mostrar u ocultar controles"
            button.target = self
            button.action = #selector(togglePanel)
        }
        let panel = model.controls
        panel.title = "Balero"
        panel.acceptsInput = true
        panel.isMovable = true
        panel.isMovableByWindowBackground = false
        do { try FileManager.default.createDirectory(at: model.folder, withIntermediateDirectories: true) }
        catch { model.note = error.localizedDescription }
        model.refresh()
        let content = ScrollView(.vertical) {
            Controls(model: model)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { [weak self] height in
                    guard height.isFinite, height > 100 else { return }
                    DispatchQueue.main.async {
                        guard let self else { return }
                        self.panelHeight = ceil(height)
                        self.fitPanel(on: self.model.controls.screen ?? self.pointerScreen, center: false)
                    }
                }
        }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.never)
        let view = NSHostingView(rootView: content)
        view.sizingOptions = []
        view.frame = panel.contentRect(forFrameRect: panel.frame)
        view.autoresizingMask = [.width, .height]
        panel.contentView = view
        showPanel()
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification, NSApplication.didChangeScreenParametersNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.model.refresh()
                    if self.model.controls.isVisible {
                        self.fitPanel(on: self.model.controls.screen ?? self.pointerScreen, center: false)
                    }
                }
            }
        }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.model.tick()
                let label = self.model.phase == .live ? "● " + clockText(self.model.seconds) : self.model.phase == .paused ? "Ⅱ " + clockText(self.model.seconds) : self.model.phase == .saving ? "…" : ""
                guard self.statusItem?.button?.title != label else { return }
                self.statusItem?.length = label.isEmpty ? NSStatusItem.squareLength : NSStatusItem.variableLength
                self.statusItem?.button?.title = label
                self.statusItem?.button?.imagePosition = label.isEmpty ? .imageOnly : .noImage
            }
        }
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var key = EventHotKeyID()
            guard let event, GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                key.signature == 0x42414C45 else { return OSStatus(eventNotHandledErr) }
            let id = key.id
            DispatchQueue.main.async {
                guard let app = NSApp.delegate as? App else { return }
                switch id {
                case 1: app.togglePanel()
                case 2: app.model.mark()
                case 3: app.model.snapshot()
                case 4: app.model.stop()
                case 5: app.model.togglePause()
                case 6: app.model.zoom()
                case 7: app.model.rectangle()
                default: break
                }
            }
            return noErr
        }, 1, &event, nil, nil)
        let codes = [("B",kVK_ANSI_B), ("M",kVK_ANSI_M), ("S",kVK_ANSI_S), ("R",kVK_ANSI_R), ("P",kVK_ANSI_P), ("Z",kVK_ANSI_Z), ("D",kVK_ANSI_D)]
        for (index, pair) in codes.enumerated() {
            var key: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x42414C45, id: UInt32(index+1))
            if installed == noErr, RegisterEventHotKey(UInt32(pair.1), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &key) == noErr, let key {
                keys.append(key)
            } else {
                model.missingKeys.append(pair.0)
                if index == 0 { model.shortcut = "Dock" }
            }
        }
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        model.checkScreenPermission()
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: "Mostrar controles", action: #selector(showPanel), keyEquivalent: "").target = self
        return menu
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model.phase == .ready { return .terminateNow }
        model.requestQuit()
        return .terminateLater
    }
}
