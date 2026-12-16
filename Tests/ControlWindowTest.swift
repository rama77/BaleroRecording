import AppKit
import SwiftUI

@main @MainActor struct ControlWindowTest {
    static func main() {
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        let window = delegate.model.controls
        for screen in NSScreen.screens {
            let rect = ControlWindow.placement(in: screen.visibleFrame, height: 660)
            precondition(screen.visibleFrame.contains(rect))
        }
        func check(_ title: String) {
            print(title, "visible", window.isVisible, "mini", window.isMiniaturized, "frame", window.frame, "content", window.contentView?.frame as Any, "occlusion",window.occlusionState.rawValue)
            precondition(window.isVisible && !window.isMiniaturized)
            precondition((window.contentView?.frame.height ?? 0) > 200)
            precondition(NSScreen.screens.contains { $0.visibleFrame.contains(window.frame) })
        }
        Task { @MainActor in
            try await Task.sleep(for: .seconds(1))
            check("Inicio")
            let id = window.windowNumber
            window.performMiniaturize(nil)
            try await Task.sleep(for: .seconds(1))
            precondition(window.isMiniaturized)
            _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
            try await Task.sleep(for: .seconds(1))
            check("Restaurar")
            window.performClose(nil)
            precondition(!window.isVisible)
            delegate.showPanel()
            try await Task.sleep(for: .seconds(1))
            check("Mostrar controles")
            precondition(id == window.windowNumber)
            print("OK")
            app.terminate(nil)
        }
        withExtendedLifetime(delegate) { app.run() }
    }
}
