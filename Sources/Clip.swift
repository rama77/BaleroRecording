import AppKit
import AVFoundation
@preconcurrency import CoreImage

struct VideoText: Identifiable, Equatable, Sendable {
    let id = UUID()
    var text: String
    var start: Double
    var end: Double
    var x = 0.5
    var y = 0.92
    var size = 6.0
    var color = "Blanco"
    var background = true
}

struct ClipRange: Identifiable, Equatable {
    let id = UUID()
    var start: Double
    var end: Double
}

enum Clip {
    static func timestamp(_ value: String) -> Double? {
        let fields = value.replacingOccurrences(of: ",", with: ".").split(separator:":")
        guard fields.count == 3, let hours = Double(fields[0]), let minutes = Double(fields[1]),
              let seconds = Double(fields[2]) else { return nil }
        let result = hours*3600 + minutes*60 + seconds
        return result.isFinite && result >= 0 ? result : nil
    }

    private static func badge(_ title: VideoText) throws -> CIImage {
        let color: NSColor
        switch title.color {
        case "Amarillo": color = .systemYellow
        case "Menta": color = .systemMint
        case "Coral": color = .systemOrange
        default: color = .white
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black
        shadow.shadowBlurRadius = 7
        shadow.shadowOffset = CGSize(width:0,height:-2)
        let attributes: [NSAttributedString.Key:Any] = [
            .font:NSFont.boldSystemFont(ofSize:64), .foregroundColor:color,
            .paragraphStyle:paragraph, .shadow:shadow
        ]
        let label = NSAttributedString(string:title.text, attributes:attributes)
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin,.usesFontLeading]
        let bounds = label.boundingRect(with:CGSize(width:1500,height:10000),options:options)
        let w = Int(ceil(bounds.width))+64, h = Int(ceil(bounds.height))+36
        guard let image = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,
            samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
            let context = NSGraphicsContext(bitmapImageRep:image) else { throw Message("No se pudo dibujar el texto.") }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        if title.background {
            NSColor.black.withAlphaComponent(0.78).setFill()
            NSBezierPath(roundedRect:CGRect(x:0,y:0,width:w,height:h),xRadius:18,yRadius:18).fill()
        }
        label.draw(with:CGRect(x:28,y:16,width:w-56,height:h-32),options:options)
        NSGraphicsContext.restoreGraphicsState()
        guard let cg = image.cgImage else { throw Message("No se pudo preparar el texto.") }
        return CIImage(cgImage:cg)
    }

    static func composition(_ titles: [VideoText], on asset: AVAsset) async throws -> AVVideoComposition? {
        let layers = try titles.filter { !$0.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
            .map { ($0, try badge($0)) }
        guard !layers.isEmpty else { return nil }
        return try await AVVideoComposition.videoComposition(with:asset) { request in
            var result = request.sourceImage
            let frame = result.extent
            let t = request.compositionTime.seconds
            for (title,badge) in layers where title.start <= t && t < title.end {
                let scale = min(frame.width*0.96/badge.extent.width,frame.height*0.96/badge.extent.height,
                                frame.height*title.size/6400)
                let x = frame.minX + (frame.width - badge.extent.width*scale)*title.x
                let y = frame.minY + (frame.height - badge.extent.height*scale)*(1-title.y)
                let overlay = badge.transformed(by:CGAffineTransform(translationX:x,y:y).scaledBy(x:scale,y:scale))
                result = overlay.composited(over:result)
            }
            request.finish(with:result.cropped(to:frame),context:nil)
        }
    }

    static func join(_ source: URL, to destination: URL, cuts: [ClipRange], titles: [VideoText]) async throws {
        let original = AVURLAsset(url:source)
        let duration = try await original.load(.duration).seconds
        let movie = AVMutableComposition()
        var cursor = CMTime.zero
        var layers = [VideoText]()
        guard !cuts.isEmpty else { throw Message("Añadí al menos un tramo.") }
        for cut in cuts {
            try Task.checkCancellation()
            guard cut.start >= 0, cut.end <= duration, cut.end > cut.start else { throw Message("Revisá los tramos.") }
            let range = CMTimeRange(start:CMTime(seconds:cut.start,preferredTimescale:600),
                                    end:CMTime(seconds:cut.end,preferredTimescale:600))
            try await movie.insertTimeRange(range,of:original,at:cursor)
            for var layer in titles where layer.start < cut.end && layer.end > cut.start {
                layer.start = cursor.seconds + max(0,layer.start-cut.start)
                layer.end = cursor.seconds + min(range.duration.seconds,layer.end-cut.start)
                layers.append(layer)
            }
            cursor = cursor + range.duration
        }
        if let track = try await original.loadTracks(withMediaType:.video).first {
            movie.tracks(withMediaType:.video).first?.preferredTransform = try await track.load(.preferredTransform)
        }
        try await write(movie,to:destination,start:0,end:cursor.seconds,titles:layers,audioOnly:false)
    }

    static func export(_ source: URL, to destination: URL, start: Double, end: Double,
                       titles: [VideoText] = [], audioOnly: Bool = false) async throws {
        let asset = AVURLAsset(url:source)
        let duration = try await asset.load(.duration).seconds
        guard start >= 0, end <= duration + 0.01, end > start else { throw Message("Revisá el inicio y el final.") }
        try await write(asset,to:destination,start:start,end:end,titles:titles,audioOnly:audioOnly)
    }

    private static func write(_ asset: AVAsset, to destination: URL, start: Double, end: Double,
                              titles: [VideoText], audioOnly: Bool) async throws {
        guard !FileManager.default.fileExists(atPath:destination.path) else { throw Message("Elegí otro nombre para conservar el archivo existente.") }
        let preset = audioOnly ? AVAssetExportPresetAppleM4A : AVAssetExportPresetHighestQuality
        guard let session = AVAssetExportSession(asset:asset,presetName:preset) else { throw Message("No se pudo preparar la exportación.") }
        session.timeRange = CMTimeRange(start:CMTime(seconds:start,preferredTimescale:600),
                                        end:CMTime(seconds:end,preferredTimescale:600))
        if !audioOnly { session.videoComposition = try await composition(titles.filter { $0.start < end && $0.end > start },on:asset) }
        let temp = destination.deletingLastPathComponent().appendingPathComponent(".balero-" + UUID().uuidString)
            .appendingPathExtension(audioOnly ? "m4a" : "mp4")
        defer { try? FileManager.default.removeItem(at:temp) }
        try await session.export(to:temp,as:audioOnly ? .m4a : .mp4)
        try FileManager.default.moveItem(at:temp,to:destination)
    }
}
