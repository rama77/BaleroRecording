import Foundation
import ScreenCaptureKit
import AppKit

extension Recorder {
    func mark() {
        guard phase == .live, let movie else { return }
        let second = elapsed
        do {
            try moments.add("Marca \(moments.entries.count+1)", second: second, movie: movie)
            note = "Marcador guardado · " + clockText(second)
        } catch { note = error.localizedDescription }
    }

    func snapshot() {
        guard phase == .live, let movie, let currentFilter, !takingShot else { return }
        takingShot = true
        let second = elapsed
        let suffix = clockText(second).replacingOccurrences(of: ":", with: "-")
        let name = "Captura \(moments.entries.count+1) · \(suffix)"
        let url = movie.deletingPathExtension().appendingPathExtension(name + ".png")
        Task {
            defer { takingShot = false }
            do {
                let config = SCStreamConfiguration()
                config.width = Int(currentFilter.contentRect.width * CGFloat(currentFilter.pointPixelScale))
                config.height = Int(currentFilter.contentRect.height * CGFloat(currentFilter.pointPixelScale))
                config.showsCursor = true
                let image = try await SCScreenshotManager.captureImage(contentFilter: currentFilter, configuration: config)
                try await Task.detached {
                    guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { throw Message("No se pudo crear el PNG.") }
                    try data.write(to: url, options: .withoutOverwriting)
                }.value
                guard self.movie == movie else { return }
                try moments.add(name, second: second, movie: movie)
                if phase == .live { note = "PNG y marcador · " + clockText(second) }
            } catch { note = error.localizedDescription }
        }
    }
}
