import Foundation

@main struct Test {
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
    print(m.dim, t.count)
    for x in [Array(a.dropFirst(64000)), b, c, Samples(repeating: 0, count: 64000)] {
      let g = Gate(m, t, 0.40)
      var n = 0
      var scores = [Float]()
      var before: Float?
      for i in stride(from: 0, through: x.count + 48000, by: 512) {
        let y = g.step(
          i + 512 <= x.count ? Array(x[i..<i + 512]) : Samples(repeating: 0, count: 512))
        if y.contains(where: { $0 != 0 }) { n += 1 }
        if let s = g.score, s != before {
          scores.append(s)
          before = s
        }
      }
      print("frames", n, "scores", scores.count, scores.min() ?? -1, scores.max() ?? -1)
    }
  }
}
