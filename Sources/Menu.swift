import Combine
import SwiftUI

// The icon and the dropdown read the same state. Redraw independently of
// the SwiftUI main window, including when the window is closed.
struct MenuSignal: Equatable {
  let finger: Fingerprint?
  let voice: Fingerprint?
  let fallback: String
  init(_ s: StateModel) {
    finger = s.usesFingerprintIcon ? s.fingerprint : nil
    voice = s.usesVoiceIcon ? s.voiceLight : nil
    fallback = s.menuIcon
  }
  var title: String {
    var parts = ["Skydive ID"]
    if let finger { parts.append("指纹 " + finger.rawValue) }
    if let voice { parts.append("声纹 " + voice.voiceLabel) }
    return parts.joined(separator: " · ")
  }
  var image: NSImage? {
    // One waveform. In dual mode, show speaker matching once Touch ID passes.
    if let finger, voice == nil || (finger != .idle && finger != .passed) {
      return finger.waveform
    }
    return (voice ?? .idle).waveform
  }
  func paint(_ button: NSButton) {
    button.imagePosition = .imageOnly
    button.imageScaling = .scaleNone
    button.contentTintColor = nil
    button.image = image
    button.toolTip = title
    button.setAccessibilityLabel(title)
    button.needsDisplay = true
    button.displayIfNeeded()
  }
}

final class MenuController: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private var item: NSStatusItem?
  var model: StateModel?
  private var openMain: (() -> Void)?
  private var observation: AnyCancellable?
  private var previous: MenuSignal?
  private var queued = false
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func install(_ s: StateModel, open: @escaping () -> Void) {
    openMain = open
    guard item == nil else { return }
    model = s
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item = status
    let menu = NSMenu()
    menu.delegate = self
    menu.autoenablesItems = false
    status.menu = menu
    s.statusChanged = { [weak self] in self?.refresh() }
    observation = s.objectWillChange.sink { [weak self] _ in
      guard let self, !self.queued else { return }
      self.queued = true
      DispatchQueue.main.async {
        self.queued = false
        self.refresh()
      }
    }
    refresh()
  }
  private func refresh() {
    guard let model, let item, let button = item.button else { return }
    let signal = MenuSignal(model)
    guard previous != signal else { return }
    previous = signal
    item.length = 30
    signal.paint(button)
  }
  private var handlers = [() -> Void]()
  private var menuClock: Timer?
  private weak var statusRow: NSMenuItem?
  private weak var lockRow: NSMenuItem?
  private weak var cancelRow: NSMenuItem?
  private weak var voiceRow: NSMenuItem?
  private weak var promptRow: NSMenuItem?
  private func updateRows() {
    guard let s = model else { return }
    let title = s.compactStatus
    if statusRow?.title != title { statusRow?.title = title }
    lockRow?.isEnabled = s.canLockNow
    cancelRow?.isHidden = s.authContext == nil
    promptRow?.isEnabled = s.authContext == nil
    if let row = voiceRow {
      let text = "声纹 · " + s.voiceLight.voiceLabel
      if row.title != text { row.title = text }
    }
  }
  func menuWillOpen(_ menu: NSMenu) {
    menuClock?.invalidate()
    updateRows()
    let clock = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.updateRows() }
    menuClock = clock
    RunLoop.main.add(clock, forMode: .common)
    RunLoop.main.add(clock, forMode: .eventTracking)
  }
  func menuDidClose(_ menu: NSMenu) {
    menuClock?.invalidate()
    menuClock = nil
  }
  @objc private func invoke(_ sender: NSMenuItem) {
    guard handlers.indices.contains(sender.tag) else { return }
    let action = handlers[sender.tag]
    DispatchQueue.main.async { action() }
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    guard let s = model else { return }
    menu.removeAllItems()
    handlers.removeAll()
    func row(_ title: String, _ enabled: Bool = true, _ action: (() -> Void)? = nil) {
      let entry = NSMenuItem(
        title: title, action: action == nil ? nil : #selector(invoke(_:)), keyEquivalent: "")
      entry.isEnabled = enabled && action != nil
      if let action {
        entry.tag = handlers.count
        handlers.append(action)
        entry.target = self
      }
      menu.addItem(entry)
    }
    let version =
      Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    row("Skydive ID " + version)
    row(s.compactStatus)
    statusRow = menu.items.last
    if s.requireTouch && s.usesVoiceIcon {
      row("声纹 · " + s.voiceLight.voiceLabel)
      voiceRow = menu.items.last
    }
    if s.requireTouch {
      row("立即锁定", s.canLockNow) { s.lockNow() }
      lockRow = menu.items.last
    }
    if s.requireTouch || s.testingTouch {
      row("取消验证") { s.cancelRequest() }
      cancelRow = menu.items.last
    }
    menu.addItem(.separator())
    for choice in Relay.methods {
      row(choice.rawValue, s.canChoose(choice)) { s.selectRoute(choice) }
      if s.relay == choice { menu.items.last?.state = .on }
    }
    row("系统指纹提示", s.authContext == nil) {
      guard s.authContext == nil else { return }
      s.systemTouchPrompt.toggle()
    }
    promptRow = menu.items.last
    promptRow?.state = s.systemTouchPrompt ? .on : .off
    menu.addItem(.separator())
    row("关闭", s.canChoose(.off)) { s.selectRoute(.off) }
    if s.localBusy && !s.testingTouch { row("停止任务") { s.stop() } }
    row("打开主界面") { [weak self] in
      if !s.busy { s.refresh() }
      if !s.localBusy { s.page = s.micAllowed ? 2 : 6 }
      self?.openMain?()
    }
    row("退出") {
      s.stop()
      NSApp.terminate(nil)
    }
    updateRows()
  }
}
