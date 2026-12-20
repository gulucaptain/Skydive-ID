import Foundation

// Only the audio worker reads or modifies these tickets, including replies.
final class TouchStream {
  final class Ticket {
    var allowed: Bool?
    let deadline: Double
    init(_ now: Double) { deadline = now + 8 }
  }
  var request: ((Ticket) -> Void)?
  private var current: Ticket?
  private var tickets = [Int: Ticket]()
  private var pending = [(Ticket, Samples)]()
  private var lastPlayed: Ticket?
  private var quietTicks = 0
  private var pre = [Samples]()
  private var directActive = false
  private var number = 0
  private let silence = Samples(repeating: 0, count: 512)
  private let idle: Double
  private let now: () -> Double
  private var lastSpeech = 0.0
  // The worker owns all audio state. The menu only reads the monotonic deadline.
  private let deadlineLock = NSLock()
  private var expires = 0.0
  private func publish(_ deadline: Double) {
    deadlineLock.lock()
    expires = deadline
    deadlineLock.unlock()
  }
  var secondsLeft: Int {
    deadlineLock.lock()
    let limit = expires
    deadlineLock.unlock()
    return max(0, Int(ceil(limit - now())))
  }
  func revoke() {
    current?.allowed = false
    current = nil
    unlocked = false
    denied = false
    waiting = false
    directActive = false
    lastPlayed = nil
    quietTicks = 0
    tickets.removeAll()
    pending.removeAll()
    pre.removeAll()
    lastSpeech = 0
    publish(0)
  }
  private(set) var unlocked = false
  private(set) var denied = false
  private(set) var waiting = false
  var locked: (() -> Void)?
  init(idle: Double = 0, now: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }) {
    self.idle = idle
    self.now = now
  }
  // Advance for every input frame, independently of delayed output and VAD splits.
  @discardableResult func observe(_ talking: Bool) -> Bool {
    let time = now()
    guard idle > 0 else { return false }
    var expired = false
    if unlocked && time >= expires {
      revoke()
      expired = true
      locked?()
    }
    if denied && time - lastSpeech >= 2 {
      denied = false
      current = nil
    }
    if talking {
      lastSpeech = time
      if unlocked { publish(time + idle) }
    }
    return expired
  }
  func begin(_ id: Int) {
    observe(true)
    if idle > 0 && denied { return }
    tickets = tickets.filter { $0.key >= id - 52 }
    if idle > 0, let t = current, unlocked || (t.allowed == nil && now() < t.deadline) {
      tickets[id] = t
      return
    }
    waiting = true
    denied = false
    if current?.allowed == nil { current?.allowed = false }
    let t = Ticket(now())
    current = t
    tickets[id] = t
    request?(t)
  }
  func resolve(_ t: Ticket, _ ok: Bool) {
    guard t === current, t.allowed == nil else { return }
    let time = now()
    t.allowed = ok && time < t.deadline
    waiting = false
    denied = t.allowed != true
    if !denied && idle > 0 {
      unlocked = true
      publish(time + idle)
    }
  }
  private func append(_ x: Samples, _ id: Int) {
    guard let t = tickets[id], t.allowed != false else { return }
    // Bound queued PCM even under sustained back-to-back speech.
    if pending.count >= 320 {
      t.allowed = false
      pending.removeAll { $0.0 === t }
      return
    }
    pending.append((t, x))
  }
  func output(_ x: Samples, _ id: Int) -> Samples {
    append(x, id)
    while let (t, frame) = pending.first {
      if t.allowed == nil && now() >= t.deadline { resolve(t, false) }
      guard let ok = t.allowed else { break }
      if ok, let lastPlayed, lastPlayed !== t, quietTicks < 6 { break }
      pending.removeFirst()
      if ok {
        lastPlayed = t
        quietTicks = 0
        return frame
      }
    }
    quietTicks = min(6, quietTicks + 1)
    return silence
  }
  func direct(_ x: Samples, _ talking: Bool) -> Samples {
    observe(talking)
    if talking && !directActive {
      number += 1
      begin(number)
      for frame in pre { append(frame, number) }
      pre.removeAll()
    }
    directActive = talking
    if !talking {
      pre.append(x)
      if pre.count > 7 { pre.removeFirst() }
    }
    return output(x, talking ? number : 0)
  }
}
