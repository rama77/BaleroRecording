import AppKit

@MainActor final class Transcript: ObservableObject {
    @Published var status = ""
    @Published var busy = false
    @Published var result: URL?
    private var work: Task<Void,Never>?
    private var process: Process?
    private let engine: URL
    private let model: URL

    init(bundle: URL = Bundle.main.bundleURL) {
        engine = bundle.appendingPathComponent("Contents/Helpers/whisper-cli")
        model = bundle.appendingPathComponent("Contents/Resources/whisper-small.bin")
    }

    func pick() {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.mpeg4Audio, .wav, .aiff]
        picker.directoryURL = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0].appendingPathComponent("Balero")
        picker.prompt = "Transcribir"
        picker.level = .modalPanel
        picker.begin { [weak self] result in
            if result == .OK, let url = picker.url { self?.start(url) }
        }
    }

    func cancel() {
        work?.cancel()
        if let process, process.isRunning { process.terminate() }
    }

    private func run(_ executable: URL, _ arguments: [String], in dir: URL, output: URL? = nil) async throws {
        try Task.checkCancellation()
        let child = Process()
        child.executableURL = executable
        child.arguments = arguments
        child.currentDirectoryURL = dir
        let log = dir.appendingPathComponent(UUID().uuidString)
        try Data().write(to: log)
        let errors = try FileHandle(forWritingTo: log)
        defer { try? errors.close() }
        child.standardError = errors
        let writer = try output.map { try FileHandle(forWritingTo: $0) }
        defer { try? writer?.close() }
        child.standardOutput = writer ?? FileHandle.nullDevice
        child.standardInput = FileHandle.nullDevice
        process = child
        defer { process = nil }
        try child.run()
        while child.isRunning {
            if Task.isCancelled {
                child.terminate()
                child.waitUntilExit()
                throw CancellationError()
            }
            if output != nil, let text = try? String(contentsOf: log, encoding: .utf8),
               let line = text.split(separator: "\n").last(where: { $0.contains("progress =") }),
               let percent = line.split(separator: " ").last {
                status = "Transcribiendo en español · \(percent)"
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
        try Task.checkCancellation()
        guard child.terminationStatus == 0 else {
            let action = output == nil ? "convertir el audio" : "ejecutar Whisper"
            throw Message("No se pudo \(action) (código \(child.terminationStatus)). El original sigue intacto.")
        }
    }

    func start(_ url: URL) {
        guard !busy else { return }
        result = nil
        busy = true
        status = "Preparando audio…"
        work = Task {
            defer { busy = false; work = nil }
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let raw = dir.appendingPathComponent("transcript.txt")
            defer { try? FileManager.default.removeItem(at: dir) }
            do {
                guard FileManager.default.isExecutableFile(atPath: engine.path),
                      FileManager.default.isReadableFile(atPath: model.path) else {
                    throw Message("Falta Whisper o su modelo en Balero.app. Reinstalá la app completa.")
                }
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                let wav = dir.appendingPathComponent("audio.wav")
                try await run(URL(fileURLWithPath: "/usr/bin/afconvert"), ["-f","WAVE","-d","LEI16@16000","-c","1",url.path,wav.path], in: dir)
                status = "Transcribiendo en español…"
                try Data().write(to: raw)
                try await run(engine, ["-m",model.path,"-l","es","-bs","1","-bo","1","-pp","-f",wav.path], in: dir, output: raw)
                result = try Self.save(raw, nextTo: url)
                status = "Transcripción lista · TXT"
            } catch is CancellationError {
                result = try? Self.save(raw, nextTo: url, partial: true)
                status = result == nil ? "Transcripción cancelada." : "Cancelada · TXT parcial guardado."
            } catch { status = error.localizedDescription }
        }
    }

    static func save(_ raw: URL, nextTo source: URL, partial: Bool = false) throws -> URL {
        let text = try String(contentsOf: raw, encoding: .utf8)
        let segments = text.split(separator: "\n").filter { $0.hasPrefix("[") && $0.contains(" --> ") }
        guard segments.contains(where: { $0.split(separator: "]",maxSplits: 1).last?.contains(where: { $0.isLetter }) == true }) else {
            throw Message("Whisper terminó sin reconocer palabras. Revisá si se escucha la voz en el audio.")
        }
        let data = Data((segments.joined(separator: "\n") + "\n").utf8)
        let base = source.deletingPathExtension()
        var index = 1
        while true {
            let suffix = (partial ? "parcial." : "") + (index == 1 ? "" : "\(index).") + "txt"
            let output = base.appendingPathExtension(suffix)
            do {
                try data.write(to: output, options: .withoutOverwriting)
                return output
            } catch CocoaError.fileWriteFileExists { index += 1 }
        }
    }
}
