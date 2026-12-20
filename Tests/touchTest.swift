import Foundation

@main struct Tests {
  static func main() throws {
    let z = Samples(repeating: 0, count: 512)
    let x = Samples(repeating: 1, count: 512)
    for success in [false, true] {
      for reply in [7.9, 8.0] {
        var time = 0.0
        let stream = TouchStream(idle: 8, now: { time })
        var ticket: TouchStream.Ticket!
        stream.request = { ticket = $0 }
        for i in 0..<240 {
          time = Double(i) * 0.032
          precondition(stream.direct(x, true) == z)
        }
        time = reply
        stream.resolve(ticket, success)
        stream.resolve(ticket, true)  // stale success after a refusal must have no effect
        let authorized = success && reply < 8
        precondition(stream.unlocked == authorized)
        for _ in 0..<240 { precondition(stream.direct(z, false) == (authorized ? x : z)) }
      }
    }
    print("PASS pending silence, final rejection, stale success and deadline")
    // A conversation starts at the first speech, however long after the
    // microphone opened. Nothing passes before Touch ID approves it.
    for gap in [0.0, 8.0, 180.0] {
      var time = 0.0
      var requests = 0
      let a = TouchStream(idle: gap, now: { time })
      var prompts = [TouchStream.Ticket]()
      a.request = {
        requests += 1
        prompts.append($0)
      }
      time = 60
      a.observe(false)
      a.begin(1)
      precondition(requests == 1 && a.output(x, 1) == z)
      a.resolve(prompts[0], true)
      precondition(a.output(z, 0) == x)
      if gap > 0 {
        time += gap - 0.5
        a.begin(2)
        precondition(requests == 1 && a.output(x, 2) == x)
        time += gap + 0.5
        a.observe(false)
        a.begin(3)
        precondition(requests == 2 && a.output(x, 3) == z)
      }
      print("PASS conversation starts at first speech", gap)
    }
    for gap in [8.0, 180.0] {
      var time = 0.0
      var locks = 0
      let stream = TouchStream(idle: gap, now: { time })
      var prompts = [TouchStream.Ticket]()
      stream.request = { prompts.append($0) }
      stream.locked = { locks += 1 }
      stream.begin(1)
      time = 1
      stream.begin(2)
      precondition(prompts.count == 1 && stream.output(x, 1) == z)
      stream.resolve(prompts[0], true)
      precondition(stream.output(z, 0) == x && stream.output(x, 2) == x)
      time += gap - 0.1
      stream.begin(3)
      precondition(prompts.count == 1 && stream.output(x, 3) == x)
      time += gap + 0.1
      stream.observe(false)
      precondition(locks == 1 && !stream.unlocked && stream.output(x, 3) == z)
      stream.begin(4)
      stream.resolve(prompts[1], false)
      precondition(stream.output(x, 4) == z)
      stream.begin(5)
      precondition(prompts.count == 2 && stream.output(x, 5) == z)
      time += 2.1
      stream.observe(false)
      stream.begin(6)
      stream.resolve(prompts[2], true)
      for _ in 1...720 {
        time += 1
        stream.observe(true)
      }
      precondition(stream.unlocked)
      time += gap
      stream.observe(false)
      precondition(!stream.unlocked && locks == 2 && stream.output(x, 6) == z)
      print("PASS idle", gap, "pending reuse, denial and continuous renewal")
    }
    do {
      var time = 0.0
      var prompts = [TouchStream.Ticket]()
      let stream = TouchStream(idle: 180, now: { time })
      stream.request = { prompts.append($0) }
      precondition(stream.direct(x, true) == z)
      time = 6.5
      stream.resolve(prompts[0], true)
      precondition(stream.secondsLeft == 180)
      time += 24
      stream.observe(false)
      precondition(stream.secondsLeft == 156)
      for _ in 0..<10 {
        time += 120
        stream.observe(true)
        precondition(stream.unlocked && stream.secondsLeft == 180 && prompts.count == 1)
      }
      time += 179.99
      precondition(stream.secondsLeft == 1 && !stream.observe(false))
      time += 0.02
      precondition(stream.direct(x, true) == z && prompts.count == 2 && !stream.unlocked)
      stream.revoke()
      stream.resolve(prompts[1], true)
      precondition(!stream.unlocked && stream.secondsLeft == 0)
      precondition(stream.direct(x, true) == z && prompts.count == 3)
      stream.resolve(prompts[2], true)
      stream.revoke()
      precondition(stream.direct(z, false) == z && prompts.count == 3 && !stream.unlocked)
      let fresh = Samples(repeating: 0.25, count: 512)
      precondition(stream.direct(fresh, true) == z && prompts.count == 4)
      stream.resolve(prompts[3], true)
      precondition(stream.direct(z, false) == z && stream.direct(z, false) == fresh)
      print("PASS rolling 180s, delayed approval, manual lock, stale callbacks, no old PCM")
    }
    let a = TouchStream()
    var list = [TouchStream.Ticket]()
    a.request = { list.append($0) }
    a.begin(1)
    precondition(a.output(x, 1) == z)
    a.begin(2)
    a.resolve(list[0], true)
    precondition(a.output(x, 1) == z && a.output(x, 2) == z)
    a.resolve(list[1], false)
    precondition(a.output(x, 2) == z)
    a.begin(3)
    precondition(a.output(x, 3) == z)
    a.resolve(list[2], true)
    precondition(a.output(z, 0) == x && a.output(x, 2) == z)
    let timed = TouchStream()
    var ticket: TouchStream.Ticket?
    timed.request = { ticket = $0 }
    timed.begin(1)
    precondition(timed.output(x, 1) == z)
    Thread.sleep(forTimeInterval: 8.1)
    timed.resolve(ticket!, true)
    precondition(timed.output(x, 1) == z && timed.output(z, 0) == z)
    print("PASS expired, cancelled and superseded requests")
    let audio = try Data(contentsOf: URL(fileURLWithPath: "synthetic.f32")).withUnsafeBytes {
      Array($0.bindMemory(to: Float.self))
    }
    for mode in 0...2 {
      for idle in [0.0, 180.0] {
        for approve in [false, true] {
          let m = try Models(".")
          let g = Gate(m, m.embed(Array(audio.prefix(64000))), 0.40, shortCommands: true)
          g.adaptive = mode == 1
          let s = TouchStream(idle: idle)
          var requests = 0
          s.request = { [weak s] t in
            requests += 1
            s?.resolve(t, approve)
          }
          g.onSegment = s.begin
          var nonzero = 0
          for i in stride(from: 0, to: audio.count + 64000, by: 512) {
            let f = i + 512 <= audio.count ? Array(audio[i..<i + 512]) : z
            let y: Samples
            if mode == 2 {
              y = s.direct(f, m.speech(f.map { $0 * 4 }))
            } else {
              let v = g.step(f)
              s.observe(g.active)
              if v != z { precondition(g.outputID > 0) }
              y = s.output(v, g.outputID)
            }
            if y != z { nonzero += 1 }
          }
          print(mode, idle, approve, requests, nonzero)
          if idle > 0 && approve { precondition(requests == 1) }
          precondition(requests > 0 && (approve ? nonzero > 0 : nonzero == 0))
        }
      }
    }
    print("PASS")
  }
}
