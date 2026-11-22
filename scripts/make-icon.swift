import AppKit
// Renders the NotchDock app icon: a dark squircle with a notch island holding app dots.
let out = CommandLine.arguments[1]
let sizes: [(String, Int)] = [("16x16",16),("16x16@2x",32),("32x32",32),("32x32@2x",64),("128x128",128),("128x128@2x",256),("256x256",256),("256x256@2x",512),("512x512",512),("512x512@2x",1024)]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (name, px) in sizes {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let inset = s * 0.1
    let body = NSRect(x: inset, y: inset, width: s - 2*inset, height: s - 2*inset)
    let squircle = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
    NSGradient(colors: [NSColor(calibratedRed: 0.25, green: 0.36, blue: 0.95, alpha: 1), NSColor(calibratedRed: 0.62, green: 0.25, blue: 0.9, alpha: 1)])!.draw(in: squircle, angle: -60)
    // notch island
    let iw = body.width * 0.72, ih = body.height * 0.34
    let island = NSRect(x: body.midX - iw/2, y: body.maxY - ih, width: iw, height: ih)
    let ip = NSBezierPath(roundedRect: island.insetBy(dx: 0, dy: -ih*0.3).offsetBy(dx: 0, dy: ih*0.3), xRadius: ih*0.45, yRadius: ih*0.45)
    NSGraphicsContext.current?.saveGraphicsState(); squircle.addClip(); NSColor.black.setFill(); ip.fill(); NSGraphicsContext.current?.restoreGraphicsState()
    let colors: [NSColor] = [.systemBlue, .systemGreen, .systemOrange, .systemPink]
    let d = ih * 0.42, gap = (iw - 4*d) / 5
    for (i, c) in colors.enumerated() {
        let r = NSRect(x: island.minX + gap + CGFloat(i)*(d+gap), y: island.minY + ih*0.2, width: d, height: d)
        c.setFill(); NSBezierPath(roundedRect: r, xRadius: d*0.25, yRadius: d*0.25).fill()
    }
    // dock bar
    let bw = body.width * 0.56, bh = body.height * 0.1
    NSColor(white: 1, alpha: 0.35).setFill()
    NSBezierPath(roundedRect: NSRect(x: body.midX - bw/2, y: body.minY + body.height*0.16, width: bw, height: bh), xRadius: bh/2, yRadius: bh/2).fill()
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
