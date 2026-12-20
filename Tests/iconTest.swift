import AppKit

@main struct IconTests {
  static func verify(_ image: NSImage, _ state: Fingerprint, _ start: Int = 0) {
    precondition(!image.isTemplate)
    let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
    var count = 0

    for y in 0..<rep.pixelsHigh {
      for x in start..<(start + 19) {
        guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), c.alphaComponent > 0.65
        else { continue }
        let r = c.redComponent
        let g = c.greenComponent
        let b = c.blueComponent
        switch state {
        case .idle: precondition(min(r, g, b) > 0.9)
        case .preparing: precondition(b > 0.75 && r < 0.45 && g < 0.8)
        case .pending: precondition(r > 0.85 && g > 0.45 && g < 0.8 && b < 0.4)
        case .passed: precondition(g > 0.65 && r < 0.45 && b < 0.6)
        case .failed: precondition(r > 0.85 && g < 0.45 && b < 0.45)
        }
        count += 1
      }
    }
    precondition(count > 10)
  }
  static func main() {
    for state in Fingerprint.allCases {
      verify(state.icon, state)
      verify(state.waveform, state)
      for voice in Fingerprint.allCases {
        let pair = state.pair(with: voice)
        verify(pair, state)
        verify(pair, voice, 23)
      }
      print("PASS", state.rawValue, "fingerprint, waveform and all pairs")
    }
  }
}
