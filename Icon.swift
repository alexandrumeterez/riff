// swift Icon.swift
import AppKit

try FileManager.default.createDirectory(atPath: "Riff.iconset", withIntermediateDirectories: true)
func color(_ hex: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
    blue: CGFloat(hex & 255) / 255, alpha: 1)
}
// Render scanlines so that the PNGs compress without gradient dithering.
func shade(_ path: NSBezierPath, _ colors: [NSColor], _ size: Int) {
  let gradient = NSGradient(colors: colors)!
  let c = NSGraphicsContext.current!.cgContext
  c.saveGState()
  path.addClip()
  c.setShouldAntialias(false)
  let box = path.bounds
  let step = 1024 / CGFloat(size)
  var y = floor(box.minY / step) * step
  while y < box.maxY {
    let fraction = min(1, max(0, (y + step / 2 - box.minY) / box.height))
    gradient.interpolatedColor(atLocation: fraction).setFill()
    c.fill(NSRect(x: box.minX - 4, y: y, width: box.width + 8, height: step))
    y += step
  }
  c.restoreGState()
}
for pt in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let w = pt * scale
    let image = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: w, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: image)!
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: CGFloat(w) / 1024, y: CGFloat(w) / 1024)
    let base = NSBezierPath(
      roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 193, yRadius: 193)
    ctx.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width: 0, height: -13)
    shadow.shadowBlurRadius = 24
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.set()
    NSColor.black.setFill()
    base.fill()
    ctx.restoreGraphicsState()
    shade(base, [color(0x171219), color(0x221c27), color(0x342c38)], w)
    NSColor.white.withAlphaComponent(0.17).setStroke()
    base.lineWidth = 5
    base.stroke()
    ctx.cgContext.translateBy(x: 512, y: 512)
    ctx.cgContext.concatenate(CGAffineTransform(a: 1, b: 0, c: 0.19, d: 1, tx: 0, ty: 0))
    let bars = NSBezierPath()
    for (i, h) in [160, 360, 540, 315, 144].enumerated() {
      let rect = NSRect(
        x: CGFloat((i - 2) * 116 - 44), y: -CGFloat(h) / 2, width: 88, height: CGFloat(h))
      bars.appendRoundedRect(rect, xRadius: 44, yRadius: 44)
    }
    shade(bars, [color(0xff3a62), color(0xff644a), color(0xffad6b)], w)
    NSGraphicsContext.restoreGraphicsState()
    let suffix = scale == 1 ? "" : "@2x"
    try image.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: "Riff.iconset/icon_\(pt)x\(pt)\(suffix).png"))
  }
}
let keys = [
  ["icp4", "ic11"], ["icp5", "ic12"], ["ic07", "ic13"], ["ic08", "ic14"], ["ic09", "ic10"],
]
func chunk(_ key: String, _ bytes: Data) -> Data {
  var length = UInt32(bytes.count + 8).bigEndian
  return Data(key.utf8) + Data(bytes: &length, count: 4) + bytes
}
var icons = Data()
for (i, pt) in [16, 32, 128, 256, 512].enumerated() {
  for s in 0...1 {
    let path = "Riff.iconset/icon_\(pt)x\(pt)\(s == 0 ? "" : "@2x").png"
    icons += chunk(keys[i][s], try Data(contentsOf: URL(fileURLWithPath: path)))
  }
}
try chunk("icns", icons).write(to: URL(fileURLWithPath: "Resources/Riff.icns"))
