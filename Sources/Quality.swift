import AVFoundation

enum VideoQuality: String, CaseIterable {
    case small = "720p · 15 fps"
    case hd = "1080p · 30 fps"
    case ultra = "Hasta 4K · 30 fps"

    var fps: Int32 { self == .small ? 15 : 30 }
    func dimensions(_ size: CGSize, density: CGFloat) -> (Int, Int) {
        let height: CGFloat = self == .small ? 720 : self == .hd ? 1080 : 2160
        let scale = min(density, height * 16 / 9 / max(size.width, size.height), height / min(size.width, size.height))
        return (Int(size.width * scale / 2) * 2, Int(size.height * scale / 2) * 2)
    }
}

enum AudioQuality: String, CaseIterable {
    case voice = "Voz · 64 kb/s"
    case normal = "Estéreo · 128 kb/s"
    case high = "Estéreo · 192 kb/s"

    var channels: Int { self == .voice ? 1 : 2 }
    var bitrate: Int { self == .voice ? 64000 : self == .normal ? 128000 : 192000 }

    func encode(_ mix: AVComposition, to url: URL) async throws {
        let tracks = try await mix.loadTracks(withMediaType: .audio)
        let reader = try AVAssetReader(asset: mix)
        let format: [String:Any] = [AVSampleRateKey:48000, AVNumberOfChannelsKey:channels]
        let pcm = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: format.merging([
            AVFormatIDKey:kAudioFormatLinearPCM, AVLinearPCMBitDepthKey:16, AVLinearPCMIsFloatKey:false,
            AVLinearPCMIsBigEndianKey:false, AVLinearPCMIsNonInterleaved:false
        ]) { _, b in b })
        let writer = try AVAssetWriter(outputURL: url, fileType: .m4a)
        let aac = AVAssetWriterInput(mediaType: .audio, outputSettings: format.merging([
            AVFormatIDKey:kAudioFormatMPEG4AAC, AVEncoderBitRateKey:bitrate
        ]) { _, b in b })
        guard reader.canAdd(pcm), writer.canAdd(aac) else { throw Message("Formato de audio no disponible.") }
        reader.add(pcm)
        writer.add(aac)
        guard writer.startWriting(), reader.startReading() else {
            throw writer.error ?? reader.error ?? Message("No se pudo iniciar el audio.")
        }
        writer.startSession(atSourceTime: .zero)
        while reader.status == .reading {
            guard writer.status == .writing else { throw writer.error ?? Message("Error de escritura de audio.") }
            if !aac.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(3))
                continue
            }
            let more = try autoreleasepool {
                guard let sample = pcm.copyNextSampleBuffer() else { return false }
                guard aac.append(sample) else { throw writer.error ?? Message("Error al guardar el audio.") }
                return true
            }
            if !more { break }
        }
        guard reader.status == .completed else { throw reader.error ?? Message("Audio incompleto.") }
        aac.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Message("No se pudo cerrar el M4A.") }
    }
}
