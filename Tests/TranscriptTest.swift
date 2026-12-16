import Foundation

@main struct TranscriptTest {
    @MainActor static func main() async throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let sample = dir.appendingPathComponent("Prueba de sesión.aiff")
        try FileManager.default.copyItem(at: root.appendingPathComponent(".build/speech/sample.aiff"), to: sample)
        let existing = sample.deletingPathExtension().appendingPathExtension("txt")
        try Data("Original".utf8).write(to: existing)
        let transcript = Transcript(bundle: root.appendingPathComponent("Balero.app"))
        transcript.start(sample)
        while transcript.busy { try await Task.sleep(for: .milliseconds(100)) }
        guard let output = transcript.result else { throw Message(transcript.status) }
        let text = try String(contentsOf: output, encoding: .utf8)
        let original = try String(contentsOf: existing, encoding: .utf8)
        guard original == "Original", text.contains("español"), text.contains("-->") else { throw Message("Error de transcripción") }
        print("OK",output.lastPathComponent,text)
    }
}
