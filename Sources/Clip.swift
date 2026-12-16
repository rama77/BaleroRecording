import AppKit
import AVFoundation
@preconcurrency import CoreImage

enum Clip {
    static func timestamp(_ value: String) -> Double? {
        let fields = value.replacingOccurrences(of: ",", with: ".").split(separator:":")
        guard fields.count == 3, let hours = Double(fields[0]), let minutes = Double(fields[1]),
              let seconds = Double(fields[2]) else { return nil }
        let result = hours*3600 + minutes*60 + seconds
        return result.isFinite && result >= 0 ? result : nil
    }

    static func caption(_ text: String, on asset: AVAsset, top: Bool) async throws -> AVVideoComposition? {
        guard !text.isEmpty else { return nil }
        let attributes: [NSAttributedString.Key:Any] = [.font:NSFont.boldSystemFont(ofSize:60), .foregroundColor:NSColor.white]
        let label = NSAttributedString(string:text,attributes:attributes)
        let size = label.size()
        let w = Int(ceil(size.width))+60, h = Int(ceil(size.height))+28
        guard let image = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,
            samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
            let context = NSGraphicsContext(bitmapImageRep:image) else { throw Message("No se pudo dibujar el texto.") }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor.black.withAlphaComponent(0.8).setFill()
        NSBezierPath(roundedRect:CGRect(x:0,y:0,width:w,height:h),xRadius:18,yRadius:18).fill()
        label.draw(at:CGPoint(x:30,y:14))
        NSGraphicsContext.restoreGraphicsState()
        guard let cg = image.cgImage else { throw Message("No se pudo preparar el texto.") }
        let badge = CIImage(cgImage:cg)
        return try await AVVideoComposition.videoComposition(with:asset) { request in
            let source = request.sourceImage
            let frame = source.extent
            let scale = min(frame.width*0.9/CGFloat(w),frame.height*0.09/CGFloat(h))
            let x = frame.midX - CGFloat(w)*scale/2
            let y = top ? frame.maxY-frame.height*0.06-CGFloat(h)*scale : frame.minY+frame.height*0.06
            let overlay = badge.transformed(by:CGAffineTransform(translationX:x,y:y).scaledBy(x:scale,y:scale))
            request.finish(with:overlay.composited(over:source).cropped(to:frame),context:nil)
        }
    }

    static func export(_ source: URL, to destination: URL, start: Double, end: Double,
                       title: String = "", top: Bool = false, audioOnly: Bool = false) async throws {
        let asset = AVURLAsset(url:source)
        let duration = try await asset.load(.duration).seconds
        guard start >= 0, end <= duration + 0.01, end > start else { throw Message("Revisá el inicio y el final.") }
        guard !FileManager.default.fileExists(atPath:destination.path) else { throw Message("Elegí otro nombre para conservar el archivo existente.") }
        let preset = audioOnly ? AVAssetExportPresetAppleM4A : AVAssetExportPresetHighestQuality
        guard let session = AVAssetExportSession(asset:asset,presetName:preset) else { throw Message("No se pudo preparar la exportación.") }
        session.timeRange = CMTimeRange(start:CMTime(seconds:start,preferredTimescale:600),
                                        end:CMTime(seconds:end,preferredTimescale:600))
        if !audioOnly { session.videoComposition = try await caption(title,on:asset,top:top) }
        let temp = destination.deletingLastPathComponent().appendingPathComponent(".balero-" + UUID().uuidString)
            .appendingPathExtension(audioOnly ? "m4a" : "mp4")
        defer { try? FileManager.default.removeItem(at:temp) }
        try await session.export(to:temp,as:audioOnly ? .m4a : .mp4)
        try FileManager.default.moveItem(at:temp,to:destination)
    }
}
