import AppKit

// 앱 아이콘(AppIcon.icns)을 다시 만든다.
// 사용법: 프로젝트 폴더에서 `swift Icon/make_icon.swift`

/// 1024 크기를 기준으로 그린다.
func drawIcon() {
    let card = NSRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: card, xRadius: 185, yRadius: 185)

    NSGraphicsContext.saveGraphicsState()
    let cardShadow = NSShadow()
    cardShadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    cardShadow.shadowOffset = NSSize(width: 0, height: -10)
    cardShadow.shadowBlurRadius = 24
    cardShadow.set()
    NSColor.black.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    NSGradient(
        starting: NSColor(srgbRed: 0.17, green: 0.15, blue: 0.19, alpha: 1),
        ending: NSColor(srgbRed: 0.06, green: 0.05, blue: 0.08, alpha: 1)
    )?.draw(in: card, angle: -90)

    let center = NSPoint(x: 512, y: 512)
    let red = NSColor(srgbRed: 1.0, green: 0.16, blue: 0.12, alpha: 1)
    let glow = NSGradient(
        colors: [1.0, 0.62, 0.2, 0.0].map { red.withAlphaComponent($0) },
        atLocations: [0, 0.35, 0.7, 1],
        colorSpace: .sRGB
    )
    glow?.draw(fromCenter: center, radius: 0, toCenter: center, radius: 400, options: [])
    NSGraphicsContext.restoreGraphicsState()

    // 끝점이 (0, 0)이고 높이가 18인 화살표
    let points: [(CGFloat, CGFloat)] = [
        (0, 0), (0, 15.5), (3.6, 12.2), (6.0, 18), (8.6, 16.9), (6.2, 11.3), (11, 11)
    ]
    let scale: CGFloat = 400 / 18
    let arrow = NSBezierPath()
    for (index, point) in points.enumerated() {
        let position = NSPoint(x: center.x + (point.0 - 4.7) * scale, y: center.y - (point.1 - 9) * scale)
        if index == 0 {
            arrow.move(to: position)
        }
        else {
            arrow.line(to: position)
        }
    }
    arrow.close()
    arrow.lineJoinStyle = .round
    arrow.lineWidth = 64

    NSGraphicsContext.saveGraphicsState()
    let arrowShadow = NSShadow()
    arrowShadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
    arrowShadow.shadowOffset = NSSize(width: 0, height: -12)
    arrowShadow.shadowBlurRadius = 28
    arrowShadow.set()
    NSColor(srgbRed: 1.0, green: 0.42, blue: 0.40, alpha: 1).setStroke()
    arrow.stroke()
    NSGraphicsContext.restoreGraphicsState()

    NSColor.white.setFill()
    arrow.fill()
}

func pngData(pixels: Int) -> Data? {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )?.retagging(with: .sRGB) else { return nil }
    guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    let ratio = CGFloat(pixels) / 1024
    context.cgContext.scaleBy(x: ratio, y: ratio)
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])
}

let fileManager = FileManager.default
let iconset = fileManager.temporaryDirectory.appendingPathComponent("CursorGlow-\(UUID().uuidString).iconset")
try fileManager.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? fileManager.removeItem(at: iconset) }

for size in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        guard let data = pngData(pixels: size * factor) else { fatalError("이미지를 만들지 못했습니다.") }
        let suffix = factor == 2 ? "@2x" : ""
        try data.write(to: iconset.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}

let output = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("AppIcon.icns")
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else { fatalError("icns를 만들지 못했습니다.") }
print("완료: \(output.path)")
