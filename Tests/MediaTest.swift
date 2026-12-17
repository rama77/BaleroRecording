import AVFoundation

@main struct MediaTest {
    static func main() async { do { try await run() } catch { print("Error",error); exit(1) } }
    static func run() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let video = dir.appendingPathComponent("video.mp4")
        let writer = try AVAssetWriter(outputURL: video, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:320,AVVideoHeightKey:240])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input,sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error! }
        writer.startSession(atSourceTime: .zero)
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
        CVPixelBufferLockBaseAddress(buffer!, [])
        memset(CVPixelBufferGetBaseAddress(buffer!)!, 0, CVPixelBufferGetDataSize(buffer!))
        CVPixelBufferUnlockBaseAddress(buffer!, [])
        for i in 0..<5 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(10)) }
            precondition(adaptor.append(buffer!, withPresentationTime: CMTime(value: Int64(i), timescale: 5)))
        }
        writer.endSession(atSourceTime: CMTime(value: 1, timescale: 1))
        input.markAsFinished()
        await writer.finishWriting()
        print("writer",writer.status.rawValue,writer.error as Any)
        let composition = AVMutableComposition()
        let range = CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1))
        try await composition.insertTimeRange(range, of: AVURLAsset(url: video), at: .zero)
        for n in 1...2 {
            print("Tone", n)
            let tone = dir.appendingPathComponent("tone\(n).caf")
            do {
                let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
                let file = try AVAudioFile(forWriting: tone, settings: format.settings)
                let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100)!
                pcm.frameLength = 44100
                for i in 0..<44100 { pcm.floatChannelData![0][i] = 0.2 * sin(Float(i*n)*0.06269) }
                try file.write(from: pcm)
            }
            let toneAsset = AVURLAsset(url: tone)
            if n == 1 {
                for sources in [[true], [false], [true,false]] {
                    var segments = [[AudioTake.Track]]()
                    let quality: AudioQuality = sources.count == 2 ? .voice : .normal
                    for _ in 0..<sources.count {
                        let take = try AudioTake(folder:dir,quality:quality,microphone:sources.contains(true),system:sources.contains(false))
                        let reader = try AVAssetReader(asset:toneAsset)
                        let audio = try await toneAsset.loadTracks(withMediaType:.audio)[0]
                        let out = AVAssetReaderTrackOutput(track:audio,outputSettings:[AVFormatIDKey:kAudioFormatLinearPCM, AVLinearPCMIsFloatKey:true,AVLinearPCMBitDepthKey:32])
                        reader.add(out)
                        precondition(reader.startReading())
                        while let sample = out.copyNextSampleBuffer() {
                            for mic in sources { take.receive(sample,mic:mic) }
                            try await Task.sleep(for:.milliseconds(20))
                        }
                        let tracks = try await take.finish()
                        precondition(tracks.count == sources.count)
                        segments.append(tracks)
                    }
                    let url = dir.appendingPathComponent(UUID().uuidString + ".m4a")
                    try await AudioTake.save(segments,to:url,quality:quality)
                    let result = AVURLAsset(url:url)
                    let tracks = try await result.load(.tracks)
                    let duration = try await result.load(.duration).seconds
                    precondition(tracks.count == 1 && tracks[0].mediaType == .audio && abs(duration - Double(sources.count)) < 0.12)
                    print("M4A OK",sources,duration)
                }
            }
            let track = try await toneAsset.loadTracks(withMediaType: .audio)[0]
            try withExtendedLifetime(toneAsset) { try composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!.insertTimeRange(range, of: track, at: .zero) }
            let url = dir.appendingPathComponent("test\(n).mp4")
            let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality)!
            print("Exporting")
            try await session.export(to: url, as: .mp4)
            print("Input tracks", try await AVURLAsset(url: url).loadTracks(withMediaType: .audio).count)
            let quality: AudioQuality = n == 1 ? .voice : .high
            var extra = [URL]()
            if n == 2 {
                let part = dir.appendingPathComponent("resume.mp4")
                try FileManager.default.copyItem(at: url, to: part)
                extra.append(part)
            }
            try await Media.finish(url, quality: quality, additional: extra)
            if n == 2 {
                for audioOnly in [false,true] {
                    let target = dir.appendingPathComponent(audioOnly ? "cut.m4a" : "cut.mp4")
                    try await Clip.export(url,to:target,start:0.4,end:1.6,titles:[VideoText(text:"Prueba de edición",start:0.7,end:1.3)],audioOnly:audioOnly)
                    let clip = AVURLAsset(url:target)
                    let length = try await clip.load(.duration).seconds
                    let sound = try await clip.loadTracks(withMediaType:.audio)
                    let image = try await clip.loadTracks(withMediaType:.video)
                    if !audioOnly {
                        let frames = AVAssetImageGenerator(asset:clip)
                        frames.requestedTimeToleranceBefore = .zero
                        frames.requestedTimeToleranceAfter = .zero
                        var lit = [Bool]()
                        for t in [0.05,0.55,1.1] {
                            let frame = try await frames.image(at:CMTime(seconds:t,preferredTimescale:600)).image
                            let ctx = CGContext(data:nil,width:320,height:240,bitsPerComponent:8,bytesPerRow:320,
                                                space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0)!
                            ctx.draw(frame,in:CGRect(x:0,y:0,width:320,height:240))
                            let bytes = UnsafeBufferPointer(start:ctx.data!.assumingMemoryBound(to:UInt8.self),count:320*240)
                            lit.append(bytes.filter { $0 > 110 }.count > 30)
                        }
                        print("Texto antes, durante y después",lit)
                        precondition(lit == [false,true,false])
                    }
                    precondition(abs(length-1.2) < 0.12 && !sound.isEmpty && image.isEmpty == audioOnly)
                }
                let montage = dir.appendingPathComponent("montage.mp4")
                try await Clip.join(url,to:montage,cuts:[ClipRange(start:1.2,end:1.8),ClipRange(start:0.1,end:0.5)],
                                    titles:[VideoText(text:"Uno",start:1.2,end:1.7),VideoText(text:"Dos",start:0,end:0.5)])
                let combined = AVURLAsset(url:montage)
                let length = try await combined.load(.duration).seconds
                let tracks = try await combined.loadTracks(withMediaType:.audio)
                precondition(abs(length-1) < 0.1 && !tracks.isEmpty)
                print("Montaje con audio OK")
                precondition(Clip.timestamp("01:02:03,500") == 3723.5)
                print("Edición MP4 y M4A OK")
            }
            for path in [url,url.deletingPathExtension().appendingPathExtension("m4a")] {
                let asset = AVURLAsset(url: path)
                let audio = try await asset.loadTracks(withMediaType: .audio)
                let formats = try await audio[0].load(.formatDescriptions)
                let channels = formats[0].audioStreamBasicDescription!.mChannelsPerFrame
                precondition(channels == quality.channels)
                let visual = try await asset.loadTracks(withMediaType: .video)
                let duration = try await asset.load(.duration)
                precondition(audio.count == 1 && visual.count == (path == url ? 1 : 0) && abs(duration.seconds-Double(n)) < 0.1)
            }
        }
        print("Media OK")
    }
}
