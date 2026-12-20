import AppKit
import LocalAuthentication

enum Mock {
  static var callbacks: [(Bool, Error?) -> Void] = []
  static func submit(_ reply: @escaping (Bool, Error?) -> Void) { callbacks.append(reply) }
}
extension StateModel {
  func checkPrompt() {
    page = 2
    func run(_ seconds: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }
    var result: Bool?
    func start() {
      result = nil
      let ctx = LAContext()
      authContext = ctx
      signal(.preparing)
      authenticate(ctx, reason: "test") { ok, _ in
        result = ok
        self.cancelTouch()
      }
    }
    precondition(touchHost == nil && systemTouchPrompt)
    do {
      let mini = MiniTouchPanel(in: NSRect(x: 0, y: 0, width: 1440, height: 900))
      precondition(mini.frame.size == NSSize(width: 48, height: 48))
      precondition(mini.host.bounds.width == 36 && mini.host.window === mini)
      precondition(mini.styleMask.contains(.titled) == false && mini.canBecomeKey)
      precondition(mini.contentView?.subviews.count == 1 && mini.host.subviews.isEmpty)
      for value in Fingerprint.allCases { mini.paint(value) }
      print("PASS text-free mini panel size and states")
    }
    start()
    let token = signalID
    run(0.15)
    precondition(
      fingerprint == .pending && Mock.callbacks.count == 1 && signalID == token && authIcon == nil)
    Mock.callbacks[0](false, NSError(domain: LAError.errorDomain, code: -1))
    run(0.15)
    precondition(Mock.callbacks.count == 2 && result == nil && signalID == token)
    Mock.callbacks[1](true, nil)
    run(0.15)
    precondition(result == true && authContext == nil)
    precondition(miniTouch == nil)
    start()
    run(0.15)
    cancelRequest()
    Mock.callbacks[2](true, nil)
    run(0.15)
    precondition(result == false)
    print("PASS default system submission, orange, retry, approval and cancellation")
  }
}
@main struct Check {
  @MainActor static func main() {
    _ = NSApplication.shared
    StateModel(
      testURL: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
        UUID().uuidString)
    ).checkPrompt()
  }
}
