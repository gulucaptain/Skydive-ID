import Foundation

typealias Samples = [Float]
func dot(_ a: Samples, _ b: Samples) -> Float { zip(a, b).reduce(0) { $0 + $1.0 * $1.1 } }
func unit(_ a: Samples) -> Samples {
  let d = sqrt(dot(a, a))
  return d > 0 ? a.map { $0 / d } : []
}
struct Failure: LocalizedError {
  let msg: String
  init(_ message: String) { msg = message }
  var errorDescription: String? { msg }
}
final class Models {
  let speaker: OpaquePointer, vad: OpaquePointer, dim: Int
  init(_ dir: String) throws {
    var s = SherpaOnnxSpeakerEmbeddingExtractorConfig()
    s.num_threads = 2
    guard
      let e = (dir + "/eres2netv2.onnx").withCString({
        s.model = $0
        return SherpaOnnxCreateSpeakerEmbeddingExtractor(&s)
      })
    else { throw Failure("无法加载 ERes2NetV2") }
    var v = SherpaOnnxVadModelConfig()
    v.sample_rate = 16000
    v.num_threads = 1
    v.silero_vad.threshold = 0.5
    v.silero_vad.window_size = 512
    v.silero_vad.min_silence_duration = 0.28
    v.silero_vad.min_speech_duration = 0.13
    v.silero_vad.max_speech_duration = 30
    guard
      let d = (dir + "/vad.onnx").withCString({
        v.silero_vad.model = $0
        return SherpaOnnxCreateVoiceActivityDetector(&v, 60)
      })
    else {
      SherpaOnnxDestroySpeakerEmbeddingExtractor(e)
      throw Failure("无法加载 Silero VAD")
    }
    speaker = e
    vad = d
    dim = Int(SherpaOnnxSpeakerEmbeddingExtractorDim(e))
  }
  deinit {
    SherpaOnnxDestroyVoiceActivityDetector(vad)
    SherpaOnnxDestroySpeakerEmbeddingExtractor(speaker)
  }
  func embed(_ x: Samples) -> Samples {
    guard x.count >= 7168, let st = SherpaOnnxSpeakerEmbeddingExtractorCreateStream(speaker) else {
      return []
    }
    defer { SherpaOnnxDestroyOnlineStream(st) }
    SherpaOnnxOnlineStreamAcceptWaveform(st, 16000, x, Int32(x.count))
    SherpaOnnxOnlineStreamInputFinished(st)
    guard SherpaOnnxSpeakerEmbeddingExtractorIsReady(speaker, st) != 0,
      let p = SherpaOnnxSpeakerEmbeddingExtractorComputeEmbedding(speaker, st)
    else { return [] }
    defer { SherpaOnnxSpeakerEmbeddingExtractorDestroyEmbedding(p) }
    return unit(Array(UnsafeBufferPointer(start: p, count: dim)))
  }
  func speech(_ x: Samples) -> Bool {
    SherpaOnnxVoiceActivityDetectorAcceptWaveform(vad, x, Int32(x.count))
    while SherpaOnnxVoiceActivityDetectorEmpty(vad) == 0 { SherpaOnnxVoiceActivityDetectorPop(vad) }
    return SherpaOnnxVoiceActivityDetectorDetected(vad) != 0
  }
}
// 512 samples per tick. Only verified frames are written into the delay line.
final class Gate {
  let model: Models, target: Samples, threshold: Float
  let shortCommands: Bool
  var training: CommandTraining?
  var templates = [Samples]()
  private var segmentID = 0
  private var tags = [Int](repeating: 0, count: 52)
  var onSegment: ((Int) -> Void)?
  private(set) var outputID = 0
  var segmentFrames = 0
  var distances = [Samples]()
  var enrollmentGoal = 192000
  var noise: Float = 0.001
  var quality = "等待人声"
  private(set) var recovered = false
  // A second opinion on the first conventional window only. Never change
  // the VAD, accelerated path, rechecks, speaker switches or relayed PCM.
  private func distanceCheck(_ raw: Samples, limit: Float, talking: Bool) -> Bool {
    guard distances.count == 3, raw.count == target.count, history.count >= 20,
      dot(raw, target) >= max(0.32, limit - 0.16)
    else { return false }
    let samples = history.flatMap { $0 }
    let level = Acoustics.level(samples)
    guard level > max(0.001, noise * 2), level < 0.09 else { return false }
    let v = model.embed(Acoustics.prepare(samples, noise: noise))
    guard v.count == target.count, dot(v, target) >= max(0.32, limit - 0.16) else { return false }
    let votes = distances.map { dot(v, $0) }.sorted(by: >)
    let center = unit(
      zip(distances[0], zip(distances[1], distances[2])).map { $0.0 + $0.1.0 + $0.1.1 })
    return votes[1] >= max(0.50, limit)
      && votes[2] >= (talking ? max(0.52, limit + 0.02) : max(0.45, limit - 0.05))
      && dot(v, center) >= max(0.50, limit)
  }
  func similarity(_ vector: Samples, brief: Bool) -> Float {
    guard vector.count == target.count else { return -1 }
    let base = dot(vector, target)
    guard brief, shortCommands, base >= 0.32, let best = templates.map({ dot(vector, $0) }).max()
    else { return base }
    return max(base, 0.6 * base + 0.4 * best)
  }
  var history = [Samples](), pending = 0, active = false
  var delay = Array(repeating: Samples(repeating: 0, count: 512), count: 52)
  var tick = 0, score: Float?, decision = "等待说话", enrollment = Samples()
  init(_ m: Models, _ t: Samples, _ limit: Float, shortCommands: Bool = false) {
    self.shortCommands = shortCommands
    model = m
    target = t
    threshold = limit
    SherpaOnnxVoiceActivityDetectorReset(m.vad)
  }
  // A segment may speed up only before its first release. Once selected,
  // keep that lag until silence so every PCM frame has exactly one slot.
  var adaptive = false
  private var clock = 0, lastScheduled = -1, lag: Int?
  private var expedited = false, decided = false
  var initialLag: Int?
  // Trust is local to a single VAD segment. Only two consecutive direct
  // matches grant it. A contextual decision never replenishes the budget.
  private var streak = 0, remaining = 0
  private func resetTrust() {
    streak = 0
    remaining = 0
  }
  private func directMatch() {
    streak = min(2, streak + 1)
    if streak == 2 { remaining = 2 }
  }
  private func confirmDip(_ score: Float, limit: Float) -> Bool {
    guard remaining > 0, history.count > 16 else { return false }
    let ordinary = streak == 2 && score >= max(0.40, limit - 0.05)
    // Extra tolerance only for sustained speech with strong
    // evidence at both time scales. Restrict a second dip to near misses.
    let floor: Float = remaining == 2 ? max(0.36, limit - 0.14) : max(0.45, limit - 0.05)
    let sustained = history.count >= 32 && score >= floor
    guard ordinary || sustained else { return false }
    let context = model.embed(history.suffix(32).flatMap { $0 })
    guard context.count == target.count else { return false }
    let affinity = dot(context, target)
    return (ordinary && affinity >= max(0.54, limit + 0.04))
      || (sustained && affinity >= max(0.70, limit + 0.14))
  }
  private func schedule(_ hold: Int) {
    guard pending > hold else { return }
    let start = clock - pending + 1
    if lag == nil {
      let chosen = max(pending - 1, lastScheduled + 1 - start)
      lag = chosen
      initialLag = chosen
    }
    guard let d = lag else { return }
    for i in stride(from: pending - 1, through: hold, by: -1) {
      let when = clock - i + d
      precondition(when > lastScheduled && when >= clock && when - clock < 51)
      tags[(tick + 1 + when - clock) % 52] = segmentID
      delay[(tick + 1 + when - clock) % 52] = history[history.count - 1 - i]
      lastScheduled = when
    }
  }
  private func adaptiveCheck(_ talking: Bool) {
    let n = history.count
    // Early decisions use only the primary profile. Never lower the user's
    // threshold or accept a short command when that mode is disabled.
    if !decided && talking && (shortCommands || n >= 32)
      && (n == 14 || n == 16 || n == 22 || n == 32)
    {
      let v = model.embed(history.flatMap { $0 })
      let raw = v.count == target.count ? dot(v, target) : -1
      let margin: Float = n == 16 ? 0.06 : 0.08
      let floor: Float = n == 16 ? 0.56 : 0.58
      if raw >= max(floor, threshold + margin) {
        expedited = true
        streak = 1
        decided = true
        score = raw
        verdict = 1
        decision = "快速通过"
        schedule(11)
        pending = 11
      } else {
        decision = "继续核验"
      }
      return
    }
    let due =
      expedited ? pending >= 14 : (pending >= 48 || (pending >= 36 && n == 48 && pending < n))
    guard due || !talking else { return }
    decided = true
    let hold = talking ? (expedited ? 11 : 24) : 0
    let brief = n < 32
    if !brief || (shortCommands && n >= 16) {
      let vec = model.embed(history.suffix(expedited ? 16 : 48).flatMap { $0 })
      let value =
        expedited
        ? (vec.count == target.count ? dot(vec, target) : -1) : similarity(vec, brief: n < 42)
      score = value
      let limit = brief ? max(0.40, threshold) : threshold
      if value < limit && !expedited && pending == n && !recovered
        && distanceCheck(vec, limit: limit, talking: talking)
      {
        recovered = true
        verdict = 1
        decision = "多距离复核通过"
        schedule(hold)
      } else if value >= limit {
        if expedited { directMatch() }
        verdict = 1
        decision = brief ? "短指令已通过" : "已通过"
        schedule(hold)
      } else {
        if talking && expedited && confirmDip(value, limit: limit) {
          remaining -= 1
          verdict = 1
          decision = "连续语音复核通过"
          schedule(hold)
        } else {
          resetTrust()
          verdict = 0
          decision = "已拦截"
        }
        streak = 0
      }
    } else {
      decision = "语音太短，请说完整句"
    }
    pending = hold
  }
  var verdict: Int = -1
  func endAuthorization() {
    active = false
    pending = 0
    history.removeAll()
    segmentFrames = 0
    resetTrust()
    tags = Array(repeating: 0, count: 52)
    outputID = 0
    lastScheduled = -1
    delay = Array(repeating: Samples(repeating: 0, count: 512), count: 52)
  }
  func step(_ frame: Samples) -> Samples {
    clock += 1
    verdict = -1
    // Amplify only the detector input. Keep original PCM for relay and embeddings.
    let talking = model.speech(frame.map { min(1, max(-1, $0 * 4)) })
    let level = Acoustics.level(frame)
    if !talking && !active {
      let rate: Float = level < noise ? 0.12 : 0.015
      noise += rate * (min(level, noise * 3) - noise)
      noise = max(0.0001, noise)
    }
    quality =
      level < 0.0001
      ? "无信号"
      : (!talking
        ? (noise > 0.008 ? "背景声偏高" : "等待人声")
        : (level < 0.003 ? "声音偏小" : (level < noise * 3 ? "背景声偏高" : "收音清晰")))
    history.append(frame)
    if history.count > 48 { history.removeFirst() }
    if talking && !active {
      segmentID += 1
      onSegment?(segmentID)
      recovered = false
      resetTrust()
      lag = nil
      initialLag = nil
      expedited = false
      decided = false
      pending = history.count - 1
      active = true
      decision = "正在比对"
      score = nil
    }
    if active {
      pending += 1
      segmentFrames += 1
      if let training = training {
        if !talking {
          if segmentFrames > 41 {
            training.hint = "一次只读一个词，请重读"
          } else if history.count < 16 {
            training.hint = "太短了，请稍慢重读"
          } else {
            training.accept(model.embed(history.flatMap { $0 }), owner: target)
          }
        }
      } else if target.isEmpty {
        if talking && enrollment.count < enrollmentGoal { enrollment += frame }
      } else if adaptive {
        adaptiveCheck(talking)
      } else if pending >= 48 || !talking
        || (pending >= 36 && history.count == 48 && pending < history.count)
      {
        let brief = history.count < 32
        if !brief || (shortCommands && history.count >= 16) {
          let vec = model.embed(history.flatMap { $0 })
          let value = similarity(vec, brief: history.count < 42)
          score = value
          let hold = talking ? 24 : 0
          if value >= (brief ? max(0.40, threshold) : threshold) {
            verdict = 1
            decision = brief ? "短指令已通过" : "已通过"
            for i in hold..<pending {
              tags[(tick - i + 52) % 52] = segmentID
              delay[(tick - i + 52) % 52] = history[history.count - 1 - i]
            }
          } else {
            verdict = 0
            decision = brief ? "短指令未通过，请说长些" : "已拦截"
          }
        } else {
          decision = shortCommands ? "语音太短，请说完整句" : "语音太短，可开启短指令"
        }
        pending = talking ? 24 : 0
      }
    }
    if !talking {
      if active {
        resetTrust()
        segmentFrames = 0
        history.removeAll()
        pending = 0
        active = false
      }
      if history.count > 7 { history.removeFirst() }
    }
    tick = (tick + 1) % 52
    outputID = tags[tick]
    tags[tick] = 0
    let out = delay[tick]
    delay[tick] = Samples(repeating: 0, count: 512)
    return out
  }
}

enum Acoustics {
  static func level(_ x: Samples) -> Float { sqrt(dot(x, x) / Float(max(1, x.count))) }
  // 80 Hz high-pass, soft suppression of low-level background, window
  // RMS normalization with peak protection and a maximum gain of 8x.
  static func prepare(_ x: Samples, noise: Float) -> Samples {
    guard !x.isEmpty else { return [] }
    var y = x
    var prev: Float = 0
    var h: Float = 0
    var g: Float = 1
    var peak: Float = 0
    for start in stride(from: 0, to: x.count, by: 320) {
      let end = min(x.count, start + 320)
      var energy: Float = 0
      for i in start..<end {
        h = 0.969 * (h + x[i] - prev)
        prev = x[i]
        y[i] = h
        energy += h * h
      }
      let r = sqrt(energy / Float(end - start))
      let goal = max(0.25, min(1, (r - noise) / max(noise * 2, 0.0001)))
      for i in start..<end {
        g += (goal - g) * 0.02
        y[i] *= g
        peak = max(peak, abs(y[i]))
      }
    }
    let gain = min(8, 0.09 / max(level(y), 0.0001), 0.96 / max(peak, 0.0001))
    return y.map { $0 * gain }
  }
  static func enroll(_ pcm: Samples, model: Models, owner: Samples, noise: Float) throws -> Samples
  {
    guard pcm.count >= 128000, owner.count == 192 else { throw Failure("请先注册普通声纹，再录满 8 秒") }
    var parts = [Samples]()
    for i in 0..<2 {
      let x = Array(pcm[i * 64000..<(i + 1) * 64000])
      guard level(x) > max(0.001, noise * 2) else { throw Failure("人声偏弱，请靠近一点或减小背景声后重录") }
      let v = model.embed(prepare(x, noise: noise))
      guard v.count == 192, dot(v, owner) >= 0.54 else { throw Failure("与普通声纹差异较大，请本人在安静环境重录") }
      parts.append(v)
    }
    guard dot(parts[0], parts[1]) >= 0.50 else { throw Failure("前后两段声音差异较大，请保持距离重录") }
    return unit(zip(parts[0], parts[1]).map(+))
  }
}
struct VoiceBank: Codable {
  let main: Samples
  var commands: [Samples]
  var positions: [String: Samples]? = nil
  var microphone: String? = nil
  var valid: Bool {
    (commands.isEmpty || commands.count == CommandTraining.words.count)
      && (positions ?? [:]).allSatisfy {
        ["0", "1", "2"].contains($0.key) && $0.value.count == 192
          && abs(dot($0.value, $0.value) - 1) < 0.001
      } && ([main] + commands).allSatisfy { $0.count == 192 && abs(dot($0, $0) - 1) < 0.001 }
  }
  func save(_ url: URL) throws {
    guard valid else { throw Failure("声纹不完整，请重新录制") }
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(self).write(to: url, options: .atomic)
  }
}
final class CommandTraining {
  static let words = ["关机", "打开", "暂停", "继续", "确认", "取消"]
  var templates = [Samples]()
  var first: Samples?
  var count: Int { templates.count * 2 + (first == nil ? 0 : 1) }
  var complete: Bool { templates.count == Self.words.count }
  var hint = "说一次，然后停顿，等序号更新"
  func accept(_ vector: Samples, owner: Samples) {
    guard !complete else { return }
    guard vector.count == owner.count, dot(vector, owner) >= 0.32 else {
      hint = "与普通声纹差异较大，请稍慢重读"
      return
    }
    if let a = first {
      guard dot(a, vector) >= 0.32 else {
        first = nil
        hint = "两遍差异较大，请重新读这个词"
        return
      }
      templates.append(unit(zip(a, vector).map(+)))
      first = nil
      hint = "已收录，请读下一个词"
    } else {
      first = vector
      hint = "已收录第一遍，请再说一次"
    }
  }
}
