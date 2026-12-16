import CoreImage
import Vision

@main struct BlurTest {
    static func main() { do { try run() } catch { print(error); exit(1) } }
    static func run() throws {
        let bounds = CGRect(x: 0, y: 0, width: 320, height: 320)
        let white = CIImage(color: .white)
        let black = CIImage(color: .black)
        let source = white.cropped(to: CGRect(x: 160, y: 0, width: 160, height: 320))
            .composited(over: black).cropped(to: bounds)
        let mask = white.cropped(to: CGRect(x: 0, y: 0, width: 160, height: 80))
            .composited(over: black).cropped(to: CGRect(x: 0, y: 0, width: 160, height: 160))
        let context = CIContext(options: [.useSoftwareRenderer: true])
        func value(_ image: CIImage, y: Int) -> Int {
            var bytes = [UInt8](repeating: 0, count: 4)
            context.render(image, toBitmap: &bytes, rowBytes: 4, bounds: CGRect(x: 155, y: y, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            return Int(bytes[0])
        }
        let result = BackgroundBlur.composite(source, mask: mask, amount: 1)
        let fallback = BackgroundBlur.composite(source, mask: nil, amount: 1)
        let mild = BackgroundBlur.composite(source, mask: mask, amount: 0.15)
        print(value(result,y: 80), value(mild,y: 240), value(result,y: 240), value(fallback,y: 80))
        guard value(result,y: 80) < 5, value(result,y: 240) > 50,
              value(mild,y: 240) < value(result,y: 240), value(fallback,y: 80) > 50 else { throw Message("Error de composición") }
        print("Blur OK")
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try VNImageRequestHandler(ciImage: source, options: [:]).perform([request])
        guard request.results?.first != nil else { throw Message("Sin máscara") }
        print("Vision OK")
    }
}
