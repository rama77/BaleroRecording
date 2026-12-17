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
        for suffix in ["mp4","m4a","txt","2.txt","Captura 2 · 01-01-40.png","privado.txt"] {
            try Data("prueba".utf8).write(to:base.appendingPathExtension(suffix))
        }
        let group = try RecordingFiles(movie)
        precondition(group.files.count == 7)
        let renamed = try group.rename("Charla #2")
        let newGroup = try RecordingFiles(renamed)
        precondition(newGroup.files.count == 7)
        precondition(FileManager.default.fileExists(atPath:base.appendingPathExtension("privado.txt").path))
        let newHTML = try String(contentsOf:renamed.deletingPathExtension().appendingPathExtension("html"),encoding:.utf8)
        precondition(newHTML.contains("Charla%20%232.mp4"))
        try Data().write(to:folder.appendingPathComponent("Ocupado.m4a"))
        for name in ["Ocupado","../escape",""] {
            do { _ = try newGroup.rename(name); preconditionFailure("Nombre inválido aceptado") }
            catch is Message {}
        }
        precondition(FileManager.default.fileExists(atPath:renamed.path))
        let bin = folder.appendingPathComponent("papelera")
        try FileManager.default.createDirectory(at:bin,withIntermediateDirectories:true)
        func move(_ file: URL) throws -> URL {
            let target = bin.appendingPathComponent(file.lastPathComponent)
            try FileManager.default.moveItem(at:file,to:target)
            return target
        }
        do {
            try newGroup.moveToTrash { file in
                if file.lastPathComponent == renamed.lastPathComponent { throw Message("Fallo de prueba") }
                return try move(file)
            }
            preconditionFailure("Faltó error")
        } catch is Message {}
        precondition(newGroup.files.allSatisfy { FileManager.default.fileExists(atPath:$0.path) })
        try newGroup.moveToTrash { try move($0) }
        precondition(!FileManager.default.fileExists(atPath:renamed.path))
        precondition(FileManager.default.fileExists(atPath:base.appendingPathExtension("privado.txt").path))
        let screen = CGSize(width: 2560, height: 1440)
        precondition(VideoQuality.small.dimensions(screen, density: 1) == (1280,720))
        precondition(VideoQuality.hd.dimensions(screen, density: 1) == (1920,1080))
        precondition(VideoQuality.ultra.dimensions(screen, density: 1) == (2560,1440))
        print("Índice y resoluciones OK")
    }
}
