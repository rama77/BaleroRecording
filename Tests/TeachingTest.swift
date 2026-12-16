import AVFoundation

@main struct TeachingTest {
    static func main() throws {
        let screen = CGRect(x: -2560, y: 982, width: 2560, height: 1440)
        let center = CGRect(x: 640, y: 360, width: 1280, height: 720)
        precondition(ZoomArea.crop(screen: screen, cursor: .zero) == center)
        precondition(ZoomArea.crop(screen: screen, cursor: CGPoint(x: -2500,y: 2400)).origin == .zero)
        precondition(ZoomArea.crop(screen: screen, cursor: CGPoint(x: -1,y: 983)).origin == CGPoint(x: 1280,y: 720))
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 480)!
        buffer.frameLength = 480
        for volume: Float in [0, 0.1, 1] {
            for frame in 0..<480 { buffer.floatChannelData![0][frame] = volume }
            var sample: CMSampleBuffer?
            var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 48000), presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
            precondition(CMSampleBufferCreate(allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil, formatDescription: format.formatDescription, sampleCount: 480, sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 0, sampleSizeArray: nil, sampleBufferOut: &sample) == noErr)
            precondition(CMSampleBufferSetDataBufferFromAudioBufferList(sample!, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, bufferList: buffer.audioBufferList) == noErr)
            let value = LevelMeter.level(sample!)
            precondition(volume == 0 ? value == 0 : volume == 1 ? value == 1 : (0.6...0.7).contains(value))
        }
        print("Zoom y medidor OK")
    }
}
