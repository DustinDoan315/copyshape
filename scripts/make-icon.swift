// Generates App/Assets.xcassets/AppIcon.appiconset (all macOS sizes) from code.
// Run from the repo root: swift scripts/make-icon.swift
import AppKit

let blueTop = CGColor(red: 0x3B / 255, green: 0x7B / 255, blue: 0xF0 / 255, alpha: 1)
let blueBottom = CGColor(red: 0x1F / 255, green: 0x5F / 255, blue: 0xD1 / 255, alpha: 1)
let white = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
let paleWhite = CGColor(red: 1, green: 1, blue: 1, alpha: 0.55)

/// Draws the icon on a 1024×1024 canvas (Apple's macOS grid: 824 pt body, 100 pt margin).
func drawIcon(_ ctx: CGContext) {
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Soft drop shadow, then a vertical blue gradient body.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: CGColor(gray: 0, alpha: 0.28))
    ctx.addPath(shape); ctx.setFillColor(blueBottom); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [blueTop, blueBottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    ctx.restoreGState()

    // A small table: header bar plus three rows of two cells, in white.
    let table = CGRect(x: 292, y: 318, width: 440, height: 388)
    ctx.setFillColor(white)
    ctx.addPath(CGPath(roundedRect: CGRect(x: table.minX, y: table.maxY - 70, width: table.width, height: 70), cornerWidth: 18, cornerHeight: 18, transform: nil))
    ctx.fillPath()
    for row in 0 ..< 3 {
        let y = table.maxY - 70 - 40 - CGFloat(row) * 96 - 56
        for (x, w) in [(table.minX, 180.0), (table.minX + 210, 230.0)] {
            ctx.setFillColor(row == 1 && x == table.minX ? white : paleWhite)
            ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: CGFloat(w), height: 56), cornerWidth: 14, cornerHeight: 14, transform: nil))
            ctx.fillPath()
        }
    }

    // The dashed selection zone with corner handles around the table.
    let zone = table.insetBy(dx: -62, dy: -62)
    ctx.setStrokeColor(white)
    ctx.setLineWidth(18)
    ctx.setLineCap(.round)
    // Each side is dashed separately, centered between the handles, so no dash runs into one.
    let gapFromHandle: CGFloat = 58
    let corners = [CGPoint(x: zone.minX, y: zone.minY), CGPoint(x: zone.maxX, y: zone.minY),
                   CGPoint(x: zone.maxX, y: zone.maxY), CGPoint(x: zone.minX, y: zone.maxY)]
    for i in 0 ..< 4 {
        let a = corners[i], b = corners[(i + 1) % 4]
        let length = hypot(b.x - a.x, b.y - a.y) - 2 * gapFromHandle
        let dash: CGFloat = 46, space: CGFloat = 34
        let count = max(1, Int((length + space) / (dash + space)))
        let used = CGFloat(count) * dash + CGFloat(count - 1) * space
        let ux = (b.x - a.x) / hypot(b.x - a.x, b.y - a.y), uy = (b.y - a.y) / hypot(b.x - a.x, b.y - a.y)
        let start = gapFromHandle + (length - used) / 2
        for k in 0 ..< count {
            let s = start + CGFloat(k) * (dash + space)
            ctx.move(to: CGPoint(x: a.x + ux * s, y: a.y + uy * s))
            ctx.addLine(to: CGPoint(x: a.x + ux * (s + dash), y: a.y + uy * (s + dash)))
        }
    }
    ctx.strokePath()
    for corner in [CGPoint(x: zone.minX, y: zone.minY), CGPoint(x: zone.maxX, y: zone.minY),
                   CGPoint(x: zone.minX, y: zone.maxY), CGPoint(x: zone.maxX, y: zone.maxY)] {
        ctx.setFillColor(white)
        ctx.fillEllipse(in: CGRect(x: corner.x - 30, y: corner.y - 30, width: 60, height: 60))
        ctx.setFillColor(blueBottom)
        ctx.fillEllipse(in: CGRect(x: corner.x - 14, y: corner.y - 14, width: 28, height: 28))
    }
}

let folder = URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset")
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        drawIcon(ctx)
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
        try! rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try! JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: folder.appendingPathComponent("Contents.json"))
try! #"{"info":{"author":"xcode","version":1}}"#.data(using: .utf8)!.write(to: URL(fileURLWithPath: "App/Assets.xcassets/Contents.json"))
print("wrote \(images.count) icon images")
