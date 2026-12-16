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
            window.orderOut(nil)
        } else { showPanel() }
    }

    @objc func showPanel() {
        model.controls.present(on: pointerScreen)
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
            button.action = #selector(showPanel)
        }
        let panel = model.controls
        do { try FileManager.default.createDirectory(at: model.folder, withIntermediateDirectories: true) }
        catch { model.note = error.localizedDescription }
        model.refresh()
        let content = ScrollView(.vertical) {
            Controls(model: model).fixedSize(horizontal: false, vertical: true)
        }.scrollBounceBehavior(.basedOnSize)
        let view = NSHostingView(rootView: content)
        view.sizingOptions = []
        panel.contentView = view
        DispatchQueue.main.async { [weak self] in self?.showPanel() }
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
        return false
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model.phase == .ready { return .terminateNow }
        model.requestQuit()
        return .terminateLater
    }
}
