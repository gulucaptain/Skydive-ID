import AVFoundation
import LocalAuthentication
import SwiftUI

enum Relay: String, CaseIterable {
  case finger = "仅指纹"
  case protected = "仅声纹"
  case both = "指纹 + 声纹"
  case direct = "直接传输"
  case off = "关闭麦克风"
  static let methods: [Relay] = [.finger, .protected, .both]
  var needsTouch: Bool { self == .finger || self == .both }
  var needsVoice: Bool { self == .protected || self == .both }
  var icon: String {
    switch self {
    case .finger: return "touchid"
    case .protected: return "waveform"
    case .both: return "checkmark.shield.fill"
    case .direct: return "exclamationmark.triangle.fill"
    case .off: return "mic.slash.fill"
    }
  }
  var action: String { self == .off ? "" : rawValue }
}
enum TrialPhase: Equatable {
  case ready, checking, passing, passed, blocked, brief, weak, silent
}
final class StateModel: ObservableObject {
  let session = InputSession()
  @Published private(set) var voiceLight: Fingerprint = .idle
  private var voiceReset: DispatchWorkItem?
  var usesVoiceIcon: Bool {
    relay.needsVoice || mode == "测试"
      || (relay == .off && method.needsVoice && !localBusy && pendingRoute == nil)
  }
  func indicateVoice(_ state: Fingerprint, finished: Bool = false) {
    voiceReset?.cancel()
    voiceReset = nil
    if voiceLight != state {
      voiceLight = state
      statusChanged?()
    }
    guard finished else { return }
    let reset = DispatchWorkItem { [weak self] in self?.indicateVoice(.idle) }
    voiceReset = reset
    DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: reset)
  }
  let idleSeconds = 180
  private var lockObservers = [(NotificationCenter, NSObjectProtocol)]()
  private func observeLocks() {
    let workspace = NSWorkspace.shared.notificationCenter
    let notifications: [(NotificationCenter, Notification.Name)] = [
      (workspace, NSWorkspace.willSleepNotification),
      (workspace, NSWorkspace.screensDidSleepNotification),
      (workspace, NSWorkspace.sessionDidResignActiveNotification),
      (DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsLocked")),
    ]
    for (center, name) in notifications {
      let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        guard let self, self.busy || self.pendingRoute != nil else { return }
        self.stop("屏幕锁定或睡眠，麦克风已关闭")
      }
      lockObservers.append((center, token))
    }
  }
  @Published var routed = false
  @Published var confirmRestore = false
  private var quitObserver: NSObjectProtocol?
  deinit {
    for (center, token) in lockObservers { center.removeObserver(token) }
    if let quitObserver { NotificationCenter.default.removeObserver(quitObserver) }
  }
  func restoreInput() {
    guard !busy, !isolated else { return }
    let ok = session.restore()
    status = ok ? "已结束系统输入管理" : "原设备不可用，请在系统设置中检查输入"
    routed = InputSession.active(output)
  }
  @Published var inputs = [Device]()
  @Published var outputs = [Device]()
  @Published var input = ""
  @Published var output = ""
  @Published var status = "准备就绪"
  @Published var mode = ""
  @Published var profile = Samples()
  @Published var level = 0.0
  @Published var progress = 0.0
  @Published var score: Float?
  @Published var threshold = UserDefaults.standard.object(forKey: "limit-v2") as? Double ?? 0.50
  @Published var page = 2
  @Published var accepted = 0
  @Published var rejected = 0
  @Published var tooShort = 0
  @Published var phase: TrialPhase = .ready
  @Published var lastResult = "等待第一段语音"
  @Published var templates = [Samples]()
  @Published var positions = [String: Samples]()
  @Published var positionMic: String?
  @Published var slot = 0
  @Published var quality = "等待人声"
  @Published var enhanced = UserDefaults.standard.object(forKey: "distance-v1") as? Bool ?? true
  static let ranges = ["近距离 · 20–30 厘米", "办公距离 · 50–80 厘米", "远距离 · 1–2 米"]
  var sameMic: Bool { positions.isEmpty || positionMic == input }
  var distanceReady: Bool { sameMic && positions.count == 3 && enhanced && adaptive }
  func forgetDistances() {
    guard !busy else { return }
    do {
      try VoiceBank(main: profile, commands: templates).save(url)
      positions = [:]
      positionMic = nil
      status = "已移除三档补录，保留普通声纹与短指令"
    } catch { status = error.localizedDescription }
  }
  @Published var step = 0
  @Published var waiting = false
  @Published var adaptive = UserDefaults.standard.object(forKey: "adaptive-v1") as? Bool ?? true
  @Published var bufferMS: Int?
  @Published var shortCommands =
    UserDefaults.standard.object(forKey: "shortCommands-v2") as? Bool ?? true
  @Published var legacy = UserDefaults.standard.bool(forKey: "legacy")
  @Published var db = -100.0
  @Published var method: Relay = .protected
  @Published var touchState: TouchState = .unknown
  var touchAvailable: Bool { touchState == .ready }
  @Published var testingTouch = false
  var requireTouch: Bool { relay.needsTouch }
  @Published var touchNote = ""
  @Published var fingerprint: Fingerprint = .idle
  var signalID = UUID()
  var greenSince = 0.0
  var usesFingerprintIcon: Bool {
    requireTouch || testingTouch || fingerprint != .idle
      || (relay == .off && method.needsTouch && !localBusy)
  }
  weak var touchHost: NSView?
  @Published var systemTouchPrompt = true {
    didSet {
      if !isolated { UserDefaults.standard.set(systemTouchPrompt, forKey: "preferNativeTouchID") }
    }
  }
  var miniTouch: MiniTouchPanel?
  var authContext: LAContext?
  var retryContext: LAContext?
  var authIcon: NSView?
  @Published var lastTouchResult = ""
  var statusChanged: (() -> Void)?
  // System permissions are requested from the permissions page only.
  @Published var micAccess: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .audio)
  var micAllowed: Bool { isolated || micAccess == .authorized }
  var permissionsReady: Bool { micAllowed && !inputs.isEmpty && !output.isEmpty }
  func checkMicrophone() {
    let current = AVCaptureDevice.authorizationStatus(for: .audio)
    if current != micAccess { micAccess = current }
  }
  func requestMicrophone() {
    checkMicrophone()
    switch micAccess {
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .audio) { _ in
        DispatchQueue.main.async {
          self.checkMicrophone()
          self.status = self.micAllowed ? "麦克风权限已允许" : "未获得麦克风权限"
        }
      }
    case .authorized: status = "麦克风权限已允许"
    default:
      if let url = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
      {
        NSWorkspace.shared.open(url)
      }
      status = "请在系统设置中允许 Skydive ID 使用麦克风，返回后自动检查"
    }
  }
  var authPresentation = ""
  var abortAuthentication: (() -> Void)?
  var pipe: Pipe?, timer: Timer?, last = Date()
  @Published var generating = false
  var busy: Bool { waiting || pipe != nil || generating || testingTouch }
  private var job: UUID?
  let url: URL
  let isolated: Bool
  static let normalURL = FileManager.default.urls(
    for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(
      "VoiceFilter/eres2netv2-v1.json")
  init(testURL: URL? = nil) {
    url = testURL ?? Self.normalURL
    isolated = testURL != nil
    if !isolated {
      systemTouchPrompt =
        UserDefaults.standard.object(forKey: "preferNativeTouchID") as? Bool ?? true
      observeLocks()
      quitObserver = NotificationCenter.default.addObserver(
        forName: NSApplication.willTerminateNotification, object: nil, queue: .main
      ) { [weak self] _ in
        self?.stop()
        _ = self?.session.restore()
      }
    }
    input = UserDefaults.standard.string(forKey: "selectedMic") ?? ""
    output = UserDefaults.standard.string(forKey: "selectedSink") ?? ""
    refresh()
    if let a = try? JSONDecoder().decode(VoiceBank.self, from: Data(contentsOf: url)), a.valid {
      profile = a.main
      templates = a.commands
      positions = a.positions ?? [:]
      positionMic = a.microphone
    } else if FileManager.default.fileExists(
      atPath: url.deletingLastPathComponent().appendingPathComponent("profile.json").path)
    {
      status = "请录制新的个人声纹"
    }
    if let key = UserDefaults.standard.string(forKey: "auth-method"),
      let saved = Relay(rawValue: key), Relay.methods.contains(saved)
    {
      method = saved
    } else if UserDefaults.standard.bool(forKey: "touch-per-segment") {
      method = profile.isEmpty ? .finger : .both
    } else if profile.isEmpty && touchAvailable {
      method = .finger
    }
    if !isolated && !permissionsReady { page = 6 }
  }
  func refresh() {
    refreshTouch()
    if !isolated { checkMicrophone() }
    inputs = Device.list(true)
    outputs = VirtualMicrophone.devices()
    if !inputs.contains(where: { $0.id == input }) {
      input = inputs.first(where: { $0.id.contains("BuiltIn") })?.id ?? inputs.first?.id ?? ""
    }
    output = outputs.first?.id ?? ""
    routed = !isolated && InputSession.active(output)
  }
  func clearHistory() {
    phase = .ready
    bufferMS = nil
    accepted = 0
    rejected = 0
    tooShort = 0
    lastResult = "等待第一段语音"
    score = nil
  }
  func erase() {
    do {
      if FileManager.default.fileExists(atPath: url.path) {
        try FileManager.default.removeItem(at: url)
      }
      clearHistory()
      profile = []
      templates = []
      positions = [:]
      positionMic = nil
      status = "声纹已删除"
      score = nil
    } catch { status = error.localizedDescription }
  }
  @Published private(set) var pendingRoute: Relay?
  var relay: Relay {
    Relay.allCases.first { $0.action == mode } ?? .off
  }
  func ready(_ choice: Relay) -> Bool {
    (!choice.needsVoice || profile.count == 192) && (!choice.needsTouch || touchAvailable)
  }
  func choose(_ choice: Relay) {
    guard Relay.methods.contains(choice), !localBusy, !waiting else { return }
    if relay == .off { method = choice } else if canChoose(choice) { selectRoute(choice) }
  }
  var localBusy: Bool { busy && relay == .off && pendingRoute == nil }
  var menuIcon: String {
    if localBusy { return "waveform.circle.fill" }
    return pendingRoute == nil ? relay.icon : "hourglass"
  }
  var hasRoute: Bool { !input.isEmpty && !output.isEmpty && input != output }
  func canChoose(_ next: Relay) -> Bool {
    if next == .off { return relay != .off || pendingRoute != nil }
    return !localBusy && !waiting && hasRoute && relay != next && ready(next)
  }
  func selectRoute(_ next: Relay, simulated: Bool = false) {
    guard !localBusy else { return }
    if next == .off {
      stop("麦克风已关闭")
      return
    }
    guard next != relay, !waiting else { return }
    guard ready(next) else {
      status = "请先检查指纹或注册声纹"
      return
    }
    // A route change always destroys the old queues before starting another.
    stop("麦克风已关闭")
    page = 2
    if Relay.methods.contains(next) { method = next }
    // Fingerprint modes open the microphone first. Touch ID is requested
    // when a conversation starts, inside the audio session.
    startRoute(next, simulated: simulated)
  }
  func startRoute(_ next: Relay, simulated: Bool = false) {
    guard !busy, relay == .off, method == next || next == .direct else { return }
    guard hasRoute else {
      stop("请检查麦克风和虚拟音频设备")
      return
    }
    pendingRoute = next
    if simulated && isolated { begin(next.action, simulated: true) } else { start(next.action) }
  }
  private var requestID: UUID?
  func stop(_ msg: String = "已停止") {
    signal(.idle)
    cancelTouch()
    indicateVoice(.idle)
    phase = .ready
    testingTouch = false
    touchNote = ""
    pendingRoute = nil
    requestID = nil
    job = nil
    generating = false
    timer?.invalidate()
    timer = nil
    let old = pipe
    pipe = nil
    old?.stop()
    mode = ""
    status = msg
    level = 0
    db = -100
    progress = 0
    waiting = false
  }
  func start(_ action: String) {
    guard !busy else { return }
    if !isolated { checkMicrophone() }
    guard micAllowed else {
      stop("请先在「权限」页允许麦克风")
      page = 6
      return
    }
    let token = UUID()
    requestID = token
    waiting = true
    status = "正在准备麦克风"
    score = nil
    AVCaptureDevice.requestAccess(for: .audio) { ok in
      DispatchQueue.main.async {
        guard self.requestID == token else { return }
        guard ok else {
          self.stop("语音转发需要麦克风权限，请在系统设置中允许")
          return
        }
        if self.pendingRoute != nil {
          let uid = self.output
          guard self.session.connect(uid) else {
            self.stop("无法切换系统输入，请刷新音频设备")
            return
          }
          self.status = "正在连接系统输入"
          self.waitForInput(uid, action, token, 20)
        } else {
          self.requestID = nil
          self.begin(action)
        }
      }
    }
  }
  private func waitForInput(_ uid: String, _ action: String, _ token: UUID, _ remaining: Int) {
    guard requestID == token else { return }
    if InputSession.active(uid) {
      requestID = nil
      routed = true
      begin(action)
      return
    }
    guard remaining > 0 else {
      stop("系统输入未切换，未开启转发")
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
      self?.waitForInput(uid, action, token, remaining - 1)
    }
  }
  // All capture callbacks have returned before the first embedding is computed.
  func finalize(_ p: Pipe, model: Models, pcm: Samples, commands: [Samples]?, floor: Float) {
    guard pipe === p else { return }
    let token = UUID()
    job = token
    generating = true
    progress = 1
    level = 0
    db = -100
    timer?.invalidate()
    timer = nil
    pipe = nil
    p.stop()
    status = commands == nil ? "正在生成声纹" : "正在保存短指令"
    let current = profile
    let old = positions
    let mic = positionMic
    let words = templates
    let source = input
    let index = mode == "距离补录" ? slot : nil
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let result = Result<VoiceBank, Error> {
        if let index = index {
          var updated = old
          updated[String(index)] = try Acoustics.enroll(
            pcm, model: model, owner: current, noise: floor)
          return VoiceBank(main: current, commands: words, positions: updated, microphone: source)
        }
        if let commands = commands {
          return VoiceBank(main: current, commands: commands, positions: old, microphone: mic)
        }
        guard pcm.count >= 192000 else { throw Failure("有效语音不足，请重试") }
        let vs = (0..<3).map { i in model.embed(Array(pcm[i * 64000..<(i + 1) * 64000])) }
        guard vs.allSatisfy({ $0.count == model.dim }),
          dot(vs[0], vs[1]) > 0.25, dot(vs[1], vs[2]) > 0.25, dot(vs[0], vs[2]) > 0.25
        else {
          throw Failure("三段声音差异较大，请在安静环境重新录制")
        }
        return VoiceBank(
          main: unit(vs.reduce(Samples(repeating: 0, count: model.dim)) { zip($0, $1).map(+) }),
          commands: [])
      }
      DispatchQueue.main.async {
        guard let self = self, self.job == token else { return }
        do {
          let bank = try result.get()
          try bank.save(self.url)
          let saved = try JSONDecoder().decode(VoiceBank.self, from: Data(contentsOf: self.url))
          guard saved.valid, saved.main == bank.main, saved.commands == bank.commands,
            saved.positions == bank.positions, saved.microphone == bank.microphone
          else { throw Failure("保存校验失败，请重新注册") }
          self.profile = saved.main
          self.templates = saved.commands
          self.positions = saved.positions ?? [:]
          self.positionMic = saved.microphone
          if let index = index {
            self.stop("已保存" + Self.ranges[index] + "（" + String(self.positions.count) + "/3）")
            self.page = 0
            return
          }
          if commands != nil {
            self.shortCommands = true
            if !self.isolated { UserDefaults.standard.set(true, forKey: "shortCommands-v2") }
          }
          self.stop(commands == nil ? "普通声纹已保存" : "已保存 6 组短词")
          if commands == nil && self.method != .both { self.method = .protected }
          self.page = 1
        } catch { self.stop(error.localizedDescription) }
      }
    }
  }
  func begin(_ action: String, simulated: Bool = false) {
    pendingRoute = nil
    let next = Relay.allCases.first { $0.action == action } ?? .off
    let direct = next == .direct || next == .finger
    let supplement = action == "距离补录"
    let p = Pipe()
    let enroll = action == "注册" || supplement
    let route = next != .off
    let train = action == "录短词"
    clearHistory()
    quality = "等待人声"
    step = 0
    pipe = p
    mode = action
    waiting = false
    last = Date()
    let source = input
    let dest = output
    do {
      let availableInputs = simulated ? inputs : Device.list(true)
      let availableOutputs = simulated ? outputs : Device.list(false)
      guard (!route && simulated) || availableInputs.contains(where: { $0.id == source }),
        !route || (hasRoute && availableOutputs.contains(where: { $0.id == dest }))
      else { throw Failure("设备不可用，已关闭。请刷新设备。") }
      p.fail = { [weak self, weak p] msg in
        DispatchQueue.main.async {
          if let self = self, let p = p, self.pipe === p { self.stop(msg) }
        }
      }
      #if ROUTE_TESTS
        let touch = next.needsTouch ? try TestTouch.open() : nil
      #else
        let touch = next.needsTouch ? try setupTouch(p) : nil
      #endif
      p.touch = touch
      if direct {
        let detector = next.needsTouch ? try Models(Bundle.main.resourcePath!) : nil
        p.resetSpeech = { if let detector { SherpaOnnxVoiceActivityDetectorReset(detector.vad) } }
        p.adaptive = true
        var frames = 0
        p.process = { [weak self, weak p] frame in
          frames += 1
          let talking = detector?.speech(frame.map { min(1, max(-1, $0 * 4)) }) ?? false
          let result = touch?.direct(frame, talking) ?? frame
          if frames % 3 == 0 {
            let db = 20 * log10(max(0.00001, Double(Acoustics.level(frame))))
            DispatchQueue.main.async {
              guard let self = self, let p = p, self.pipe === p else { return }
              self.last = Date()
              self.db = db
              self.level = min(1, max(0, (db + 80) / 72))
            }
          }
          return result
        }
      } else {
        guard !supplement || (sameMic && profile.count == 192 && (0..<3).contains(slot)) else {
          throw Failure("请使用原录制麦克风")
        }
        let m = try Models(Bundle.main.resourcePath!)
        guard enroll || profile.count == m.dim else { throw Failure("请先注册声纹") }
        let g = Gate(m, enroll ? [] : profile, Float(threshold), shortCommands: shortCommands)
        g.onSegment = touch?.begin
        g.adaptive = adaptive && !train && !enroll
        if supplement { g.enrollmentGoal = 128000 }
        if distanceReady && g.adaptive {
          g.distances = (0..<3).compactMap { positions[String($0)] }
        }
        p.adaptive = g.adaptive
        if train { g.training = CommandTraining() }
        g.templates = templates
        var count = 0
        var finished = false
        var silent = 0
        var missed = 0
        var recent = 0.0
        var hits = 0
        var blocks = 0
        if touch != nil {
          p.resetSpeech = {
            g.endAuthorization()
            hits = 0
            blocks = 0
            SherpaOnnxVoiceActivityDetectorReset(m.vad)
          }
        }
        p.process = { [weak self, weak p] frame in
          if finished { return Samples(repeating: 0, count: 512) }
          let rms = Double(sqrt(dot(frame, frame) / 512))
          recent = max(rms, recent * 0.89)
          silent = rms < 0.0001 ? silent + 1 : 0
          if touch?.observe(false) == true {
            g.endAuthorization()
            hits = 0
            blocks = 0
            DispatchQueue.main.async {
              if let self, let p, self.pipe === p { self.indicateVoice(.idle) }
            }
          }
          let wasActive = g.active
          let y = g.step(frame)
          count += 1
          if touch?.observe(g.active) == true {
            g.endAuthorization()
            hits = 0
            blocks = 0
            DispatchQueue.main.async {
              if let self, let p, self.pipe === p { self.indicateVoice(.idle) }
            }
          }
          let result = touch?.output(y, g.outputID) ?? y
          if !enroll && !train {
            if g.active && !wasActive {
              DispatchQueue.main.async {
                guard let self = self, let p = p, self.pipe === p else { return }
                self.phase = .checking
                self.indicateVoice(.pending)
                self.bufferMS = nil
              }
            }
            if g.verdict == 1 {
              if hits == 0 {
                let ms = (g.initialLag ?? 51) * 32
                DispatchQueue.main.async {
                  guard let self = self, let p = p, self.pipe === p else { return }
                  self.bufferMS = ms
                }
              }
              hits += 1
            }
            if g.verdict == 0 { blocks += 1 }
            if g.active && g.verdict != -1 {
              let live: TrialPhase = g.verdict == 1 ? .passing : .checking
              DispatchQueue.main.async {
                guard let self = self, let p = p, self.pipe === p else { return }
                if self.phase != live { self.phase = live }
                self.indicateVoice(live == .passing ? .passed : .failed)
              }
            }
            if wasActive && !g.active {
              let passed = hits > 0
              let brief = hits + blocks == 0
              let result = brief ? "过短 · 请说完整些" : (passed ? "放行" : "拦截")
              let detail =
                result + (g.recovered ? " · 多距离复核" : "")
                + (g.score.map { String(format: "  ·  末次 %.3f", $0) } ?? "")
              hits = 0
              blocks = 0
              DispatchQueue.main.async {
                guard let self = self, let p = p, self.pipe === p else { return }
                if !passed { self.bufferMS = nil }
                self.phase = brief ? .brief : (passed ? .passed : .blocked)
                self.indicateVoice(passed ? .passed : .failed, finished: true)
                self.lastResult = detail
                if brief {
                  self.tooShort += 1
                } else if passed {
                  self.accepted += 1
                } else {
                  self.rejected += 1
                }
              }
            }
          }
          missed = g.active ? 0 : missed + 1
          if (g.training?.complete == true) || (enroll && g.enrollment.count >= g.enrollmentGoal) {
            finished = true
            p?.seal()
            let pcm = g.enrollment
            let commands = g.training?.templates
            let noise = g.noise
            DispatchQueue.main.async {
              guard let self = self, let p = p else { return }
              self.finalize(p, model: m, pcm: pcm, commands: commands, floor: noise)
            }
          } else if count % 3 == 0 {
            let dbVal = 20 * log10(max(0.00001, recent))
            let l = min(1, max(0, (dbVal + 80) / 72))
            let f = Double(g.enrollment.count) / Double(g.enrollmentGoal)
            let s = g.score
            let d = g.decision
            let qualityText = g.quality
            let msg: String
            let index = g.training?.count ?? 0
            let warning: TrialPhase? =
              !g.active && missed > 94 ? (silent > 62 ? .silent : (dbVal < -56 ? .weak : nil)) : nil
            if let trainer = g.training {
              if g.active {
                msg = "正在采集，请说完后停顿"
              } else if missed > 180 && silent > 120 {
                msg = "无输入，请检查麦克风"
              } else {
                msg = trainer.hint
              }
            } else if silent > 62 {
              msg = "无信号，请打开机盖或检查麦克风"
            } else if g.active {
              msg = enroll ? "检测到人声，正在采集" : d
            } else if missed > 94 && dbVal < -56 {
              msg = "输入偏弱，请靠近麦克风"
            } else if missed > 94 {
              msg = "未检测到人声，请连续说一句话"
            } else {
              msg = enroll ? "等待人声" : d
            }
            DispatchQueue.main.async {
              guard let self = self, let p = p, self.pipe === p else { return }
              self.last = Date()
              self.progress = f
              self.level = l
              self.score = s
              self.quality = qualityText
              self.step = index
              self.db = dbVal
              self.status = msg
              if self.mode == "测试", self.accepted + self.rejected + self.tooShort == 0,
                [.ready, .silent, .weak].contains(self.phase), self.phase != (warning ?? .ready)
              {
                self.phase = warning ?? .ready
              }
            }
          }
          return result
        }
        p.registering = enroll || train
      }
      if !isolated {
        UserDefaults.standard.set(source, forKey: "selectedMic")
        UserDefaults.standard.set(dest, forKey: "selectedSink")
        UserDefaults.standard.set(shortCommands, forKey: "shortCommands-v2")
        UserDefaults.standard.set(threshold, forKey: "limit-v2")
        UserDefaults.standard.set(legacy, forKey: "legacy")
      }
      if simulated {
        p.sendAudio = route
        return
      }
      try p.start(input: source, output: route ? dest : nil, legacy: legacy)
      if Relay.methods.contains(next) && !isolated {
        UserDefaults.standard.set(next.rawValue, forKey: "auth-method")
      }
      status = next == .direct ? "正在转发全部声音" : "等待说话"
      timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
        guard let self = self else { return }
        if route && !InputSession.active(dest) {
          self.routed = false
          self.stop("系统输入已改变，请停止 Skydive 监听并检查输入")
          return
        }
        if Date().timeIntervalSince(self.last) > 4
          || !Device.list(true).contains(where: { $0.id == source })
          || (route && !Device.list(false).contains(where: { $0.id == dest }))
        {
          self.stop("音频中断，请刷新设备后重试")
        }
      }
    } catch { stop(error.localizedDescription) }
  }
}
