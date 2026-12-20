import AppKit

enum Fingerprint: String, CaseIterable {
  case idle = "待机"
  case preparing = "准备验证"
  case pending = "等待轻触 Touch ID"
  case passed = "验证通过"
  case failed = "验证失败或已取消"
  var color: NSColor {
    switch self {
    case .preparing: return .systemBlue
    case .idle: return .white
    case .pending: return .systemOrange
    case .passed: return .systemGreen
    case .failed: return .systemRed
    }
  }
  // Bake the tint into a non-template image so AppKit keeps the status color.
  var voiceLabel: String {
    switch self {
    case .preparing: return "准备中"
    case .idle: return "待机"
    case .pending: return "正在比对"
    case .passed: return "声纹匹配"
    case .failed: return "未匹配或语音过短"
    }
  }
  private static func symbols(_ name: String) -> [Fingerprint: NSImage] {
    Dictionary(
      uniqueKeysWithValues: allCases.map { state in
        let rect = NSRect(x: 0, y: 0, width: 19, height: 19)
        let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)!
        let image = NSImage(size: rect.size, flipped: false) { bounds in
          let side = min(bounds.width / symbol.size.width, bounds.height / symbol.size.height)
          let size = NSSize(width: symbol.size.width * side, height: symbol.size.height * side)
          let box = NSRect(
            x: (19 - size.width) / 2, y: (19 - size.height) / 2, width: size.width,
            height: size.height)
          symbol.draw(in: box)
          state.color.setFill()
          bounds.fill(using: .sourceIn)
          return true
        }
        image.isTemplate = false
        image.accessibilityDescription = name == "touchid" ? state.rawValue : state.voiceLabel
        return (state, image)
      })
  }
  private static let icons = symbols("touchid")
  private static let waves = symbols("waveform")
  var icon: NSImage { Self.icons[self]! }
  var waveform: NSImage { Self.waves[self]! }
  // Both signals share a single native status item.
  private static let pairs = Dictionary(
    uniqueKeysWithValues: allCases.map { finger in
      (
        finger,
        Dictionary(
          uniqueKeysWithValues: allCases.map { voice in
            let image = NSImage(size: NSSize(width: 42, height: 19), flipped: false) { _ in
              finger.icon.draw(in: NSRect(x: 0, y: 0, width: 19, height: 19))
              voice.waveform.draw(in: NSRect(x: 23, y: 0, width: 19, height: 19))
              return true
            }
            image.isTemplate = false
            return (voice, image)
          })
      )
    })
  func pair(with voice: Fingerprint) -> NSImage { Self.pairs[self]![voice]! }
}
