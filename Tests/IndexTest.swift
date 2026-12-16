import Foundation

@main struct IndexTest {
    static func main() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let base = folder.appendingPathComponent("Balero 2026-12-16 11.22.33.123")
        let movie = base.appendingPathExtension("mp4")
        var marks = Moments()
        try marks.add("Marca 1", second: 10, movie: movie)
        try marks.add("Captura 2", second: 3700, movie: movie)
        let text = try String(contentsOf: base.appendingPathExtension("marcas.txt"), encoding: .utf8)
        let html = try String(contentsOf: base.appendingPathExtension("html"), encoding: .utf8)
        precondition(text.contains("00:00:10") && text.contains("01:01:40"))
        precondition(html.contains("jump(3700)") && html.contains("jump(10)") && html.contains(movie.lastPathComponent))
        let screen = CGSize(width: 2560, height: 1440)
        precondition(VideoQuality.small.dimensions(screen, density: 1) == (1280,720))
        precondition(VideoQuality.hd.dimensions(screen, density: 1) == (1920,1080))
        precondition(VideoQuality.ultra.dimensions(screen, density: 1) == (2560,1440))
        print("Índice y resoluciones OK")
    }
}
