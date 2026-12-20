import AppKit

let pic = NSImage(size: NSSize(width: 1024, height: 1024))
pic.lockFocus()
func col(_ rgb: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
    blue: CGFloat(rgb & 255) / 255, alpha: 1)
}
func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ r: Int, _ a: Int, _ b: Int, shadow: Bool = false)
{
  NSGraphicsContext.saveGraphicsState()
  if shadow {
    let s = NSShadow()
    s.shadowColor = NSColor.black.withAlphaComponent(0.3)
    s.shadowOffset = NSSize(width: 0, height: -14)
    s.shadowBlurRadius = 20
    s.set()
  }
  let p = NSBezierPath(
    roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: CGFloat(r), yRadius: CGFloat(r))
  NSGradient(starting: col(a), ending: col(b))!.draw(in: p, angle: 90)
  if shadow {
    col(a).setFill()
    p.fill()
    NSGraphicsContext.restoreGraphicsState()
    box(x, y, w, h, r, a, b)
    return
  }
  NSGraphicsContext.restoreGraphicsState()
}
box(80, 72, 864, 864, 200, 0x113d9e, 0x3176ec, shadow: true)
box(80, 116, 864, 836, 200, 0x175de9, 0x60abff)
box(164, 194, 696, 684, 152, 0x658de7, 0x13387d)
box(172, 210, 680, 634, 141, 0xb4d0ff, 0xeef6ff, shadow: true)
box(172, 239, 680, 597, 139, 0xf3f8ff, 0xffffff)
for (i, h) in [105, 222, 394, 274, 144].enumerated() {
  let x = 252 + i * 113
  box(x, 525 - h / 2, 68, h, 34, 0xc2dafa, 0xc1d9ff)
  box(x, 535 - h / 2, 68, h, 34, 0x174fd3, 0x479cff)
}
pic.unlockFocus()
try NSBitmapImageRep(data: pic.tiffRepresentation!)!.representation(using: .png, properties: [:])!
  .write(to: URL(fileURLWithPath: "Icon.png"))
