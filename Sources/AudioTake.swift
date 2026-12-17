import AVFoundation
import ScreenCaptureKit

// One real-time AAC file per source. Both ScreenCaptureKit outputs use the host clock.
final class AudioTake: NSObject, SCStreamOutput, AVCaptureAudioDataOutputSampleBufferDelegate {
    struct Track {
        let url: URL
        let first: CMTime
    }
    private final class Sink {
        let writer: AVAssetWriter
        let input: AVAssetWriterInput
        var first: CMTime?
        init(folder: URL, quality: AudioQuality) throws {
            let url = folder.appendingPathComponent("Pista-" + UUID().uuidString + ".m4a")
            writer = try AVAssetWriter(outputURL:url,fileType:.m4a)
            input = AVAssetWriterInput(mediaType:.audio,outputSettings:[
                AVFormatIDKey:kAudioFormatMPEG4AAC, AVSampleRateKey:48000,
                AVNumberOfChannelsKey:quality.channels, AVEncoderBitRateKey:quality.bitrate])
            input.expectsMediaDataInRealTime = true
            guard writer.canAdd(input) else { throw Message("No se pudo preparar la pista de audio.") }
            writer.add(input)
        }
        func append(_ sample: CMSampleBuffer) throws {
            if first == nil {
                guard writer.startWriting() else { throw writer.error ?? Message("No se pudo iniciar el audio.") }
                first = sample.presentationTimeStamp
                writer.startSession(atSourceTime:sample.presentationTimeStamp)
            }
            guard writer.status == .writing, input.isReadyForMoreMediaData, input.append(sample) else {
                throw writer.error ?? Message("Se interrumpió la escritura del audio.")
            }
        }
    }
    let queue = DispatchQueue(label:"balero.audio.samples")
    private var sinks = [Bool:Sink]()
    private var last = [Bool:Double]()
    private var capture: AVCaptureSession?
    private var closed = false
    var level: ((Bool,Double) -> Void)?
    var failure: ((String) -> Void)?
    var bytes: Int64 {
        sinks.values.reduce(0) { total,sink in
            total + Int64((try? sink.writer.outputURL.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0)
        }
    }
    init(folder: URL, quality: AudioQuality, microphone: Bool, system: Bool) throws {
        guard microphone || system else { throw Message("Elegí un micrófono o activá el audio del sistema.") }
        if microphone { sinks[true] = try Sink(folder:folder,quality:quality) }
        if system { sinks[false] = try Sink(folder:folder,quality:quality) }
    }
    func startMic(id: String) async throws {
        guard let device = AVCaptureDevice(uniqueID:id) else { throw Message("Elegí un micrófono conectado.") }
        let session = AVCaptureSession()
        let input = try AVCaptureDeviceInput(device:device)
        let output = AVCaptureAudioDataOutput()
        output.setSampleBufferDelegate(self,queue:queue)
        guard session.canAddInput(input) else { throw Message("Micrófono no disponible.") }
        session.addInput(input)
        guard session.canAddOutput(output) else { throw Message("No se pudo iniciar el micrófono.") }
        session.addOutput(output)
        capture = session
        session.startRunning()
        guard session.isRunning else { throw Message("No se pudo iniciar el micrófono.") }
    }
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        receive(sampleBuffer,mic:true)
    }
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .microphone || type == .audio else { return }
        receive(sampleBuffer,mic:type == .microphone)
    }
    func receive(_ sample: CMSampleBuffer, mic: Bool) {
        guard !closed, sample.isValid, sample.dataReadiness == .ready, sample.numSamples > 0,
              sample.presentationTimeStamp.isNumeric, let sink = sinks[mic] else { return }
        do { try sink.append(sample) }
        catch { closed = true; failure?(error.localizedDescription); return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - (last[mic] ?? 0) > 0.08 {
            last[mic] = now
            level?(mic,LevelMeter.level(sample))
        }
    }
    func finish() async throws -> [Track] {
        capture?.stopRunning()
        queue.sync { closed = true }
        var tracks = [Track]()
        for sink in sinks.values {
            guard let first = sink.first else { continue }
            if sink.writer.status == .writing {
                sink.input.markAsFinished()
                await sink.writer.finishWriting()
            }
            if sink.writer.status == .completed { tracks.append(Track(url:sink.writer.outputURL,first:first)) }
        }
        guard !tracks.isEmpty else { throw Message("No se recibió audio. Revisá la entrada y los permisos.") }
        return tracks
    }
    static func save(_ segments: [[Track]], to url: URL, quality: AudioQuality) async throws {
        let files = segments.flatMap { $0 }
        guard !files.isEmpty else { throw Message("No hay audio para guardar.") }
        let manager = FileManager.default
        if files.count == 1 {
            try manager.moveItem(at:files[0].url,to:url)
            return
        }
        let mix = AVMutableComposition()
        var channels = [AVMutableCompositionTrack]()
        var position = CMTime.zero
        for segment in segments {
            guard let origin = segment.map(\.first).min() else { continue }
            var length = CMTime.zero
            for (i,source) in segment.enumerated() {
                let asset = AVURLAsset(url:source.url)
                guard let audio = try await asset.loadTracks(withMediaType:.audio).first else { throw Message("Falta una pista de audio.") }
                if i == channels.count {
                    guard let dest = mix.addMutableTrack(withMediaType:.audio,preferredTrackID:kCMPersistentTrackID_Invalid) else { throw Message("No se pudo mezclar el audio.") }
                    channels.append(dest)
                }
                let offset = source.first - origin
                let range = try await audio.load(.timeRange)
                try channels[i].insertTimeRange(range,of:audio,at:position + offset)
                length = max(length,offset + range.duration)
            }
            position = position + length
        }
        let temp = url.deletingLastPathComponent().appendingPathComponent("." + UUID().uuidString + ".m4a")
        defer { try? manager.removeItem(at:temp) }
        try await quality.encode(mix,to:temp)
        try manager.moveItem(at:temp,to:url)
        for file in files { try? manager.removeItem(at:file.url) }
    }
}
