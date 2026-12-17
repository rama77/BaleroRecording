import Foundation

struct RecordingFiles {
    let source: URL
    let files: [URL]
    private let folder: URL
    private let stem: String

    init(_ url: URL) throws {
        source = url
        folder = url.deletingLastPathComponent()
        stem = url.deletingPathExtension().lastPathComponent
        let prefix = stem + "."
        let entries = try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.isRegularFileKey,.isSymbolicLinkKey])
        let siblings = try entries.filter { file in
            let name = file.lastPathComponent
            guard name.hasPrefix(prefix) else { return false }
            let values = try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
            guard values.isRegularFile == true && values.isSymbolicLink != true else { return false }
            let suffix = String(name.dropFirst(prefix.count))
            return name == url.lastPathComponent || (url.pathExtension == "mp4" && suffix == "m4a")
                || ["marcas.txt","html","transcripcion.txt"].contains(suffix)
                || suffix.range(of:#"^(parcial\.)?([0-9]+\.)?txt$"#,options:.regularExpression) != nil
                || suffix.range(of:#"^Captura [0-9]+ · [0-9]+-[0-9]+-[0-9]+\.png$"#,options:.regularExpression) != nil
        }
        guard siblings.contains(where:{ $0.lastPathComponent == url.lastPathComponent }) else { throw Message("No se encontró la grabación. Actualizá la lista.") }
        files = [url] + siblings.filter { $0.lastPathComponent != url.lastPathComponent }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func rename(_ proposed: String) throws -> URL {
        let name = proposed.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !name.isEmpty, !name.hasPrefix("."), !name.contains("/"), !name.contains(":"),
              !name.contains(where:{ $0.isNewline }), !name.hasPrefix("Pista-"),
              !name.contains(".parte-"), !name.hasSuffix(".mix") else { throw Message("Elegí un nombre válido, sin barras ni dos puntos.") }
        if name == stem { return source }
        let base = folder.appendingPathComponent(name)
        let targets = files.map { base.appendingPathExtension(String($0.lastPathComponent.dropFirst(stem.count + 1))) }
        let manager = FileManager.default
        let reserved = ["mp4","m4a","txt","marcas.txt","html"].map { base.appendingPathExtension($0) }
        guard !(reserved + targets).contains(where:{manager.fileExists(atPath:$0.path)}) else {
            throw Message("Ya existe un archivo con ese nombre.")
        }
        var moved = [(URL,URL)]()
        do {
            for (file,target) in zip(files,targets) {
                try manager.moveItem(at:file,to:target)
                moved.append((file,target))
            }
            if let index = targets.first(where:{ $0.pathExtension == "html" }) {
                let html = try String(contentsOf:index,encoding:.utf8)
                if html.contains("Balero · Marcadores") {
                    let old = Self.mediaReference(source)
                    let new = Self.mediaReference(targets[0])
                    let updated = html.replacingOccurrences(of:"src=\"\(source.lastPathComponent)\"",with:"src=\"\(new)\"")
                        .replacingOccurrences(of:"src=\"\(old)\"",with:"src=\"\(new)\"")
                    try updated.write(to:index,atomically:true,encoding:.utf8)
                }
            }
            return targets[0]
        } catch {
            for (from,to) in moved.reversed() { try? manager.moveItem(at:to,to:from) }
            throw error
        }
    }
    private static func mediaReference(_ file: URL) -> String {
        file.lastPathComponent.addingPercentEncoding(withAllowedCharacters:.alphanumerics.union(CharacterSet(charactersIn:"-._"))) ?? ""
    }
    func trash() throws {
        try moveToTrash { file in
            var target: NSURL?
            try FileManager.default.trashItem(at:file,resultingItemURL:&target)
            return target as URL?
        }
    }
    func moveToTrash(using move: (URL) throws -> URL?) throws {
        var moved = [(URL,URL)]()
        do {
            for file in files.reversed() {
                if let target = try move(file) { moved.append((file,target)) }
            }
        } catch {
            for (file,target) in moved.reversed() { try? FileManager.default.moveItem(at:target,to:file) }
            throw error
        }
    }
}
