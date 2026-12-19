import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let inset: CGFloat = 100
let tile = NSRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
let shape = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)

NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
shadow.shadowBlurRadius = 28
shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.set()
NSColor(srgbRed: 0.07, green: 0.09, blue: 0.13, alpha: 1).setFill()
shape.fill()
NSGraphicsContext.restoreGraphicsState()

NSGradient(
    starting: NSColor(srgbRed: 0.16, green: 0.20, blue: 0.27, alpha: 1),
    ending: NSColor(srgbRed: 0.06, green: 0.08, blue: 0.12, alpha: 1))!
    .draw(in: shape, angle: -90)

NSColor.white.withAlphaComponent(0.08).setStroke()
let rim = NSBezierPath(roundedRect: tile.insetBy(dx: 2, dy: 2), xRadius: 183, yRadius: 183)
rim.lineWidth = 4
rim.stroke()

let font = NSFont.monospacedSystemFont(ofSize: 380, weight: .bold)
let prompt = NSMutableAttributedString(
    string: ">", attributes: [.font: font, .foregroundColor: NSColor.white])
prompt.append(NSAttributedString(
    string: "_",
    attributes: [.font: font, .foregroundColor: NSColor(srgbRed: 0.37, green: 0.92, blue: 0.83, alpha: 1)]))
let textSize = prompt.size()
prompt.draw(at: NSPoint(x: (size - textSize.width) / 2, y: (size - textSize.height) / 2 + 20))

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
