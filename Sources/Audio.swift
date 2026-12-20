import AVFoundation
import AudioToolbox
import CoreAudio
import Foundation

struct Device: Identifiable, Equatable {
  var objectID: AudioDeviceID = 0
  let id: String, name: String
  static func list(_ input: Bool, includeAll: Bool = false) -> [Device] {
    var p = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0
    )
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(1, &p, 0, nil, &size) == 0, size > 0 else { return [] }
    var ids = [AudioDeviceID](repeating: 0, count: Int(size) / 4)
    guard AudioObjectGetPropertyData(1, &p, 0, nil, &size, &ids) == 0 else { return [] }
    return ids.compactMap { id in
      func string(_ key: UInt32) -> String {
        var a = AudioObjectPropertyAddress(
          mSelector: key, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var str: Unmanaged<CFString>?
        var n = UInt32(MemoryLayout<CFString>.size)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &n, &str) == 0 else { return "" }
        return str?.takeRetainedValue() as String? ?? ""
      }
      var a = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyStreams,
        mScope: input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput,
        mElement: 0)
      var n: UInt32 = 0
      guard AudioObjectGetPropertyDataSize(id, &a, 0, nil, &n) == 0, n > 0 else { return nil }
      let name = string(kAudioObjectPropertyName)
      let uid = string(kAudioDevicePropertyDeviceUID)
      let isLoopback = uid == VirtualMicrophone.uid || name.lowercased().contains("blackhole")
      guard !uid.isEmpty, includeAll || isLoopback != input else { return nil }
      return Device(objectID: id, id: uid, name: name)
    }
  }
}
final class Pipe: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
  var session: AVCaptureSession?
  var adaptive = false
  var sendAudio = false
  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard let fmt = CMSampleBufferGetFormatDescription(sampleBuffer),
      let desc = CMAudioFormatDescriptionGetStreamBasicDescription(fmt)?.pointee,
      desc.mSampleRate == 16000, desc.mChannelsPerFrame == 1, desc.mBitsPerChannel == 16,
      let block = CMSampleBufferGetDataBuffer(sampleBuffer)
    else {
      fail?("格式不兼容，请切换到兼容模式")
      return
    }
    let bytes = CMBlockBufferGetDataLength(block)
    guard bytes > 0, bytes % 2 == 0 else { return }
    var pcm = [Int16](repeating: 0, count: bytes / 2)
    let result = pcm.withUnsafeMutableBytes {
      CMBlockBufferCopyDataBytes(
        block, atOffset: 0, dataLength: bytes, destination: $0.baseAddress!)
    }
    guard result == 0 else {
      fail?("读取音频失败")
      return
    }
    consume(pcm.map { Float($0) / 32768 })
  }
  func openCapture(_ uid: String) throws {
    guard let dev = AVCaptureDevice(uniqueID: uid), dev.hasMediaType(.audio) else {
      throw Failure("找不到麦克风，请切换到兼容模式")
    }
    let input = try AVCaptureDeviceInput(device: dev)
    let session = AVCaptureSession()
    let out = AVCaptureAudioDataOutput()
    guard session.canAddInput(input) else { throw Failure("麦克风不可用，请切换到兼容模式") }
    session.addInput(input)
    guard session.canAddOutput(out) else { throw Failure("无法启动录音，请切换到兼容模式") }
    session.addOutput(out)
    out.audioSettings = [
      AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000.0, AVNumberOfChannelsKey: 1,
      AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsNonInterleaved: false,
    ]
    out.setSampleBufferDelegate(self, queue: capture)
    self.session = session
    session.startRunning()
    guard session.isRunning else { throw Failure("采集启动失败，请切换到兼容模式") }
  }
  var mic: AudioQueueRef?, sink: AudioQueueRef?
  let capture = DispatchQueue(label: "voice.capture"),
    playback = DispatchQueue(label: "voice.playback")
  let worker = DispatchQueue(label: "voice.model", qos: .userInitiated)
  private let lock = NSLock()
  private var sealed = false, queued = 0, resetting = false
  var touch: TouchStream?
  var resetSpeech: (() -> Void)?
  private var sinkUID: String?
  private var suppressAudio: Bool {
    lock.lock()
    defer { lock.unlock() }
    return sealed || resetting
  }
  var registering = false
  func seal() {
    lock.lock()
    sealed = true
    lock.unlock()
  }
  private func finishChunk(_ n: Int) {
    lock.lock()
    queued -= n
    lock.unlock()
  }
  private var closed: Bool {
    lock.lock()
    defer { lock.unlock() }
    return sealed
  }
  var fifo = [Samples](), leftover = Samples()
  var process: ((Samples) -> Samples)?, fail: ((String) -> Void)?
  var format = AudioStreamBasicDescription(
    mSampleRate: 16000, mFormatID: kAudioFormatLinearPCM,
    mFormatFlags: kAudioFormatFlagsNativeFloatPacked, mBytesPerPacket: 4, mFramesPerPacket: 1,
    mBytesPerFrame: 4, mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0)
  func check(_ s: OSStatus) throws { if s != 0 { throw Failure("音频设备错误 (\(s))，请检查权限和设备后重试") } }
  func setup(_ q: AudioQueueRef, _ id: String, _ input: Bool) throws {
    var uid = id as CFString
    try check(
      withUnsafePointer(to: &uid) {
        AudioQueueSetProperty(
          q, kAudioQueueProperty_CurrentDevice, $0, UInt32(MemoryLayout<CFString>.size))
      })
    for _ in 0..<(input || !adaptive ? 4 : 2) {
      var b: AudioQueueBufferRef?
      try check(AudioQueueAllocateBuffer(q, 2048, &b))
      guard let buf = b else { throw Failure("音频缓冲区不可用") }
      if !input {
        memset(buf.pointee.mAudioData, 0, 2048)
        buf.pointee.mAudioDataByteSize = 2048
      }
      try check(AudioQueueEnqueueBuffer(q, buf, 0, nil))
    }
    try check(AudioQueueStart(q, nil))
  }
  private func openSink(_ out: String) throws {
    sinkUID = out
    try check(
      AudioQueueNewOutputWithDispatchQueue(&sink, &format, 0, playback) { [weak self] q, b in
        guard let self = self, !self.suppressAudio else { return }
        if self.fifo.isEmpty {
          memset(b.pointee.mAudioData, 0, 2048)
        } else {
          let samples = self.fifo.removeFirst()
          samples.withUnsafeBytes {
            b.pointee.mAudioData.copyMemory(from: $0.baseAddress!, byteCount: 2048)
          }
        }
        b.pointee.mAudioDataByteSize = 2048
        if AudioQueueEnqueueBuffer(q, b, 0, nil) != 0 { self.fail?("输出中断") }
      })
    try setup(sink!, out, false)
  }
  // Keep the capture session alive. Quiesce the old output before dropping
  // pending model work, delayed segments, PCM and device buffers.
  func revokeAuthorization() throws {
    guard let touch else { return }
    lock.lock()
    resetting = true
    lock.unlock()
    let old = sink
    if let q = old { AudioQueueStop(q, true) }
    capture.sync {}
    worker.sync {
      touch.revoke()
      resetSpeech?()
      leftover.removeAll()
    }
    playback.sync { fifo.removeAll() }
    if let q = old {
      try check(AudioQueueDispose(q, true))
      sink = nil
    }
    lock.lock()
    resetting = false
    lock.unlock()
    if old != nil, let uid = sinkUID { try openSink(uid) }
  }
  func start(input: String, output: String?, legacy: Bool) throws {
    sendAudio = output != nil
    if let out = output { try openSink(out) }
    if !legacy {
      try openCapture(input)
      return
    }
    try check(
      AudioQueueNewInputWithDispatchQueue(&mic, &format, 0, capture) { [weak self] q, b, _, _, _ in
        guard let self = self, !self.closed else { return }
        let data = Samples(
          UnsafeBufferPointer(
            start: b.pointee.mAudioData.assumingMemoryBound(to: Float.self),
            count: Int(b.pointee.mAudioDataByteSize) / 4))
        guard AudioQueueEnqueueBuffer(q, b, 0, nil) == 0 else {
          self.fail?("输入中断")
          return
        }
        self.consume(data)
      })
    try setup(mic!, input, true)
  }
  func consume(_ data: Samples) {
    // Limit queued audio by duration, independent of hardware callback size.
    lock.lock()
    if sealed || resetting || data.isEmpty {
      lock.unlock()
      return
    }
    if queued + data.count > (registering ? 32000 : 16000) {
      sealed = true
      lock.unlock()
      fail?("音频处理跟不上，请关闭高负载应用后重试")
      return
    }
    queued += data.count
    lock.unlock()
    self.worker.async {
      defer { self.finishChunk(data.count) }
      if self.suppressAudio { return }
      self.leftover += data
      while self.leftover.count >= 512 && !self.suppressAudio {
        let x = Array(self.leftover.prefix(512))
        self.leftover.removeFirst(512)
        if let y = self.process?(x), self.sendAudio {
          self.playback.async {
            guard !self.suppressAudio else { return }
            if self.fifo.count < 16 { self.fifo.append(y) } else { self.fail?("输出积压，已停止") }
          }
        }
      }
    }
  }
  func stop() {
    seal()
    if let q = sink { AudioQueueStop(q, true) }
    session?.stopRunning()
    session = nil
    for q in [mic, sink].compactMap({ $0 }) {
      AudioQueueStop(q, true)
      AudioQueueDispose(q, true)
    }
    mic = nil
    sink = nil
    capture.sync {}
    worker.sync {
      process = nil
      resetSpeech = nil
      touch = nil
      leftover = []
      sendAudio = false
    }
    playback.sync { fifo = [] }
  }
}
