// Renders the app icon (Resources/AppIcon.icns and docs/icon.png) with AppKit.
// Run: swift scripts/make-icon.swift
import AppKit

func render(size: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let s = size / 1024
    // macOS icon grid: 824 pt rounded square centred on a 1024 canvas.
    let rect = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let path = NSBezierPath(roundedRect: rect, xRadius: 185 * s, yRadius: 185 * s)
    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    shadow.shadowBlurRadius = 18 * s
    shadow.shadowOffset = NSSize(width: 0, height: -8 * s)
    shadow.set()
    NSColor.white.setFill()
    path.fill()
    NSGraphicsContext.current?.restoreGraphicsState()
    NSGradient(colors: [NSColor(srgbRed: 0.27, green: 0.66, blue: 1.0, alpha: 1),
                        NSColor(srgbRed: 0.05, green: 0.36, blue: 0.86, alpha: 1)])!
        .draw(in: path, angle: -90)

    func symbol(_ name: String, points: CGFloat, color: NSColor, centreY: CGFloat) {
        let config = NSImage.SymbolConfiguration(pointSize: points * s, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return }
        let r = NSRect(x: (size - sym.size.width) / 2, y: centreY * s - sym.size.height / 2,
                       width: sym.size.width, height: sym.size.height)
        sym.draw(in: r)
    }
    symbol("wifi", points: 360, color: .white, centreY: 590)
    symbol("waveform.path.ecg", points: 190, color: NSColor(white: 1, alpha: 0.85), centreY: 330)
    img.unlockFocus()
    return img
}

func png(_ img: NSImage, pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let set = URL(fileURLWithPath: "build/AppIcon.iconset")
try? fm.removeItem(at: set)
try! fm.createDirectory(at: set, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = base * scale
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try! png(render(size: CGFloat(px)), pixels: px).write(to: set.appendingPathComponent(name))
    }
}
try! fm.createDirectory(at: URL(fileURLWithPath: "docs"), withIntermediateDirectories: true)
try! png(render(size: 512), pixels: 512).write(to: URL(fileURLWithPath: "docs/icon.png"))
print("iconset written")
