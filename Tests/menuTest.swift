import AppKit

// Linked only by the routing tests. Check the real NSMenu and its live timer with a simulated clock.
extension MenuController {
  @MainActor func checkAuthorizationMenu() {
    let s = StateModel(
      testURL: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
        UUID().uuidString))
    model = s
    let menu = NSMenu()
    menu.autoenablesItems = false
    let p = Pipe()
    var time = 20.0
    let stream = TouchStream(idle: 180, now: { time })
    s.mode = Relay.finger.action
    s.pipe = p
    p.touch = stream
    stream.request = { [weak stream] t in stream?.resolve(t, true) }
    menuNeedsUpdate(menu)
    let lockRow = menu.item(withTitle: "立即锁定")
    let statusRow = menu.items[1] as NSMenuItem?
    precondition(lockRow?.isEnabled == false && statusRow?.title == "已锁定")
    stream.begin(1)
    s.signal(.passed)
    menuWillOpen(menu)
    precondition(statusRow?.title == "已授权 · 3:00" && lockRow?.isEnabled == true)
    time += 24
    RunLoop.main.run(until: Date().addingTimeInterval(0.45))
    precondition(statusRow?.title == "已授权 · 2:36")
    stream.observe(true)
    RunLoop.main.run(until: Date().addingTimeInterval(0.45))
    precondition(statusRow?.title == "已授权 · 3:00")
    _ = perform(lockRow!.action!, with: lockRow!)
    RunLoop.main.run(until: Date().addingTimeInterval(0.45))
    precondition(!s.canLockNow && statusRow?.title == "已锁定" && lockRow?.isEnabled == false)
    precondition(s.pipe === p && !stream.unlocked && !stream.waiting)
    menuDidClose(menu)

    s.stop()
    print("PASS menu live timer 3:00 -> 2:36 -> 3:00, lock command and disabled state")
  }
}
