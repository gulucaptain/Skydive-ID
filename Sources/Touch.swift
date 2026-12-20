import LocalAuthentication
import LocalAuthenticationEmbeddedUI
import SwiftUI

struct TouchHost: NSViewRepresentable {
  let model: StateModel
  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    model.touchHost = view
    return view
  }
  func updateNSView(_ view: NSView, context: Context) {
    if view.window != nil { model.touchHost = view }
  }
}

final class MiniTouchPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
  private let previous = NSWorkspace.shared.frontmostApplication
  private let disc = NSView(frame: NSRect(x: 0, y: 0, width: 48, height: 48))
  let host = NSView(frame: NSRect(x: 6, y: 6, width: 36, height: 36))
  var cancel: (() -> Void)?
  init(in f: NSRect) {
    super.init(
      contentRect: NSRect(x: f.maxX - 60, y: f.maxY - 58, width: 48, height: 48),
      styleMask: [.borderless], backing: .buffered, defer: false)
    isReleasedWhenClosed = false
    isFloatingPanel = true
    level = .floating
    hidesOnDeactivate = false
    collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    animationBehavior = .none
    appearance = NSAppearance(named: .darkAqua)
    disc.wantsLayer = true
    disc.layer?.cornerRadius = 24
    disc.layer?.backgroundColor = NSColor(white: 0.09, alpha: 0.96).cgColor
    disc.layer?.borderWidth = 3
    contentView = disc
    disc.addSubview(host)
    paint(.preparing)
  }
  func paint(_ value: Fingerprint) {
    disc.layer?.borderColor = value.color.cgColor
    disc.setAccessibilityLabel("Skydive ID · " + value.rawValue)
  }
  func present() {
    if NSApp.isHidden { NSApp.unhideWithoutActivation() }
    makeKeyAndOrderFront(nil)
    if !NSApp.isActive { NSApp.activate() }
  }
  override func cancelOperation(_ sender: Any?) { cancel?() }
  func dismiss(_ result: Fingerprint? = nil) {
    cancel = nil
    let restore = isKeyWindow && NSApp.isActive
    if let result {
      paint(result)
      let mark = NSImageView(frame: host.bounds)
      mark.image = NSImage(
        systemSymbolName: result == .passed ? "checkmark" : "xmark", accessibilityDescription: nil)
      mark.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
      mark.contentTintColor = result.color
      host.addSubview(mark)
      ignoresMouseEvents = true
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { self.orderOut(nil) }
    } else {
      orderOut(nil)
    }
    if restore, let previous, !previous.isTerminated,
      previous.processIdentifier != ProcessInfo.processInfo.processIdentifier
    {
      previous.activate(options: [])
    }
  }
}

// Embedded mode requires a visible, focused Apple authentication view.
enum EmbeddedTouch {
  static let focusTimeout: Double = 5
  static func mayRetry(_ error: Error?, alreadyRetried: Bool) -> Bool {
    guard !alreadyRetried, let e = error as NSError?, e.domain == LAError.errorDomain else {
      return false
    }
    return e.code == LAError.Code.authenticationFailed.rawValue
  }
  static func ready(
    active: Bool, key: Bool, visible: Bool, occluded: Bool, hidden: Bool, area: NSRect
  ) -> Bool {
    active && key && visible && !occluded && !hidden && area.width >= 24 && area.height >= 24
  }
  static func ready(_ icon: NSView, in w: NSWindow) -> Bool {
    icon.window === w
      && ready(
        active: NSApp.isActive, key: w.isKeyWindow, visible: w.isVisible,
        occluded: !w.occlusionState.contains(.visible), hidden: icon.isHiddenOrHasHiddenAncestor,
        area: icon.visibleRect)
  }
}

extension StateModel {
  func cancelRequest() { abortAuthentication?() }
  func authenticate(_ ctx: LAContext, reason: String, completion: @escaping (Bool, String) -> Void)
  {
    guard authContext === ctx else { return }
    let finish: (Bool, String) -> Void = { [weak self, weak ctx] success, note in
      guard let self, let ctx, self.authContext === ctx else { return }
      completion(success, note)
    }
    abortAuthentication = { finish(false, "已取消指纹验证") }
    let system = systemTouchPrompt
    authPresentation = system ? "系统提示" : "页面内"
    if !system {
      let inline =
        touchHost.flatMap { host in host.window.map { EmbeddedTouch.ready(host, in: $0) } } ?? false
      if !inline || (page != 5 && page != 2) {
        guard
          let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
            ?? NSScreen.main
        else {
          finish(false, "没有可用屏幕")
          return
        }
        let panel = MiniTouchPanel(in: screen.visibleFrame)
        miniTouch = panel
        authPresentation = "迷你指纹窗"
        panel.cancel = abortAuthentication
        panel.present()
      }
    }
    @MainActor func attempt(_ context: LAContext, _ until: Double) {
      guard self.authContext === ctx, (self.retryContext ?? ctx) === context else { return }
      if !system {
        guard ProcessInfo.processInfo.systemUptime < until else {
          finish(false, "未发起验证：指纹窗口没有获得焦点")
          return
        }
        let host = self.miniTouch?.host ?? self.touchHost
        if let host, let w = host.window, EmbeddedTouch.ready(host, in: w),
          self.authIcon?.superview !== host
        {
          self.authIcon?.removeFromSuperview()
          let icon = LAAuthenticationView(context: context)
          self.authIcon = icon
          icon.frame = host.bounds
          icon.autoresizingMask = [.width, .height]
          host.addSubview(icon)
        }
        guard let icon = self.authIcon, icon.superview === host,
          let w = icon.window, EmbeddedTouch.ready(icon, in: w)
        else {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { attempt(context, until) }
          return
        }
      }
      let handleReply: @MainActor @Sendable (Bool, Error?) -> Void = { ok, error in
        guard self.authContext === ctx, (self.retryContext ?? ctx) === context else { return }
        if !ok, EmbeddedTouch.mayRetry(error, alreadyRetried: context !== ctx) {
          let next = LAContext()
          next.localizedFallbackTitle = ""
          next.touchIDAuthenticationAllowableReuseDuration = 0
          #if PROMPT_TESTS
            let state = TouchState.ready
          #else
            let state = TouchState.check(next)
          #endif
          guard state == .ready else {
            finish(false, state.detail)
            return
          }
          self.retryContext = next
          self.authIcon?.removeFromSuperview()
          self.authIcon = nil
          self.miniTouch?.paint(.preparing)
          self.fingerprint = .preparing
          self.statusChanged?()
          DispatchQueue.main.async {
            attempt(next, ProcessInfo.processInfo.systemUptime + EmbeddedTouch.focusTimeout)
          }
          return
        }
        let code = (error as NSError?).map { " (\($0.code))" } ?? ""
        finish(ok, ok ? "指纹验证通过" : TouchState.failure(error) + code)
      }
      #if PROMPT_TESTS
        Mock.submit { ok, error in
          DispatchQueue.main.async { handleReply(ok, error) }
        }
      #else
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) {
          ok, error in
          DispatchQueue.main.async { handleReply(ok, error) }
        }
      #endif
      // Preserve signalID so the audio worker can finish this same request.
      self.miniTouch?.paint(.pending)
      self.fingerprint = .pending
      let note = context === ctx ? "已发起验证，请轻触 Touch ID" : "指纹未匹配，请抬起手指再轻触一次"
      if self.testingTouch { self.status = note } else { self.touchNote = note }
      self.statusChanged?()
    }
    let until = ProcessInfo.processInfo.systemUptime + EmbeddedTouch.focusTimeout
    DispatchQueue.main.async { attempt(ctx, until) }
  }
}

enum TouchState: Equatable {
  case ready, locked, missing, unavailable, noPassword, unknown
  case other(String)
  var title: String {
    switch self {
    case .ready: return "Touch ID 可用"
    case .locked: return "Touch ID 已锁定"
    case .missing: return "尚未录入指纹"
    case .noPassword: return "需要设置登录密码"
    default: return "Touch ID 暂不可用"
    }
  }
  var detail: String {
    switch self {
    case .ready: return "直接使用当前 Mac 账户的指纹，无需重新录入。"
    case .locked: return "按 ⌃⌘Q 锁屏，用登录密码解锁 Mac。返回后会自动检查。"
    case .missing: return "请在「系统设置 → 触控 ID 与密码」中添加指纹，然后返回。"
    case .noPassword: return "请先在系统设置中设置 Mac 登录密码。"
    case .other(let code): return "Touch ID 暂不可用，请检查验证方式。系统错误：" + code
    default: return "请检查触控 ID 设备，或用登录密码解锁 Mac 后返回。应用会自动检查。"
    }
  }
  static func classify(_ error: NSError?) -> TouchState {
    guard let error else { return .unknown }
    if error.domain == LAError.errorDomain {
      switch LAError.Code(rawValue: error.code) {
      case .biometryLockout: return .locked
      case .biometryNotEnrolled: return .missing
      case .biometryNotAvailable: return .unavailable
      case .passcodeNotSet: return .noPassword
      default: break
      }
    }
    return .other("\(error.domain) (\(error.code))")
  }
  static func check(_ ctx: LAContext = LAContext()) -> TouchState {
    var error: NSError?
    guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
      return classify(error)
    }
    return ctx.biometryType == .touchID ? .ready : .unavailable
  }
  static func failure(_ error: Error?) -> String {
    guard let e = error as NSError? else { return "指纹验证未通过" }
    if e.domain == LAError.errorDomain {
      switch LAError.Code(rawValue: e.code) {
      case .userCancel, .userFallback: return "已取消指纹验证"
      case .systemCancel, .appCancel: return "指纹验证中断，请重试"
      case .authenticationFailed: return "指纹未匹配，请重试"
      default: break
      }
    }
    return classify(e).detail
  }
}

extension StateModel {
  func signal(_ value: Fingerprint, temporary: Bool = false) {
    signalID = UUID()
    if value == .passed || value == .failed {
      miniTouch?.dismiss(value)
      miniTouch = nil
    } else if value == .idle && authContext == nil {
      miniTouch?.dismiss()
      miniTouch = nil
    }
    fingerprint = value
    statusChanged?()
    if value == .passed { greenSince = ProcessInfo.processInfo.systemUptime }
    guard temporary else { return }
    let id = signalID
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
      guard let self, self.signalID == id else { return }
      self.signal(.idle)
    }
  }
  func updateTouch(_ state: TouchState) {
    guard state != touchState else { return }
    let previous = touchState
    touchState = state
    if page == 5 && !busy && previous != .unknown {
      status = state.title
    }
    if requireTouch && authContext == nil && state == .ready {
      touchNote = "Touch ID 已恢复，下一段仍需验证"
    }
  }
  func refreshTouch() {
    guard authContext == nil else { return }
    updateTouch(.check())
  }
  // Only checks Touch ID. It never opens the microphone or authorizes speech.
  func testTouch() {
    guard !busy, pendingRoute == nil else { return }
    let ctx = LAContext()
    updateTouch(.check(ctx))
    guard touchAvailable else {
      status = touchState.title
      signal(.failed, temporary: true)
      return
    }
    ctx.localizedFallbackTitle = ""
    ctx.touchIDAuthenticationAllowableReuseDuration = 0
    authContext = ctx
    testingTouch = true
    signal(.preparing)
    status = "正在准备指纹验证"
    let deadline = ProcessInfo.processInfo.systemUptime + 8
    let complete: (Bool, String) -> Void = { [weak self, weak ctx] ok, note in
      guard let self, let ctx, self.authContext === ctx else { return }
      let now = ProcessInfo.processInfo.systemUptime
      let valid = ok && now < deadline
      let result = now >= deadline ? "指纹验证超时" : note
      self.lastTouchResult = self.authPresentation + " · " + result
      self.cancelTouch(keepPanel: true)
      self.testingTouch = false
      self.status = result
      self.signal(valid ? .passed : .failed, temporary: true)
      self.refreshTouch()
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 8) { complete(false, "指纹验证超时") }
    authenticate(ctx, reason: "测试指纹，不开启麦克风", completion: complete)
  }
  func cancelTouch(keepPanel: Bool = false) {
    abortAuthentication = nil
    let old = authContext
    authContext = nil
    old?.invalidate()
    retryContext?.invalidate()
    retryContext = nil
    authIcon?.removeFromSuperview()
    authIcon = nil
    if !keepPanel {
      miniTouch?.dismiss()
      miniTouch = nil
    }
  }
  var authorizationSeconds: Int {
    guard requireTouch, fingerprint == .passed else { return 0 }
    return pipe?.touch?.secondsLeft ?? 0
  }
  var canLockNow: Bool { authorizationSeconds > 0 }
  var compactStatus: String {
    if testingTouch { return "测试指纹" }
    if pendingRoute != nil { return "正在连接" }
    if localBusy { return "处理中" }
    if relay == .off { return hasRoute ? "麦克风已关闭" : "请检查音频设备" }
    if relay == .direct { return "无验证转发" }
    if !requireTouch { return "声纹 · " + voiceLight.voiceLabel }
    let seconds = authorizationSeconds
    if seconds > 0 { return String(format: "已授权 · %d:%02d", seconds / 60, seconds % 60) }
    switch fingerprint {
    case .preparing: return "准备验证"
    case .pending: return "请轻触 Touch ID"
    default: break
    }
    for (key, label) in [
      ("超时", "验证超时"), ("取消", "已取消"), ("未匹配", "指纹未匹配"), ("中断", "验证中断"), ("未发起", "未发起验证"),
      ("已丢弃", "验证失败"),
    ] {
      if touchNote.contains(key) { return label }
    }
    return "已锁定"
  }
  func lockNow() {
    guard canLockNow, let p = pipe else { return }
    do { try p.revokeAuthorization() } catch {
      stop("音频输出重置失败，已关闭麦克风")
      return
    }
    cancelTouch()
    signal(.idle)
    indicateVoice(.idle)
    phase = .ready
    bufferMS = nil
    touchNote = "已锁定，下次说话时请验证指纹"
    lastTouchResult = "已手动锁定"
  }
  func setupTouch(_ p: Pipe) throws -> TouchStream {
    refreshTouch()
    guard touchAvailable else {
      throw Failure(touchState.detail)
    }
    let seconds = idleSeconds
    let stream = TouchStream(idle: Double(seconds))
    // The first approval and each subsequent speech frame renew the idle window.
    touchNote = "开始和 Skydive 对话时，请轻触 Touch ID"
    stream.locked = { [weak self, weak p] in
      DispatchQueue.main.async {
        guard let self, let p, self.pipe === p else { return }
        self.touchNote = "本次对话已结束，下次说话需验证指纹"
        self.signal(.idle)
      }
    }
    stream.request = { [weak self, weak p, weak stream] ticket in
      DispatchQueue.main.async {
        guard let self, let p, self.pipe === p, let stream else { return }
        self.cancelTouch()
        self.signal(.preparing)
        let requestID = self.signalID
        let ctx = LAContext()
        ctx.localizedFallbackTitle = ""
        ctx.touchIDAuthenticationAllowableReuseDuration = 0
        self.authContext = ctx
        self.authPresentation = "可用性检查"
        let finish: (Bool, String) -> Void = {
          [weak self, weak p, weak stream, weak ctx] ok, note in
          guard let self, let p, let ctx, self.pipe === p, self.authContext === ctx else { return }
          let presentation = self.authPresentation
          self.cancelTouch(keepPanel: true)
          p.worker.async { [weak stream, weak self, weak p] in
            guard let stream else { return }
            stream.resolve(ticket, ok)
            let accepted = ticket.allowed == true
            DispatchQueue.main.async {
              guard let self, let p, self.pipe === p, self.signalID == requestID else { return }
              let message = ok && !accepted ? "指纹验证已过期，已丢弃" : note
              self.lastTouchResult = presentation + " · " + message
              self.touchNote = message + (!accepted && seconds > 0 ? " · 停顿 2 秒后重试" : "")
              self.signal(accepted ? .passed : .failed, temporary: !accepted)
            }
          }
        }
        let remaining = ticket.deadline - ProcessInfo.processInfo.systemUptime
        guard remaining > 0 else {
          finish(false, "验证超时，已丢弃本段")
          return
        }
        self.updateTouch(.check(ctx))
        guard self.touchAvailable else {
          finish(false, "本段已丢弃。" + self.touchState.detail)
          return
        }
        let scope = seconds == 0 ? "本段语音" : "本次对话"
        self.touchNote = "正在准备指纹验证，请等图标变橙"
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining) {
          finish(false, "指纹验证超时，已丢弃本段")
        }
        self.authenticate(ctx, reason: "授权" + scope + "的语音") { [weak self] ok, note in
          let valid = ok && ProcessInfo.processInfo.systemUptime < ticket.deadline
          finish(
            valid,
            valid
              ? (seconds == 0 ? "本段指纹已通过 · 下段需重新验证" : "指纹已通过 · 连续 3 分钟无人说话后锁定")
              : "本段已丢弃。" + (ok ? "指纹验证超时" : note))
          if !valid { self?.refreshTouch() }
        }
      }
    }
    return stream
  }
}
