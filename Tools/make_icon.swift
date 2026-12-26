import AppKit

let designSize: CGFloat = 64
let pixelSize = 256
let size = NSSize(width: designSize, height: designSize)
guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixelSize, pixelsHigh: pixelSize,
                                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                    isPlanar: false, colorSpaceName: .deviceRGB,
                                    bytesPerRow: 0, bitsPerPixel: 0),
      let graphics = NSGraphicsContext(bitmapImageRep: bitmap) else { fatalError("cannot create bitmap") }
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphics
defer { NSGraphicsContext.restoreGraphicsState() }
graphics.cgContext.scaleBy(x: CGFloat(pixelSize) / designSize, y: CGFloat(pixelSize) / designSize)

let rect = NSRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4)
let path = NSBezierPath(roundedRect: rect, xRadius: 14, yRadius: 14)
// Match the built-in ABC input's monochrome charcoal tile with a white glyph.
NSColor(calibratedWhite: 0.08, alpha: 1).setFill()
path.fill()

let character = "语"
let font = NSFont(name: "PingFangSC-Semibold", size: 35) ?? NSFont.systemFont(ofSize: 35, weight: .semibold)
let attributes: [NSAttributedString.Key: Any] = [
    .font: font,
    .foregroundColor: NSColor.white
]
let textSize = (character as NSString).size(withAttributes: attributes)
let textPoint = NSPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2 - 0.5)
(character as NSString).draw(at: textPoint, withAttributes: attributes)

// 256 pixels at 1024 DPI = 18 points. After the built-in-style inset the
// visible tile is 15.75 pt (about 16 pt), slightly larger than the first badge.
// The high pixel count also keeps the larger input-switcher HUD crisp.
bitmap.size = NSSize(width: 18, height: 18)
guard let tiff = bitmap.representation(using: .tiff, properties: [:]) else { fatalError("cannot encode icon") }
let output = CommandLine.arguments.dropFirst().first ?? "QingyuInk.tiff"
try tiff.write(to: URL(fileURLWithPath: output), options: .atomic)

