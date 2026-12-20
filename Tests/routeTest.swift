import CoreAudio
import LocalAuthentication
import SwiftUI

enum TestTouch {
  static var approve = false, unavailable = false
  static func open() throws -> TouchStream {
    if unavailable { throw Failure("Touch ID unavailable") }
    let stream = TouchStream(idle: 180)
    stream.request = { [weak stream] ticket in stream?.resolve(ticket, approve) }
    return stream
  }
}
@main struct RouteTests {
  @MainActor static func main() throws {
    _ = NSApplication.shared
    MenuController().checkAuthorizationMenu()
    precondition(EmbeddedTouch.focusTimeout == 5)
    for code in [-1, -2, -3, -4, -6, -7, -8, -9, -10] {
      let e = NSError(domain: LAError.errorDomain, code: code)
      precondition(EmbeddedTouch.mayRetry(e, alreadyRetried: false) == (code == -1))
      precondition(!EmbeddedTouch.mayRetry(e, alreadyRetried: true))
    }
    precondition(!EmbeddedTouch.mayRetry(NSError(domain: "other", code: -1), alreadyRetried: false))
    precondition(!EmbeddedTouch.mayRetry(nil, alreadyRetried: false))
    print("PASS focus timeout and single mismatch retry policy")
    let area = NSRect(x: 0, y: 0, width: 36, height: 36)
    for flags in 0..<32 {
      let ready = EmbeddedTouch.ready(
        active: flags & 1 != 0, key: flags & 2 != 0,
        visible: flags & 4 != 0, occluded: flags & 8 != 0, hidden: flags & 16 != 0, area: area)
      precondition(ready == (flags == 7))
    }
    precondition(
      !EmbeddedTouch.ready(
        active: true, key: true, visible: true, occluded: false, hidden: false, area: .zero))
    print("PASS embedded Touch ID focus and visibility checks")
    precondition(VirtualMicrophone.isStereo("BlackHole 2ch"))
    precondition(!VirtualMicrophone.isStereo("BlackHole 32ch"))
    precondition(!VirtualMicrophone.isStereo("BlackHole 16ch"))
    let mic = Device(objectID: 4, id: "real", name: "Mic")
    let native = Device(objectID: 7, id: VirtualMicrophone.uid, name: "Skydive Mic")
    precondition(VirtualMicrophone.matches(native))
    precondition(!VirtualMicrophone.matches(Device(id: "other", name: "Skydive Mic")))
    let nativeSession = InputSession()
    precondition(
      nativeSession.connect(native.id, devices: [mic, native], current: 4, set: { $0 == 7 }))
    precondition(nativeSession.restore(devices: [mic, native], current: 7, set: { $0 == 4 }))
    let sink = Device(objectID: 5, id: "BlackHole2ch_UID", name: "BlackHole 2ch")
    let other = Device(objectID: 6, id: "other", name: "USB")
    let devices = [mic, sink, other]
    let session = InputSession()
    var id: AudioDeviceID = 4
    func set(_ value: AudioDeviceID) -> Bool {
      id = value
      return true
    }
    precondition(!session.connect("other", devices: devices, current: id, set: set))
    precondition(!session.connect(sink.id, devices: devices, current: id, set: { _ in false }))
    precondition(session.connect(sink.id, devices: devices, current: id, set: set) && id == 5)
    precondition(
      session.connect(sink.id, devices: devices, current: id, set: set)
        && session.original == "real")
    precondition(!session.restore(devices: [sink], current: id, set: set))
    precondition(session.restore(devices: devices, current: id, set: set) && id == 4)
    precondition(session.connect(sink.id, devices: devices, current: id, set: set))
    id = 6
    precondition(session.restore(devices: devices, current: id, set: set) && id == 6)
    precondition(
      session.connect(sink.id, devices: devices, current: 5, set: set) && session.original == nil)
    print("PASS default input switch, restore, missing devices, manual override")
    let s = StateModel(
      testURL: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
        UUID().uuidString))
    precondition(s.page == 2 && !s.busy && s.relay == .off)
    s.signal(.pending)
    precondition(s.usesFingerprintIcon && s.fingerprint == .pending)
    s.signal(.passed)
    s.method = .finger
    precondition(s.fingerprint == .passed && s.idleSeconds == 180 && s.micAllowed)
    s.signal(.failed, temporary: true)
    s.signal(.pending)
    s.indicateVoice(.failed, finished: true)
    s.indicateVoice(.pending)
    RunLoop.main.run(until: Date().addingTimeInterval(2.1))
    precondition(s.fingerprint == .pending && s.voiceLight == .pending)
    s.stop()
    precondition(s.fingerprint == .idle)
    print("PASS fingerprint signals, session continuity and stale timer")
    s.method = .protected
    precondition(s.usesVoiceIcon && !s.usesFingerprintIcon && s.voiceLight == .idle)
    s.method = .both
    precondition(s.usesVoiceIcon && s.usesFingerprintIcon)
    s.signal(.passed)
    s.indicateVoice(.failed, finished: true)
    precondition(s.voiceLight == .failed && s.fingerprint == .passed)
    RunLoop.main.run(until: Date().addingTimeInterval(2.1))
    precondition(s.voiceLight == .idle && s.fingerprint == .passed)
    s.stop()
    s.method = .finger
    print("PASS voice status, independent paired colors and idle reset")
    func error(_ code: LAError.Code) -> NSError {
      NSError(domain: LAError.errorDomain, code: code.rawValue)
    }
    precondition(TouchState.classify(error(.biometryNotEnrolled)) == .missing)
    precondition(TouchState.classify(error(.biometryNotAvailable)) == .unavailable)
    precondition(TouchState.classify(error(.passcodeNotSet)) == .noPassword)
    precondition(TouchState.failure(error(.userCancel)).contains("取消"))
    precondition(TouchState.failure(error(.authenticationFailed)).contains("未匹配"))
    precondition(TouchState.classify(NSError(domain: "Other", code: -8)) != .locked)
    s.page = 5
    s.updateTouch(.ready)
    s.updateTouch(.classify(error(.biometryLockout)))
    precondition(!s.touchAvailable && s.touchState.detail.contains("登录密码"))
    s.updateTouch(.ready)
    precondition(
      s.touchAvailable && s.status == "Touch ID 可用" && s.authContext == nil && !s.busy
        && s.relay == .off)
    s.page = 2
    print("PASS Touch ID errors, lockout and silent recovery")
    s.input = ""
    s.output = ""
    s.method = .finger
    precondition(!s.hasRoute && !s.canChoose(.finger))
    let button = NSButton(frame: NSRect(x: 0, y: 0, width: 30, height: 22))
    s.statusChanged = { [weak s] in if let s { MenuSignal(s).paint(button) } }
    for state in [Fingerprint.idle, .pending, .passed, .failed, .idle] {
      s.signal(state)
      precondition(button.image === state.waveform && button.image?.isTemplate == false)
      precondition(button.toolTip?.contains(state.rawValue) == true)
    }
    s.method = .both
    s.signal(.pending)
    s.indicateVoice(.failed)
    precondition(button.image === Fingerprint.pending.waveform)
    s.signal(.passed)
    precondition(button.image === Fingerprint.failed.waveform)
    s.statusChanged = nil
    s.stop()
    s.method = .finger
    print("PASS single audio waveform and dual-mode status")
    s.inputs = [Device(id: "mic", name: "MacBook Pro 麦克风")]
    s.outputs = [Device(id: "sink", name: "BlackHole 2ch")]
    s.input = "mic"
    s.output = "sink"
    s.touchState = .locked
    precondition(!Relay.methods.contains(where: s.canChoose))
    s.touchState = .ready
    precondition(s.canChoose(.finger) && !s.canChoose(.both) && !s.canChoose(.protected))
    s.choose(.finger)
    precondition(!s.busy && s.method == .finger)
    s.choose(.finger)
    precondition(s.method == .finger && s.relay == .off && s.pipe == nil && s.authContext == nil)
    print("PASS choosing fingerprint only does not start the microphone")
    let audio = try Data(contentsOf: URL(fileURLWithPath: "synthetic.f32")).withUnsafeBytes {
      Array($0.bindMemory(to: Float.self))
    }
    let models = try Models(".")
    let voice = models.embed(Array(audio.prefix(64000)))
    precondition(voice.count == 192)
    s.threshold = 0.4
    s.adaptive = true
    s.shortCommands = true
    func run(_ choice: Relay, _ allow: Bool, _ expected: Bool) {
      TestTouch.approve = allow
      let old = s.pipe
      s.selectRoute(choice, simulated: true)
      precondition(s.relay == choice && s.pipe != nil && s.pipe !== old)
      // The microphone opens without a prior Touch ID prompt.
      precondition(!s.testingTouch && s.authContext == nil)
      if let old {
        precondition(
          old.process == nil && old.fifo.isEmpty && old.leftover.isEmpty && !old.sendAudio)
      }
      let p = s.pipe!
      let audible = p.worker.sync {
        var count = 0
        for i in stride(from: 0, to: audio.count + 64000, by: 512) {
          let x =
            i + 512 <= audio.count ? Array(audio[i..<i + 512]) : Samples(repeating: 0, count: 512)
          if p.process!(x).contains(where: { $0 != 0 }) { count += 1 }
        }
        return count > 0
      }
      print(choice.rawValue, allow, audible)
      precondition(audible == expected)
      p.leftover = [1]
      p.fifo = [[1]]
      if choice.needsTouch && allow {
        s.signal(.passed)
        precondition(s.canLockNow && s.compactStatus.hasPrefix("已授权 · "))
        s.lockNow()
        precondition(s.pipe === p && s.relay == choice && p.sendAudio && p.process != nil)
        precondition(
          !s.canLockNow && s.compactStatus == "已锁定" && p.leftover.isEmpty && p.fifo.isEmpty)
        precondition(s.authContext == nil && !p.touch!.waiting && !p.touch!.unlocked)
        var requests = 0
        p.worker.sync {
          let stream = p.touch!
          stream.request = { [weak stream] ticket in
            requests += 1
            stream?.resolve(ticket, false)
          }
          for i in stride(from: 0, to: audio.count - 512, by: 512) {
            let out = p.process!(Array(audio[i..<i + 512]))
            precondition(!out.contains(where: { $0 != 0 }))
          }
        }
        precondition(requests > 0)
        print(
          "PASS manual lock keeps microphone, flushes buffers and requires new approval",
          choice.rawValue)
      }
    }
    run(.finger, false, false)
    s.profile = voice
    run(.protected, false, true)
    run(.both, false, false)
    run(.finger, true, true)
    run(.both, true, true)
    run(.protected, false, true)
    s.profile = voice.map { -$0 }
    run(.both, true, false)
    TestTouch.unavailable = true
    s.selectRoute(.finger, simulated: true)
    precondition(!s.busy && s.pipe == nil && s.relay == .off)
    print("PASS routing, switching, rejection and unavailable Touch ID")
  }
}
