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
    let z = Samples(repeating: 0, count: 16000)
    func feed(_ g: Gate, _ x: Samples) -> Bool {
      var pass = false
      let audio = z + x + z + z
      for i in stride(from: 0, through: audio.count - 512, by: 512) {
        if g.step(Array(audio[i..<i + 512])).contains(where: { $0 != 0 }) { pass = true }
      }
      return pass
    }
    let main = Gate(m, [], 0.4)
    precondition(!feed(main, a + a))
    precondition(main.enrollment.count == 192000)
    let vs = (0..<3).map { i in m.embed(Array(main.enrollment[i * 64000..<(i + 1) * 64000])) }
    precondition(dot(vs[0], vs[1]) > 0.25 && dot(vs[1], vs[2]) > 0.25 && dot(vs[0], vs[2]) > 0.25)
    let t = unit(vs.reduce(Samples(repeating: 0, count: 192)) { zip($0, $1).map(+) })
    let g = Gate(m, t, 0.4)
    let train = CommandTraining()
    g.training = train
    precondition(!feed(g, z) && train.count == 0)
    precondition(!feed(g, Array(b.prefix(9000))) && train.count == 0)
    for i in stride(from: 0, through: a.count - 8800, by: 8000) {
      let clip = Array(a[i..<i + 8800])
      precondition(!feed(g, clip))
      if train.first != nil { precondition(!feed(g, clip.map { $0 * 0.75 })) }
      if train.complete { break }
    }
    print("enrollment", train.count)
    precondition(train.complete)
    let bank = VoiceBank(main: t, commands: train.templates)
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      .appendingPathComponent("test.json")
    try bank.save(url)
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let reloaded = try JSONDecoder().decode(VoiceBank.self, from: Data(contentsOf: url))
    precondition(reloaded.valid && reloaded.commands == bank.commands)
    let test = Gate(m, reloaded.main, 0.40, shortCommands: true)
    test.templates = reloaded.commands
    precondition(test.similarity(test.templates[0], brief: true) > dot(test.templates[0], t))
    precondition(test.similarity(test.templates[0], brief: false) == dot(test.templates[0], t))
    precondition(!feed(test, b))
    precondition(feed(test, a))
    print(
      "PASS save/reload, short template fusion, no enrollment audio, negative and positive playback"
    )
  }
}
