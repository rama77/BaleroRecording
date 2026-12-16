import AppKit

let directory = URL(fileURLWithPath: ".build/Balero.iconset")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
func color(_ rgb: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16)/255, green: CGFloat((rgb >> 8) & 255)/255, blue: CGFloat(rgb & 255)/255, alpha: 1)
}
for points in [16, 32, 128, 256, 512] {
    for factor in [1,2] {
        let pixels = points * factor
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = context
        let scale = CGFloat(pixels)/1024
        context.cgContext.scaleBy(x: scale, y: scale)
        let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 190, yRadius: 190)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = .black.withAlphaComponent(0.4)
        shadow.shadowBlurRadius = 24 * scale
        shadow.shadowOffset = NSSize(width: 0, height: -12 * scale)
        shadow.set()
        color(0x11121B).setFill()
        tile.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting: color(0x383B50), ending: color(0x10121A))!.draw(in: tile, angle: -90)
        color(0x545766).setStroke()
        tile.lineWidth = 5
        tile.stroke()
        let ring = NSBezierPath(ovalIn: NSRect(x: 239, y: 239, width: 546, height: 546))
        ring.lineWidth = 62
        color(0xFFF8F4).setStroke()
        ring.stroke()
        let record = NSBezierPath(ovalIn: NSRect(x: 332, y: 332, width: 360, height: 360))
        NSGradient(starting: color(0xFF8065), ending: color(0xFA303F))!.draw(in: record, angle: -85)
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(points)x\(points)" + (factor == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(name))
    }
}

func chunk(_ type: String, _ payload: Data) -> Data {
    var bytes = Data(type.utf8)
    var size = UInt32(payload.count + 8).bigEndian
    withUnsafeBytes(of: &size) { bytes.append(contentsOf: $0) }
    bytes.append(payload)
    return bytes
}
var contents = Data()
for (key, dimension) in [("icp4","16x16"),("icp5","32x32"),("ic11","16x16@2x"),("ic12","32x32@2x"),("ic07","128x128"),("ic13","128x128@2x"),("ic08","256x256"),("ic14","256x256@2x"),("ic09","512x512"),("ic10","512x512@2x")] {
    let png = try Data(contentsOf: directory.appendingPathComponent("icon_\(dimension).png"))
    contents.append(chunk(key, png))
}
let output = URL(fileURLWithPath: CommandLine.arguments[1])
try chunk("icns", contents).write(to: output)
precondition(NSImage(contentsOf: output)?.isValid == true)
