import AVFoundation

struct Message: LocalizedError {
    let text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
}

enum Media {
    static func finish(_ movie: URL, quality: AudioQuality = .normal, additional: [URL] = [], sound: Bool = true) async throws {
        guard sound || !additional.isEmpty else { return }
        let assets = ([movie] + additional).map { AVURLAsset(url: $0) }
        let combined = AVMutableComposition()
        let mix = AVMutableComposition()
        guard let video = combined.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw Message("No se pudo preparar el video.")
        }
        var channels = [AVMutableCompositionTrack]()
        var position = CMTime.zero
        for asset in assets {
            guard let visual = try await asset.loadTracks(withMediaType: .video).first else {
                throw Message("Hay un fragmento sin video. Se conservan los originales.")
            }
            let range = try await visual.load(.timeRange)
            let duration = try await asset.load(.duration)
            if position == .zero { video.preferredTransform = try await visual.load(.preferredTransform) }
            try video.insertTimeRange(range, of: visual, at: position + range.start)
            if sound {
                let tracks = try await asset.loadTracks(withMediaType: .audio)
                guard !tracks.isEmpty else { throw Message("Hay un fragmento sin audio. Se conservan los originales.") }
                for (index, track) in tracks.enumerated() {
                    if index == channels.count {
                        guard let channel = mix.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw Message("No se pudo agregar el audio.") }
                        channels.append(channel)
                    }
                    let span = try await track.load(.timeRange)
                    if span.duration > .zero {
                        try channels[index].insertTimeRange(span, of: track, at: position + span.start)
                    }
                }
            }
            position = position + duration
        }
        if sound {
            let audio = movie.deletingPathExtension().appendingPathExtension("m4a")
            try await quality.encode(mix, to: audio)
            let soundtrack = AVURLAsset(url: audio)
            guard let track = try await soundtrack.loadTracks(withMediaType: .audio).first,
                  let dest = combined.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw Message("No se pudo unir el video y el audio.") }
            let range = try await track.load(.timeRange)
            try dest.insertTimeRange(range, of: track, at: range.start)
        }
        let temp = movie.deletingPathExtension().appendingPathExtension("mix.mp4")
        guard let mux = AVAssetExportSession(asset: combined, presetName: AVAssetExportPresetPassthrough) else { throw Message("No se pudo preparar la mezcla.") }
        try await mux.export(to: temp, as: .mp4)
        let check = AVURLAsset(url: temp)
        let duration = try await check.load(.duration)
        guard abs(duration.seconds - position.seconds) < 0.5,
              !(try await check.loadTracks(withMediaType: .video)).isEmpty else { throw Message("Unión incompleta. Se conservan los fragmentos.") }
        _ = try FileManager.default.replaceItemAt(movie, withItemAt: temp)
        for part in additional { try? FileManager.default.removeItem(at: part) }
    }
}
