import Foundation

@main struct Check {
  static func main() throws {
    let m = try Models(".")
    func read(_ name: String) throws -> Samples {
      try Data(contentsOf: URL(fileURLWithPath: name + ".wav.raw")).withUnsafeBytes {
        Array($0.bindMemory(to: Float.self))
      }
    }
    let a = try read("jfk")
    let b = try read("0-four-speakers-zh")
    let c = try read("1-two-speakers-en")
    let t = m.embed(Array(a.prefix(64000)))
    for length in [4800, 6400, 8800] {
      for x in [Array(a.dropFirst(64000)), b, c] {
        var checked = 0
        var passed = 0
        var total = 0
        for start in stride(from: 0, through: x.count - length, by: 8000) {
          let g = Gate(m, t, 0.40, shortCommands: true)
          let z = Samples(repeating: 0, count: 16000)
          let data = z + Array(x[start..<start + length]) + z + z + z
          var audible = false
          for i in stride(from: 0, through: data.count - 512, by: 512) {
            let out = g.step(Array(data[i..<i + 512]))
            if out.contains(where: { $0 != 0 }) { audible = true }
          }
          total += 1
          if g.score != nil { checked += 1 }
          if audible { passed += 1 }
        }
        print(length, total, checked, passed)
      }
    }
  }
}
