import SwiftUI

@MainActor final class DisplayLabels {
    private var windows: [NSPanel] = []
    private var timeout: Task<Void, Never>?

    func hide() {
        timeout?.cancel()
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
    }

    func show(_ screens: [NSScreen], selected: CGDirectDisplayID) {
        hide()
        for (index, screen) in screens.enumerated() {
            let panel = floatingPanel()
            panel.ignoresMouseEvents = true
            panel.level = .popUpMenu
            panel.title = "Pantalla \(index + 1)"
            let active = screen.id == selected
            let badge = VStack(spacing: 6) {
                Text("\(index + 1)").font(.system(size: 110, weight: .bold, design: .rounded))
                Text(screen.localizedName).font(.title3.bold()).lineLimit(1)
                Text(active ? "Seleccionada" : "Pantalla disponible").font(.body)
                    .foregroundStyle(active ? Color.mint : Color.secondary)
            }.frame(width: 290, height: 222)
                .background(Color(white: 0.09).opacity(0.96), in: RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(active ? Color.mint : .white.opacity(0.25), lineWidth: 3))
                .environment(\.colorScheme, .dark)
            panel.contentView = NSHostingView(rootView: badge)
            let area = screen.visibleFrame
            panel.setFrame(NSRect(x: area.midX-145, y: area.midY-111, width: 290, height: 222), display: true)
            panel.orderFrontRegardless()
            windows.append(panel)
        }
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            self?.hide()
        }
    }
}

extension Recorder {
    func location(_ screen: NSScreen) -> String {
        let frame = screen.frame
        let others = screens.filter { $0.id != screen.id }
        let row = others.filter { $0.frame.minY < frame.maxY && $0.frame.maxY > frame.minY }
        var parts: [String] = []
        if !row.isEmpty {
            let left = row.contains { $0.frame.midX < frame.midX }
            let right = row.contains { $0.frame.midX > frame.midX }
            parts.append(left && right ? "Centro" : left ? "Derecha" : "Izquierda")
        }
        if others.contains(where: { $0.frame.maxY <= frame.minY }) { parts.append("Arriba") }
        if others.contains(where: { $0.frame.minY >= frame.maxY }) { parts.append("Abajo") }
        return parts.isEmpty ? "Principal" : parts.joined(separator: " · ")
    }
}
