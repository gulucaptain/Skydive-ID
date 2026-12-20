import AVFoundation
import SwiftUI

private typealias PanelState<Value> = SwiftUI.State<Value>
private let blue = Color(red: 0.14, green: 0.46, blue: 0.96)
private let ink = Color(red: 0.15, green: 0.19, blue: 0.24)
private let muted = Color(red: 0.37, green: 0.41, blue: 0.47)
private let rail = Color(red: 0.953, green: 0.960, blue: 0.970)
private struct MainAction: ButtonStyle {
  @Environment(\.isEnabled) var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 14, weight: .semibold)).padding(.horizontal, 18).frame(
      height: 37
    )
    .foregroundStyle(.white).background(
      (enabled ? blue : Color.gray.opacity(0.46)).opacity(configuration.isPressed ? 0.72 : 1),
      in: RoundedRectangle(cornerRadius: 9))
  }
}
struct Panel: View {
  @ObservedObject var s: StateModel
  @PanelState private var clearRanges = false
  @PanelState private var remove = false
  @PanelState private var replace = false
  @PanelState private var prompt = 0
  private let samples = [
    "暂停。", "请打开浏览器，切换到上一个标签页。", "请把今天的会议记录按时间整理好，找出需要跟进的三件事。先把摘要展示给我，等我确认以后再继续。",
  ]
  @PanelState private var confirmDirect = false
  @PanelState private var deviceSettings = false
  @PanelState private var advanced = false
  @Environment(\.scenePhase) private var scenePhase
  private let titles = ["声纹", "声纹", "连接 Skydive", "声纹", "音频设置", "指纹", "权限"]
  private let symbols = [
    "waveform", "waveform", "link", "waveform", "slider.horizontal.3", "touchid", "lock.shield",
  ]
  private var section: Int { [1, 3].contains(s.page) ? 0 : s.page }
  private var live: Bool { s.relay != .off }
  var enrolled: Bool { !s.profile.isEmpty }
  static let localLabel =
    (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    .map { "本机处理  ·  " + $0 } ?? "本机处理"
  var nav: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 7) {
        Image(
          nsImage: Bundle.main.path(forResource: "Voice", ofType: "icns").flatMap {
            NSImage(contentsOfFile: $0)
          } ?? NSApp.applicationIconImage
        ).resizable().frame(width: 42, height: 42)
        VStack(alignment: .leading, spacing: 3) {
          Text("Skydive ID").font(.system(size: 18, weight: .bold)).fixedSize()
          Text("本机身份验证").font(.system(size: 11)).foregroundStyle(muted).fixedSize()
        }
      }.padding(.bottom, 24)
      ForEach([6, 5, 0, 2], id: \.self) { i in item(i) }

      Spacer()
      HStack(spacing: 7) {
        Circle().fill(
          s.relay == .direct ? Color.orange : (s.busy ? Color.green : Color.gray.opacity(0.55))
        ).frame(width: 8, height: 8)
        Text(
          s.generating
            ? "正在生成" : (s.relay != .off ? s.relay.rawValue : (s.mode.isEmpty ? "待机" : s.mode + "中"))
        ).fontWeight(.medium)
      }
      Text(Panel.localLabel).font(.caption).foregroundStyle(muted).padding(.top, 2)
    }.padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 24).frame(width: 202).background(
      rail)
  }
  func item(_ i: Int) -> some View {
    Button {
      s.page = i
      if !s.busy { s.refresh() }
      if !s.busy {
        s.status = "准备就绪"
        s.score = nil
      }
    } label: {
      HStack(spacing: 9) {
        Image(systemName: symbols[i]).foregroundStyle(section == i ? blue : muted).frame(width: 20)
        Text(titles[i]).lineLimit(1).font(
          .system(size: 13.5, weight: section == i ? .semibold : .regular))
        Spacer()
        if (i == 6 && s.permissionsReady) || (i == 0 && enrolled) || (i == 5 && s.touchAvailable)
          || (i == 2 && live)
        {
          Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(muted)
        }
      }.padding(.horizontal, 9).frame(height: 35)
        .background(
          section == i ? Color.black.opacity(0.068) : .clear, in: RoundedRectangle(cornerRadius: 7)
        ).contentShape(Rectangle())
    }.buttonStyle(.plain).disabled(s.localBusy || s.waiting)
  }
  func heading(_ text: String) -> some View {
    Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(blue)
  }
  func caption(_ text: String) -> some View {
    Text(text).font(.system(size: 13)).lineSpacing(3).foregroundStyle(muted).fixedSize(
      horizontal: false, vertical: true)
  }
  func primary(_ name: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) { Label(name, systemImage: icon) }.buttonStyle(MainAction())
  }
  func link(_ text: String, _ action: @escaping () -> Void) -> some View {
    Button(text, action: action).buttonStyle(.plain).foregroundStyle(blue).fontWeight(.medium)
  }
  var header: some View {
    HStack(spacing: 12) {
      Image(systemName: symbols[s.page]).font(.system(size: 25, weight: .semibold)).foregroundStyle(
        blue)
      Text(titles[s.page]).font(.system(size: 26, weight: .bold))
      Spacer()
      if s.page != 5 && s.page != 6 && !s.busy {
        Button {
          deviceSettings = true
        } label: {
          Image(systemName: "slider.horizontal.3").font(.title3).foregroundStyle(muted)
        }.buttonStyle(.plain).help("音频设置")
      }
    }
  }
  var meter: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Image(systemName: s.busy ? "waveform" : "mic.fill").foregroundStyle(blue)
        Text(s.inputs.first { $0.id == s.input }?.name ?? "没有可用的麦克风").lineLimit(1)
        Spacer()
        if s.busy {
          if !live || s.relay.needsVoice {
            Text(s.quality).fontWeight(.medium).foregroundStyle(
              s.quality == "收音清晰" ? Color.green : muted)
          }
          Text(s.db <= -99 ? "无信号" : String(format: "%.0f dBFS", s.db)).monospacedDigit()
            .foregroundStyle(muted)
        } else {
          link("更改") { deviceSettings = true }
        }
      }
      if s.busy {
        GeometryReader { geo in
          HStack(spacing: 3) {
            ForEach(0..<36, id: \.self) { i in
              Capsule().fill(Double(i) < 36 * s.level ? blue : Color.gray.opacity(0.16))
            }
          }
        }.frame(height: 7)
      }
    }
  }
  private var recordingRange: Bool { s.mode == "距离补录" }
  private var seconds: Double { recordingRange ? 8 : 12 }
  var reading: some View {
    VStack(alignment: .leading, spacing: 15) {
      HStack {
        heading(recordingRange ? StateModel.ranges[s.slot] : "朗读以下三句话")
        Spacer()
        Text(String(format: "%.1f / %.0f 秒", s.progress * seconds, seconds)).monospacedDigit()
          .foregroundStyle(muted)
      }
      ProgressView(value: s.progress).tint(blue)
      ForEach(
        Array(
          ["今天早上，窗外下了一阵小雨，空气很清新。", "下午三点半，我们在图书馆门口见面，好吗？", "等天气放晴了，我想去河边走走，顺便拍几张照片。"].enumerated()),
        id: \.offset
      ) { i, line in
        HStack(alignment: .firstTextBaseline, spacing: 10) {
          Image(
            systemName: s.progress * 3 >= Double(i + 1) ? "checkmark.circle.fill" : "\(i+1).circle"
          ).foregroundStyle(blue)
          Text(line).font(.system(size: 15)).lineSpacing(4).fixedSize(
            horizontal: false, vertical: true)
        }
      }
      caption("请保持距离，自然朗读。只累计有效语音，未录满可从头再读，录满后自动停止。")
    }
  }
  private var rangeStatus: String {
    if !s.sameMic { return "麦克风已更换。切回原设备，或清除补录后重新录制。" }
    if s.positions.count < 3 { return "每档读 8 秒，录齐后启用。请移动到对应位置，保持自然音量。" }
    if !s.adaptive { return "已录齐。请在「试说与校准」开启自适应验证。" }
    return s.enhanced ? "已启用。声音偏弱时会增加一次多距离比对。" : "补录已保留，当前只用普通声纹和短指令。"
  }
  private func positionRow(_ i: Int) -> some View {
    let done = s.positions[String(i)] != nil
    return HStack(spacing: 12) {
      Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(
        done ? Color.green : muted)
      Text(StateModel.ranges[i]).font(.system(size: 15, weight: .medium))
      Spacer()
      Button(done ? "重录" : "录制") {
        s.slot = i
        s.start("距离补录")
      }.disabled(s.input.isEmpty || !s.sameMic).controlSize(.regular)
    }.frame(height: 32)
  }
  var personal: some View {
    VStack(alignment: .leading, spacing: 15) {
      if enrolled && s.mode != "注册" && !recordingRange {
        HStack {
          Label("普通声纹已保存", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(
            .green)
          Spacer()
          link(s.templates.isEmpty ? "补录短指令" : "已录 6 组短指令") { s.page = 3 }
        }
        meter
        caption("声纹已可使用。可以直接连接 Skydive，或先在本机试说。")
        Divider()
        HStack {
          Label("多距离声纹 · 可选", systemImage: "person.wave.2").font(
            .system(size: 18, weight: .semibold))
          Text(String(s.positions.count) + "/3").foregroundStyle(muted)
          Spacer()
          if s.positions.count == 3 {
            Toggle("辅助验证", isOn: $s.enhanced).toggleStyle(.switch).disabled(
              !s.sameMic || !s.adaptive)
          }
        }
        caption(rangeStatus)
        VStack(spacing: 6) { ForEach(0..<3, id: \.self) { i in positionRow(i) } }
          .padding(12).background(rail, in: RoundedRectangle(cornerRadius: 12))
        HStack {
          link("重录普通声纹") { replace = true }
          Spacer()
          if !s.positions.isEmpty { link("清除补录") { clearRanges = true } }
          Button("删除全部", role: .destructive) { remove = true }.buttonStyle(.plain).foregroundStyle(
            .red)
        }
      } else {
        if !s.busy { caption("独自朗读 12 秒即可注册。声音在本机处理，只保存声纹特征。") }
        meter
        Divider()
        reading
      }
    }
  }
  var commands: some View {
    let i = min(s.step / 2, 5)
    return VStack(alignment: .leading, spacing: 18) {
      meter
      Divider()
      HStack {
        heading("每个词读两遍")
        Spacer()
        Text(s.mode == "录短词" ? "\(s.step) / 12" : (s.templates.isEmpty ? "未录制" : "已录 6 组"))
          .foregroundStyle(muted)
      }
      HStack {
        ForEach(CommandTraining.words.indices, id: \.self) { j in
          Text(CommandTraining.words[j]).fontWeight(.medium).frame(maxWidth: .infinity).padding(
            .vertical, 7
          )
          .foregroundStyle(j == i && s.busy ? .white : ink)
          .background(j == i && s.busy ? blue : rail, in: RoundedRectangle(cornerRadius: 7))
        }
      }
      if s.busy {
        Text(CommandTraining.words[i]).font(.system(size: 38, weight: .bold)).frame(
          maxWidth: .infinity)
        Text("第 \(s.step%2+1) 遍").frame(maxWidth: .infinity).foregroundStyle(muted)
        ProgressView(value: Double(s.step) / 12)
      }
      caption("先暂停 Skydive 的监听。每次只读一个词，停顿一秒，看到提示更新再继续。录满六组才替换旧模板。")
      if !s.busy { Toggle("试说和过滤时启用短指令", isOn: $s.shortCommands).toggleStyle(.switch) }
    }
  }
  var latency: some View {
    HStack {
      Label(s.distanceReady ? "自适应验证 · 多距离" : (s.adaptive ? "自适应验证" : "固定验证"), systemImage: "timer")
        .foregroundStyle(blue)
      Spacer()
      if let ms = s.bufferMS { Text("首段缓冲 \(ms) ms").monospacedDigit() }
    }.font(.callout).help("首段音频在验证器内的缓冲，不含设备、推理或 Skydive 耗时")
  }
  private var guidance: (icon: String, title: String, hint: String, tint: Color) {
    let green = Color(red: 0.02, green: 0.49, blue: 0.30)
    let amber = Color(red: 0.69, green: 0.36, blue: 0.02)
    switch s.phase {
    case .ready: return ("mic.fill", "请开始说话", "读出上面的文字，或说一句自己的指令。", blue)
    case .checking: return ("waveform", "正在核验声纹", "已检测到人声，请继续自然说话。", blue)
    case .passing: return ("checkmark.circle.fill", "声纹已匹配", "请继续说，停顿后会显示整段结果。", green)
    case .passed: return ("checkmark.circle.fill", "已放行", "已检测到匹配的声音。可以继续试说下一句。", green)
    case .blocked:
      return (
        "xmark.circle.fill", "已拦截", "声纹未匹配。如果是本人，请靠近麦克风再试。",
        Color(red: 0.78, green: 0.18, blue: 0.21)
      )
    case .brief:
      return (
        "clock.fill", "说话时间太短", s.shortCommands ? "请放慢语速，试着说一句完整的指令。" : "请改说长句，或停止试说后开启短指令模式。",
        amber
      )
    case .silent: return ("mic.slash.fill", "麦克风没有信号", "请检查麦克风是否静音，或停止试说后更换设备。", amber)
    case .weak: return ("waveform", "还没听清", "请靠近麦克风，用平时的音量说一句话。", amber)
    }
  }
  private var feedback: some View {
    let info = guidance
    return HStack(spacing: 18) {
      Image(systemName: info.icon).font(.system(size: 34, weight: .semibold))
        .foregroundStyle(info.tint).frame(width: 60, height: 60)
        .background(info.tint.opacity(0.10), in: Circle()).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 7) {
        Text(info.title).font(.system(size: 26, weight: .bold)).foregroundStyle(info.tint)
        Text(info.hint).font(.system(size: 15)).lineSpacing(3).fixedSize(
          horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
    }.padding(.horizontal, 20).frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
      .background(info.tint.opacity(0.065), in: RoundedRectangle(cornerRadius: 15))
      .accessibilityElement(children: .combine)
  }
  private func tally(_ label: String, _ count: Int) -> some View {
    HStack(spacing: 6) {
      Text(label).foregroundStyle(muted)
      Text(String(count)).font(.system(size: 17, weight: .semibold)).monospacedDigit()
    }.frame(maxWidth: .infinity)
  }
  private var trialStats: some View {
    HStack(spacing: 0) {
      tally("放行", s.accepted)
      Divider()
      tally("拦截", s.rejected)
      Divider()
      tally("过短", s.tooShort)
    }.frame(height: 23).help("每段只统计一次。有片段通过即计为放行，未通过的片段仍会静音。")
  }
  var trial: some View {
    VStack(alignment: .leading, spacing: 11) {
      HStack {
        heading("本机试说，不转发音频")
        Spacer()
        Picker("", selection: $prompt) {
          Text("短词").tag(0)
          Text("短句").tag(1)
          Text("长句").tag(2)
        }.pickerStyle(.segmented).labelsHidden().frame(width: 184)
      }
      Text(samples[prompt]).font(.system(size: 20, weight: .medium)).lineSpacing(3).frame(
        maxWidth: .infinity, minHeight: 64, alignment: .leading
      ).fixedSize(horizontal: false, vertical: true)
      meter
      if s.busy {
        feedback.padding(.vertical, 4)
        trialStats
        Divider()
        latency
      } else {
        Divider()
        if s.accepted + s.rejected + s.tooShort > 0 {
          trialStats
        } else {
          caption("点击「开始试说」，读完后停顿一秒，查看声纹验证结果。")
        }
        HStack {
          Text("通过阈值")
          Slider(value: $s.threshold, in: 0.2...0.8, step: 0.01)
          Text(String(format: "%.2f", s.threshold)).monospacedDigit().bold()
          link("设为 0.50") { s.threshold = 0.50 }
        }
        HStack {
          Toggle("短指令模式", isOn: $s.shortCommands).toggleStyle(.switch)
          Spacer()
          link(s.templates.isEmpty ? "补录短词" : "管理短词") { s.page = 3 }
        }
        Toggle("自适应验证", isOn: $s.adaptive).toggleStyle(.switch).frame(
          maxWidth: .infinity, alignment: .leading)
        caption(
          !s.adaptive
            ? "固定缓冲 1.63 秒。短片段阈值最低为 0.40。"
            : (s.shortCommands ? "约半秒尝试放行。连续通过两次后，结合上下文核验短暂波动。" : "短指令已关，至少等 1 秒。开启短指令可更早验证。"))
      }
    }
  }
  var fingerprint: some View {
    VStack(alignment: .leading, spacing: 20) {
      HStack(spacing: 18) {
        TouchHost(model: s).frame(width: 48, height: 48)
          .background {
            if !s.testingTouch {
              Image(systemName: "touchid").font(.system(size: 44)).foregroundStyle(blue)
            }
          }
        VStack(alignment: .leading, spacing: 6) {
          Text(s.touchState.title).font(.title2.bold())
          caption(s.touchState.detail)
        }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(20).background(
        rail, in: RoundedRectangle(cornerRadius: 14))
      if !s.lastTouchResult.isEmpty { caption("上次指纹 · " + s.lastTouchResult) }
      if !live {
        HStack {
          if s.testingTouch {
            Button("取消验证") { s.cancelRequest() }
          } else {
            Button("测试指纹") { s.testTouch() }.disabled(!s.touchAvailable || s.busy)
          }
          link("重新检查") {
            s.refreshTouch()
            s.status = s.touchState.title
          }.disabled(s.busy)
        }
      }
      Divider()
      Toggle("使用系统 Touch ID 提示", isOn: $s.systemTouchPrompt).disabled(s.authContext != nil)
      heading("使用指纹时")
      Label(
        s.systemTouchPrompt ? "看到 macOS 验证提示后，请轻触 Touch ID。" : "小窗蓝色表示准备中，橙色时请轻触 Touch ID。",
        systemImage: "waveform")
      Label("首次未匹配可再试一次。开口后 8 秒内未通过，语音会被丢弃。", systemImage: "timer")
      Label("每次检测到人声，授权续期 3 分钟。连续 3 分钟无人说话后自动锁定。", systemImage: "arrow.clockwise")
      caption("测试不会开启麦克风，也不会授权后续语音。当前账户已录入的任何指纹都可能通过。需要同时核对说话人时，请选择「指纹 + 声纹」。")
    }
  }
  var inputPicker: some View {
    Picker("麦克风", selection: $s.input) {
      if s.inputs.isEmpty { Text("无设备").tag("") }
      ForEach(s.inputs) { Text($0.name).tag($0.id) }
    }
  }
  private func methodButton(_ choice: Relay) -> some View {
    let available = s.ready(choice)
    let selected = (live ? s.relay : s.method) == choice && (available || live)
    return Button {
      if available {
        s.choose(choice)
      } else if !live {
        s.method = choice
        s.page = choice.needsTouch && !s.touchAvailable ? 5 : 0
        s.status = "准备就绪"
      }
    } label: {
      VStack(spacing: 7) {
        Image(systemName: choice.icon).font(.system(size: 23, weight: .medium))
        Text(choice.rawValue).font(.system(size: 14, weight: .semibold))
        Text(
          !available
            ? (choice.needsTouch && !s.touchAvailable
              ? (live ? "指纹不可用" : "检查指纹 ›") : (live ? "需注册声纹" : "注册声纹 ›"))
            : (selected ? (live ? "使用中" : "已选择") : "可用")
        ).font(.caption)
      }.frame(maxWidth: .infinity, minHeight: 94)
        .foregroundStyle(selected ? blue : (available ? ink : muted))
        .background(selected ? blue.opacity(0.08) : rail, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
          RoundedRectangle(cornerRadius: 12).stroke(selected ? blue : .clear, lineWidth: 1.5)
        )
        .contentShape(Rectangle())
    }.buttonStyle(.plain).disabled((live && !available) || s.waiting || s.testingTouch)
      .accessibilityAddTraits(selected ? .isSelected : [])
  }
  @ViewBuilder var methodDetail: some View {
    switch live ? s.relay : s.method {
    case .finger: caption(live ? "授权期间，旁人的声音也会被转发并延长授权。" : "每次对话开始时验证指纹。授权期间，旁人的声音也会被转发并延长授权。")
    case .protected: caption("自动比对说话人的声纹，只转发匹配片段。无需触碰指纹传感器。")
    case .both: caption("人声会延长指纹授权，只有声纹匹配的片段会被转发。")
    case .direct:
      Label("未验证身份，正在转发全部声音", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
    case .off: EmptyView()
    }
  }
  var route: some View {
    VStack(alignment: .leading, spacing: 14) {
      if !live {
        HStack {
          heading("1   设置音频设备")
          Spacer()
          link("刷新设备") { s.refresh() }
        }
        inputPicker
        ConnectionInfo(s: s)
        Divider()
      } else if live {
        HStack {
          Label("虚拟麦克风已开启", systemImage: "dot.radiowaves.left.and.right").font(.headline)
          Spacer()
          Text("系统输入已连接").lineLimit(1).foregroundStyle(muted)
        }
        meter
        Divider()
      }
      heading(live ? "切换验证方式" : "2   选择验证方式")
      HStack(spacing: 10) { ForEach(Relay.methods, id: \.self) { choice in methodButton(choice) } }
      if !live && !s.ready(s.method) {
        caption("点击上方选项完成设置，或选择其他可用方式。只使用指纹时无需注册声纹。")
      } else {
        methodDetail
      }
      if !live {
        if s.method.needsTouch {
          Toggle("使用系统 Touch ID 提示", isOn: $s.systemTouchPrompt)
            .disabled(s.authContext != nil)
          caption(
            s.systemTouchPrompt
              ? "选好方式后，点击「开始使用吧」开启麦克风。开口时按系统提示轻触 Touch ID，8 秒内完成验证。连续 3 分钟无人说话后需重新验证。"
              : "选好方式后，点击「开始使用吧」开启麦克风。开口后 8 秒内完成验证，后台会显示指纹小窗。连续 3 分钟无人说话后需重新验证。")
          if !s.lastTouchResult.isEmpty && !s.busy { caption("上次指纹 · " + s.lastTouchResult) }
        } else {
          caption("菜单栏波形显示声纹状态。白色待机，橙色比对中，绿色通过，红色未通过。")
        }
        if !s.micAllowed {
          HStack {
            Label("尚未允许麦克风权限", systemImage: "exclamationmark.triangle.fill").foregroundStyle(
              .orange)
            Spacer()
            link("前往权限页") { s.page = 6 }
          }
        }
      }
      if live {
        if s.requireTouch {
          Toggle("使用系统 Touch ID 提示", isOn: $s.systemTouchPrompt)
            .disabled(s.authContext != nil)
          HStack {
            TouchHost(model: s).frame(width: 36, height: 36)
              .background {
                if s.authContext == nil {
                  Image(systemName: "touchid").font(.title).foregroundStyle(blue)
                }
              }
            Text(s.touchNote.isEmpty ? "开始对话时，请在 8 秒内轻触 Touch ID" : s.touchNote)
            Spacer()
            if s.authContext != nil { Button("取消") { s.cancelRequest() } }
          }.padding(10).background(rail, in: RoundedRectangle(cornerRadius: 10))
        }
        if s.relay.needsVoice {
          latency
          Text("声纹结果 · " + s.lastResult).fontWeight(.medium)
        }
        caption("点击上方选项即可切换，会清空上一段缓存。关闭窗口后仍会运行，可从菜单栏切换或停止。")
      } else {
        HStack {
          Text("仅在本机处理音频").font(.caption).foregroundStyle(muted)
          Spacer()
          DisclosureGroup("高级选项", isExpanded: $advanced) {
            Button("无验证直接传输…") { confirmDirect = true }.disabled(!s.hasRoute)
          }.fixedSize()
        }
      }
    }
  }
  private func permissionRow(
    _ icon: String, _ title: String, _ detail: String, ok: Bool, optional: Bool = false,
    action: String, _ perform: @escaping () -> Void
  ) -> some View {
    HStack(alignment: .top, spacing: 14) {
      Image(systemName: icon).font(.system(size: 22, weight: .medium)).foregroundStyle(blue).frame(
        width: 30)
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Text(title).font(.system(size: 15, weight: .semibold))
          if optional { Text("可选").font(.caption).foregroundStyle(muted) }
        }
        caption(detail)
      }
      Spacer(minLength: 8)
      if ok {
        Label("已就绪", systemImage: "checkmark.circle.fill").foregroundStyle(.green).fontWeight(
          .medium
        ).fixedSize()
      } else {
        Button(action, action: perform).fixedSize()
      }
    }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(
      rail, in: RoundedRectangle(cornerRadius: 12))
  }
  private var micDetail: String {
    switch s.micAccess {
    case .authorized: return "已允许。注册声纹、试说和向 Skydive 转发语音都会用到。"
    case .notDetermined: return "注册声纹、试说和向 Skydive 转发语音都需要麦克风。点击右侧按钮，系统会弹出授权窗口。"
    default: return "已被拒绝。请在「系统设置 → 隐私与安全性 → 麦克风」中打开 Skydive ID，返回后自动检查。"
    }
  }
  var permissions: some View {
    VStack(alignment: .leading, spacing: 14) {
      caption("第一次使用时先在这里完成授权和设备检查。之后连接 Skydive 不会再弹出麦克风权限窗口。")
      permissionRow(
        "mic.fill", "麦克风权限", micDetail, ok: s.micAllowed,
        action: s.micAccess == .notDetermined ? "允许麦克风" : "打开系统设置"
      ) { s.requestMicrophone() }
      permissionRow(
        "dot.radiowaves.left.and.right", "虚拟麦克风",
        s.output.isEmpty
          ? "未检测到。请用安装包安装音频组件并重启电脑。注册声纹和试说不需要它。"
          : "已就绪 · " + (s.outputs.first(where: { $0.id == s.output })?.name ?? "Skydive Mic"),
        ok: !s.output.isEmpty, action: "重新检查"
      ) { s.refresh() }
      permissionRow(
        "touchid", "Touch ID",
        s.touchAvailable ? "可用。仅在「仅指纹」或「指纹 + 声纹」模式中使用，无需事先授权。" : s.touchState.detail,
        ok: s.touchAvailable, optional: true, action: "重新检查"
      ) {
        s.refreshTouch()
        s.status = s.touchState.title
      }
      if s.inputs.isEmpty {
        Label("没有检测到实体麦克风。请连接麦克风或打开机盖，然后点击「重新检查」。", systemImage: "exclamationmark.triangle.fill")
          .foregroundStyle(.orange)
      }
    }
  }
  var devices: some View {
    VStack(alignment: .leading, spacing: 18) {
      heading("输入")
      inputPicker
      Picker("采集模式", selection: $s.legacy) {
        Text("标准").tag(false)
        Text("兼容").tag(true)
      }.pickerStyle(.segmented)
      caption("使用内置麦克风时请打开机盖。没有输入时，可改用兼容模式或外接麦克风。")
      Divider()
      heading("输出")
      Text(s.output.isEmpty ? "未检测到音频组件" : "虚拟麦克风已就绪")
      caption("注册声纹和试说无需虚拟设备。")
      Divider()
      Label("ERes2NetV2   ·   Silero VAD", systemImage: "cpu").foregroundStyle(muted)
      caption("仅在本机保存声纹向量，不保存录音。")
    }
  }
  @ViewBuilder var actions: some View {
    if live || s.pendingRoute != nil {
      if s.page != 2 { link("返回连接") { s.page = 2 } }
      if s.page == 2 && s.requireTouch {
        Button("立即锁定") { s.lockNow() }
          .controlSize(.large).disabled(!s.canLockNow)
          .help("保持麦克风开启，下次说话时重新验证指纹")
      }
      Button(s.page == 2 ? "关闭" : "关闭麦克风") { s.selectRoute(.off) }.keyboardShortcut(.cancelAction)
        .controlSize(.large)
    } else if s.testingTouch {
      Button("取消指纹验证") { s.cancelRequest() }.keyboardShortcut(.cancelAction)
    } else if s.busy {
      if !s.waiting {
        Button(s.mode == "测试" ? "停止试说" : "停止") { s.stop() }.keyboardShortcut(.cancelAction)
          .controlSize(.large)
      }
    } else if s.page == 6 {
      primary("下一步", "arrow.right") {
        s.page = s.touchAvailable || enrolled ? 2 : 0
        s.status = "准备就绪"
      }.disabled(!s.micAllowed)
    } else if s.page == 2 {
      primary("开始使用吧", "mic.fill") {
        s.selectRoute(s.method)
      }.disabled(!s.ready(s.method) || !s.hasRoute || !s.micAllowed)
    } else if s.page == 5 {
      if !s.touchAvailable { link("改用声纹") { s.page = 0 } }
      primary("连接 Skydive", "arrow.right") {
        if s.touchAvailable && s.method != .both { s.choose(.finger) }
        s.page = 2
        s.status = "准备就绪"
      }
    } else if !enrolled {
      primary("开始注册", "mic.fill") {
        s.page = 0
        s.start("注册")
      }.disabled(s.input.isEmpty)
    } else if s.page == 0 {
      link("本机试说") { s.page = 1 }
      primary("连接 Skydive", "arrow.right") {
        if s.method != .both { s.choose(.protected) }
        s.page = 2
        s.status = "准备就绪"
      }
    } else if s.page == 3 {
      primary(s.templates.isEmpty ? "开始录制" : "重录短词", "mic.fill") { s.start("录短词") }.disabled(
        s.input.isEmpty)
    } else if s.page == 1 {
      link("连接 Skydive") {
        if s.method != .both { s.choose(.protected) }
        s.page = 2
        s.status = "准备就绪"
      }
      primary("开始试说", "play.fill") { s.start("测试") }.disabled(s.input.isEmpty)
    }
  }
  var footerStatus: String {
    if s.page == 6 && !s.busy && s.status == "准备就绪" {
      return s.permissionsReady ? "权限和设备已就绪" : (s.micAllowed ? "麦克风已允许 · 请检查音频组件" : "请先允许麦克风权限")
    }
    if s.page == 2 && !s.busy && ["准备就绪", "麦克风已关闭", "已停止"].contains(s.status) {
      if !s.micAllowed { return "请先允许麦克风权限" }
      if s.input.isEmpty { return "请选择麦克风" }
      if s.output.isEmpty { return "等待音频组件" }
      if !s.ready(s.method) { return "请完成设置或选择可用的验证方式" }
      return s.method.needsTouch ? "设备已就绪 · 对话开始时验证指纹" : "设备已就绪 · 麦克风关闭"
    }
    return s.status
  }
  var content: some View {
    VStack(alignment: .leading, spacing: 0) {
      header.padding(.bottom, 18)
      if section == 0 && enrolled && !live {
        Picker("声纹设置", selection: $s.page) {
          Text("个人声纹").tag(0)
          Text("试说与校准").tag(1)
          Text("短指令").tag(3)
        }.labelsHidden().pickerStyle(.segmented).disabled(s.busy).padding(.bottom, 16)
      }
      if s.generating || s.waiting {
        Spacer()
        VStack(spacing: 18) {
          ProgressView()
          Text(s.status).font(.headline)
          if s.generating { caption("麦克风已关闭，正在核对录制结果。") }
        }.frame(maxWidth: .infinity)
      } else if live && s.page != 2 && s.page != 6 {
        VStack(alignment: .leading, spacing: 18) {
          Label("正在使用「" + s.relay.rawValue + "」", systemImage: s.relay.icon).font(.headline)
          meter
          if s.page == 5 {
            fingerprint
          } else {
            Divider()
            heading(enrolled ? "已注册声纹" : "尚未注册声纹")
            caption(
              enrolled
                ? "已录制 " + String(s.positions.count) + " 档距离声纹，"
                  + String(s.templates.isEmpty ? 0 : 6) + " 组短指令。关闭麦克风后可试说或修改。"
                : "请先关闭麦克风，再朗读 12 秒完成注册。")
          }
          if s.page == 5 && s.canChoose(.finger) {
            primary("切换至仅指纹", "touchid") { s.choose(.finger) }
          }
          if s.page == 0 && s.canChoose(.protected) {
            primary("切换至仅声纹", "waveform") { s.choose(.protected) }
          }
        }
      } else {
        ScrollView {
          Group {
            switch s.page {
            case 6: permissions
            case 5: fingerprint
            case 2: route
            case 1 where enrolled: trial
            case 3 where enrolled: commands
            default: personal
            }
          }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 5)
        }.id(s.page)
      }
      Spacer(minLength: 12)
      Divider()
      HStack(spacing: 12) {
        if s.page == 1 && s.mode == "测试" && !s.waiting {
          VStack(alignment: .leading, spacing: 4) {
            Text(s.lastResult == "等待第一段语音" ? "每句说完后，请停顿一秒" : "上一段 · " + s.lastResult)
              .font(.system(size: 15, weight: .semibold)).monospacedDigit()
            Text("仅在本机试说，不会发送给 Skydive").foregroundStyle(muted).font(.system(size: 13))
          }
        } else {
          Text(footerStatus).font(.system(size: 14)).lineLimit(3).foregroundStyle(muted).help(
            s.status)
        }
        Spacer(minLength: 2)
        actions
      }.padding(.top, 15).frame(minHeight: 55)
    }.padding(.horizontal, 32).padding(.top, 16).padding(.bottom, 20).frame(width: 628).background(
      .white)
  }
  var layout: some View {
    HStack(spacing: 0) {
      nav
      Divider()
      content
    }
    .foregroundStyle(ink).tint(blue).preferredColorScheme(.light).frame(height: 640)
    .onChange(of: s.threshold) { _, v in UserDefaults.standard.set(v, forKey: "limit-v2") }
    .onChange(of: s.shortCommands) { _, v in
      UserDefaults.standard.set(v, forKey: "shortCommands-v2")
    }
  }
  var preferences: some View {
    layout
      .onChange(of: s.enhanced) { _, v in UserDefaults.standard.set(v, forKey: "distance-v1") }
      .onChange(of: s.adaptive) { _, v in UserDefaults.standard.set(v, forKey: "adaptive-v1") }
      .onChange(of: s.input) { _, v in UserDefaults.standard.set(v, forKey: "selectedMic") }
      .onChange(of: s.output) { _, v in UserDefaults.standard.set(v, forKey: "selectedSink") }
      .onChange(of: s.legacy) { _, v in UserDefaults.standard.set(v, forKey: "legacy") }
  }
  var body: some View {
    preferences
      .onChange(of: scenePhase) { _, phase in
        if phase == .active { if s.busy { s.refreshTouch() } else { s.refresh() } }
      }
      .onReceive(
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidWakeNotification)
      ) { _ in s.refreshTouch() }
      .onReceive(
        NSWorkspace.shared.notificationCenter.publisher(
          for: NSWorkspace.sessionDidBecomeActiveNotification)
      ) { _ in s.refreshTouch() }
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in s.refreshTouch() }
      .task(id: s.touchAvailable) {
        guard !s.touchAvailable else { return }
        while !Task.isCancelled {
          do { try await Task.sleep(for: .seconds(3)) } catch { return }
          if NSApp.isActive || s.requireTouch { s.refreshTouch() }
          if s.touchAvailable { return }
        }
      }
      .sheet(isPresented: $deviceSettings) {
        VStack(alignment: .leading, spacing: 20) {
          Text("音频设置").font(.title2.bold())
          devices.disabled(s.busy)
          HStack {
            link("刷新设备") { s.refresh() }.disabled(s.busy)
            Spacer()
            primary("完成", "checkmark") { deviceSettings = false }
          }
        }.padding(26).frame(width: 470).preferredColorScheme(.light)
      }
      .onChange(of: s.busy) { _, busy in if busy { deviceSettings = false } }
      .alert("直接转发全部声音？", isPresented: $confirmDirect) {
        Button("取消", role: .cancel) {}
        Button("无验证直接传输", role: .destructive) { if !s.busy { s.selectRoute(.direct) } }
      } message: {
        Text("将跳过指纹和声纹验证，包括旁人的谈话和环境声。此选择不会保存。")
      }
      .alert("清除所有距离补录？普通声纹和短指令将保留。", isPresented: $clearRanges) {
        Button("取消", role: .cancel) {}
        Button("清除", role: .destructive) { s.forgetDistances() }
      }
      .alert("删除普通声纹、距离补录和所有短指令？", isPresented: $remove) {
        Button("取消", role: .cancel) {}
        Button("删除", role: .destructive) { s.erase() }
      }
      .alert("重录成功将清除距离补录和短指令", isPresented: $replace) {
        Button("取消", role: .cancel) {}
        Button("继续") { s.start("注册") }
      }
  }
}
