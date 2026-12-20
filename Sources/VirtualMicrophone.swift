import CoreAudio
import SwiftUI

enum VirtualMicrophone {
  static let uid = "local.voicefilter.SkydiveMic.device"
  static let name = "Skydive Mic"
  static func devices() -> [Device] {
    Device.list(false).filter(matches).sorted { $0.id == uid && $1.id != uid }
  }
  static func isStereo(_ name: String) -> Bool {
    name.lowercased().filter { !$0.isWhitespace } == "blackhole2ch"
  }
  static func matches(_ d: Device) -> Bool {
    (d.id == uid && d.name == name) || (d.id == "BlackHole2ch_UID" && isStereo(d.name))
  }
}
enum SystemMic {
  static var property: AudioObjectPropertyAddress {
    .init(
      mSelector: kAudioHardwarePropertyDefaultInputDevice, mScope: kAudioObjectPropertyScopeGlobal,
      mElement: 0)
  }
  static func current() -> AudioDeviceID {
    var p = property
    var id: AudioDeviceID = 0
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    return AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject), &p, 0, nil, &size, &id) == 0 ? id : 0
  }
  static func set(_ id: AudioDeviceID) -> Bool {
    var p = property
    var value = id
    return id != 0
      && AudioObjectSetPropertyData(
        AudioObjectID(kAudioObjectSystemObject), &p, 0, nil,
        UInt32(MemoryLayout<AudioDeviceID>.size), &value) == 0
  }
}

// Keep silence on Stop. Only restore a default this session actually replaced.
final class InputSession {
  private(set) var original: String?
  private(set) var target: String?
  func connect(
    _ uid: String, devices: [Device], current: AudioDeviceID, set: (AudioDeviceID) -> Bool
  ) -> Bool {
    guard current != 0, let old = devices.first(where: { $0.objectID == current }),
      let sink = devices.first(where: { $0.id == uid && VirtualMicrophone.matches($0) })
    else { return false }
    if old.id == uid { return true }
    guard set(sink.objectID) else { return false }
    original = old.id
    target = uid
    return true
  }
  func restore(devices: [Device], current: AudioDeviceID, set: (AudioDeviceID) -> Bool) -> Bool {
    guard let target, let original else { return true }
    guard let active = devices.first(where: { $0.objectID == current }) else { return false }
    if active.id == target {
      guard let old = devices.first(where: { $0.id == original }), set(old.objectID) else {
        return false
      }
    }
    self.target = nil
    self.original = nil
    return true
  }
  func connect(_ uid: String) -> Bool {
    connect(
      uid, devices: Device.list(true, includeAll: true), current: SystemMic.current(),
      set: SystemMic.set)
  }
  func restore() -> Bool {
    restore(
      devices: Device.list(true, includeAll: true), current: SystemMic.current(), set: SystemMic.set
    )
  }
  static func active(_ uid: String) -> Bool {
    let id = SystemMic.current()
    return id != 0
      && Device.list(true, includeAll: true).contains {
        $0.id == uid && $0.objectID == id && VirtualMicrophone.matches($0)
      }
  }
}

struct ConnectionInfo: View {
  @ObservedObject var s: StateModel
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Label(
        s.output.isEmpty ? "正在等待音频组件" : (s.routed ? "系统输入已连接" : "音频组件已就绪"),
        systemImage: s.output.isEmpty ? "exclamationmark.circle" : "checkmark.circle.fill"
      ).font(.headline)
      if s.output.isEmpty {
        Text("请使用完整安装包安装并重启 Mac。设备加载后会自动识别。")
      } else {
        Text(
          s.routed
            ? "麦克风已关闭。请确认 Skydive 听不到声音。退出前先停止 Skydive 监听。" : "开启时会切换所有使用默认麦克风的应用。正常退出时恢复原输入。")
        if s.session.original != nil {
          Button("恢复原输入…") { s.confirmRestore = true }
        }
      }
    }.font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading)
      .padding(12).background(Color.blue.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
      .task {
        while !Task.isCancelled {
          if !s.busy {
            let outputs = VirtualMicrophone.devices()
            if outputs != s.outputs || Device.list(true) != s.inputs { s.refresh() }
            let active = InputSession.active(s.output)
            if s.routed != active { s.routed = active }
          }
          do { try await Task.sleep(for: .seconds(3)) } catch { return }
        }
      }
      .alert("恢复原麦克风？", isPresented: $s.confirmRestore) {
        Button("取消", role: .cancel) {}
        Button("恢复") { s.restoreInput() }
      } message: {
        Text("请先停止 Skydive 监听，避免它直接接收未经验证的声音。")
      }
  }
}
