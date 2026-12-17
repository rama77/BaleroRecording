import SwiftUI
import AVFoundation
import Carbon.HIToolbox

@main @MainActor final class App: NSObject, NSApplicationDelegate {
    let model = Recorder()
    var keys = [EventHotKeyRef]()
    private var statusItem: NSStatusItem?


    private var pointerScreen: NSScreen? {
        let point = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
    }

    @objc func togglePanel() {
        let window = model.controls
        if window.isVisible && window.isOnActiveSpace && !window.isMiniaturized &&
            window.occlusionState.contains(.visible) && !NSApp.isHidden {
            window.performClose(nil)
        } else { showPanel() }
    }

    @objc func showPanel() {
        model.controls.present(on: pointerScreen)
    }

    private var opening: Task<Void, Never>?
    private func openFromSystem() {
        opening?.cancel()
        let target = pointerScreen
        let dismissal = model.controls.dismissal
        opening = Task { @MainActor [weak self] in
            await Task.yield()
            guard let self, !Task.isCancelled, model.controls.dismissal == dismissal else { return }
            let panel = model.controls
            panel.present(on: target)
            // Launch Services can finish switching desktops after the first orderFront.
            try? await Task.sleep(for: .milliseconds(550))
            guard !Task.isCancelled, self.model.phase == .ready, !self.model.presenting,
                  !panel.browsing, !NSApp.isHidden, NSApp.isActive,
                  panel.dismissal == dismissal else { return }
            let destination = self.pointerScreen ?? target
            if !panel.isVisible || panel.isMiniaturized || !panel.isOnActiveSpace ||
                !panel.occlusionState.contains(.visible) || panel.screen != destination {
                panel.present(on: destination)
            }
        }
    }

    @objc func statusClicked() {
        guard model.phase != .ready || model.presenting else { showPanel(); return }
        guard let button = statusItem?.button else { return }
        let menu = NSMenu()
        func add(_ label: String, _ action: Selector) {
            menu.addItem(withTitle:label,action:action,keyEquivalent:"").target = self
        }
        if model.presenting {
            add("Finalizar presentación", #selector(endPresentation))
        } else if model.phase == .live || model.phase == .paused {
            add(model.phase == .paused ? "Continuar" : "Pausar", #selector(pause))
            if model.phase == .live {
                add("Agregar marcador", #selector(mark))
                if !model.audioOnly { add("Guardar captura", #selector(shot)) }
            }
            add("Detener y guardar", #selector(stop))
        }
        if model.studio.activeSession || (model.phase == .paused && !model.hideOnStart && !model.audioOnly) {
            add("Recuperar barra flotante", #selector(recover))
        }
        if model.studio.activeSession { add("Menú circular", #selector(openWheel)) }
        add("Mostrar controles", #selector(showPanel))
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:button.bounds.minY),in:button)
    }
    @objc func pause() { model.togglePause() }
    @objc func stop() { model.stop() }
    @objc func mark() { model.mark() }
    @objc func shot() { model.snapshot() }
    @objc func openWheel() { model.showTools(wheel:true) }
    @objc func recover() { model.studio.cancel(); model.studio.show(reset:true) }
    @objc func endPresentation() { model.presentation(false) }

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
        let edit = NSMenu(title:"Edición")
        let editItem = NSMenuItem()
        menu.addItem(editItem)
        editItem.submenu = edit
        edit.addItem(withTitle:"Cortar",action:#selector(NSText.cut(_:)),keyEquivalent:"x")
        edit.addItem(withTitle:"Copiar",action:#selector(NSText.copy(_:)),keyEquivalent:"c")
        edit.addItem(withTitle:"Pegar",action:#selector(NSText.paste(_:)),keyEquivalent:"v")
        edit.addItem(withTitle:"Seleccionar todo",action:#selector(NSText.selectAll(_:)),keyEquivalent:"a")
        let windows = NSMenu(title: "Ventana")
        let windowItem = NSMenuItem()
        menu.addItem(windowItem)
        windowItem.submenu = windows
        windows.addItem(withTitle: "Mostrar controles", action: #selector(showPanel), keyEquivalent: "").target = self
        windows.addItem(withTitle: "Minimizar", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: "Cerrar ventana", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = menu
        NSApp.windowsMenu = windows
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = status
        if let button = status.button {
            button.image = NSImage(systemSymbolName: "record.circle", accessibilityDescription: "Controles de Balero")
            button.toolTip = "Balero · Mostrar controles"
            button.target = self
            button.action = #selector(statusClicked)
        }
        let panel = model.controls
        do { try FileManager.default.createDirectory(at: model.folder, withIntermediateDirectories: true) }
        catch { model.note = error.localizedDescription }
        model.refresh()
        let view = NSHostingView(rootView: Controls(model: model))
        view.sizingOptions = []
        panel.contentView = view
        openFromSystem()
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification, NSApplication.didChangeScreenParametersNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.model.refresh()
                    if self.model.controls.isVisible {
                        self.model.controls.keepOnScreen(fallback: self.pointerScreen)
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
                case 8: app.model.studio.toggleWheel()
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
        let panel = model.controls
        guard model.phase == .ready, !model.presenting, !panel.browsing,
              !panel.isVisible || panel.isMiniaturized else { return }
        showPanel()
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: "Mostrar controles", action: #selector(showPanel), keyEquivalent: "").target = self
        return menu
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Let AppKit finish reopening the app before ordering the window.
        openFromSystem()
        return false
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model.library.working {
            model.library.show()
            return .terminateCancel
        }
        if model.phase == .ready { return .terminateNow }
        model.requestQuit()
        return .terminateLater
    }
}
