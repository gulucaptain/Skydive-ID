import SwiftUI

@main struct SkydiveID: App {
  init() {
    if CommandLine.arguments.contains("--self-test") {
      do {
        let m = try Models(Bundle.main.resourcePath!)
        let x = (0..<24000).map { Float(sin(Double($0) * 0.087) * 0.08) }
        guard m.embed(x).count == 192, !m.speech(Samples(repeating: 0, count: 512)) else { exit(2) }
        print(Panel.localLabel)
        print("Skydive ID: ERes2NetV2 and Silero loaded, 192 dimensions")
        exit(0)
      } catch {
        print(error)
        exit(1)
      }
    }
  }
  @NSApplicationDelegateAdaptor(MenuController.self) var controller
  @StateObject var s = StateModel()
  @Environment(\.openWindow) var open
  var body: some Scene {
    Window("Skydive ID", id: "main") {
      Panel(s: s).onAppear {
        controller.install(s) { [open] in
          open(id: "main")
          NSApp.activate()
        }
      }
    }.windowResizability(.contentSize).windowStyle(.hiddenTitleBar)
  }
}
