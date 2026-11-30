import Cocoa

guard CommandLine.arguments.count > 1 else {
    fputs("Usage: make_icon.swift <output.icns>\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])

let specs: [(String, CGFloat)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("icp6", 64),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

func renderIcon(size: CGFloat) -> Data? {
    let intSize = Int(size)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: intSize,
        pixelsHigh: intSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let inset = size * 0.08
    let bgRect = rect.insetBy(dx: inset, dy: inset)
    let cornerRadius = size * 0.22

    // Rounded square background with blue gradient
    let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: cornerRadius, yRadius: cornerRadius)
    let gradient = NSGradient(
        starting: NSColor(calibratedRed: 0.10, green: 0.45, blue: 0.91, alpha: 1.0),
        ending: NSColor(calibratedRed: 0.24, green: 0.62, blue: 0.99, alpha: 1.0)
    )
    gradient?.draw(in: bgPath, angle: 90)

    // White speech bubble
    let bubbleW = size * 0.56
    let bubbleH = size * 0.42
    let bubbleX = (size - bubbleW) / 2
    let bubbleY = (size - bubbleH) / 2 + size * 0.03
    let bubbleRect = NSRect(x: bubbleX, y: bubbleY, width: bubbleW, height: bubbleH)
    let bubblePath = NSBezierPath(roundedRect: bubbleRect, xRadius: size * 0.11, yRadius: size * 0.11)

    // Tail at bottom-left of bubble
    let tailPath = NSBezierPath()
    tailPath.move(to: NSPoint(x: bubbleX + bubbleW * 0.18, y: bubbleY + size * 0.04))
    tailPath.line(to: NSPoint(x: bubbleX + bubbleW * 0.08, y: bubbleY - size * 0.10))
    tailPath.line(to: NSPoint(x: bubbleX + bubbleW * 0.36, y: bubbleY + size * 0.02))
    tailPath.close()

    NSColor.white.setFill()
    bubblePath.fill()
    tailPath.fill()

    // Three subtle message lines inside the bubble
    let lineColor = NSColor(calibratedRed: 0.16, green: 0.52, blue: 0.95, alpha: 0.9)
    lineColor.setFill()
    let lineH = max(1.0, size * 0.045)
    let lineX = bubbleX + bubbleW * 0.16
    let lineWidths: [CGFloat] = [bubbleW * 0.68, bubbleW * 0.52, bubbleW * 0.38]
    for (idx, w) in lineWidths.enumerated() {
        let y = bubbleY + bubbleH - size * 0.13 - CGFloat(idx) * (lineH * 2.1)
        let lineRect = NSRect(x: lineX, y: y, width: w, height: lineH)
        NSBezierPath(roundedRect: lineRect, xRadius: lineH / 2, yRadius: lineH / 2).fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

var bodyData = Data()
for (chunkType, size) in specs {
    if let pngData = renderIcon(size: size) {
        var chunk = Data(chunkType.utf8)
        var length = UInt32(8 + pngData.count).bigEndian
        chunk.append(Data(bytes: &length, count: 4))
        chunk.append(pngData)
        bodyData.append(chunk)
    }
}

var icnsData = Data("icns".utf8)
var totalLength = UInt32(8 + bodyData.count).bigEndian
icnsData.append(Data(bytes: &totalLength, count: 4))
icnsData.append(bodyData)

try icnsData.write(to: outputURL)
