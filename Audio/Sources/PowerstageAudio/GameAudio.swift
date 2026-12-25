import AVFoundation
import PowerstageCore
import QuartzCore

private let VOLUME: Float = 0.6
private let DUCKING: Float = 0.5
// Measured with Daniel: speaks 1.35 times as fast as the default, the rate that audio.ts asks for.
private let SPEECH_RATE: Float = 0.56
private let SEVERITY_WORDS = ["", "one", "two", "three", "four", "five", "six"]

func phrase(for note: PaceNote) -> String {
  let severity = SEVERITY_WORDS.indices.contains(note.severity) ? SEVERITY_WORDS[note.severity] : ""
  let ending = " \(severity)\(note.isLong ? " long" : "")"
  switch note.kind {
  case .left: return "left" + ending
  case .right: return "right" + ending
  case .crest: return "over crest"
  case .jump: return "jump"
  case .chicaneLeft: return "chicane left"
  case .chicaneRight: return "chicane right"
  case .hairpinLeft: return "hairpin left"
  case .hairpinRight: return "hairpin right"
  case .finish: return "finish"
  }
}

func noteToCall(_ upcoming: [PaceNote], arc: Double, speed: Double) -> PaceNote? {
  upcoming.first.flatMap { $0.start - arc < 60 + speed * 2.6 ? $0 : nil }
}

func makeEngine(_ synth: Synth) -> AVAudioEngine {
  let engine = AVAudioEngine()
  let format = AVAudioFormat(standardFormatWithSampleRate: SAMPLE_RATE, channels: 2)!
  let render = synth.render
  let source = AVAudioSourceNode(format: format) { _, _, count, list in
    let buffers = UnsafeMutableAudioBufferListPointer(list)
    guard let left = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
    render(left, Int(count))
    for index in 1..<buffers.count { buffers[index].mData?.copyMemory(from: left, byteCount: Int(count) * MemoryLayout<Float>.size) }
    return noErr
  }
  engine.attach(source)
  engine.connect(source, to: engine.mainMixerNode, format: format)
  return engine
}

/// Owns the audio device, away from the main thread because starting it can take longer than a frame.
private final class Output {
  private let synth: Synth
  private let queue = DispatchQueue(label: "powerstage.audio", qos: .userInitiated)
  private var engine: AVAudioEngine?
  private var isWanted = false

  init(_ synth: Synth) {
    self.synth = synth
    let center = NotificationCenter.default
    // The engine stops by itself when the television or its sound format changes.
    center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil) { [weak self] _ in self?.restore(rebuilds: false) }
    #if !os(macOS)
    center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in self?.restore(rebuilds: true) }
    center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
      let hasEnded = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue
      if hasEnded { self?.restore(rebuilds: false) }
    }
    #endif
  }

  func setRunning(_ isRunning: Bool) {
    queue.async { [self] in
      isWanted = isRunning
      isRunning ? start() : engine?.pause()
    }
  }

  private func restore(rebuilds: Bool) {
    queue.async { [self] in
      if rebuilds { engine = nil }
      if isWanted { start() }
    }
  }

  private func start() {
    do {
      #if !os(macOS)
      try AVAudioSession.sharedInstance().setCategory(.ambient)
      try AVAudioSession.sharedInstance().setActive(true)
      #endif
      let ready = engine ?? makeEngine(synth)
      engine = ready
      if !ready.isRunning { try ready.start() }
    } catch {
      NSLog("GAME sound failed: %@", String(describing: error))
    }
  }
}

/// Renders engines one at a time and keeps them, because the render thread may still read an old one.
private final class Workshop {
  private let synth: Synth
  private let queue = DispatchQueue(label: "powerstage.engine", qos: .userInitiated)
  private var parts: [CarId: [Int: EngineParts]] = [:]

  init(_ synth: Synth) { self.synth = synth }

  func fit(_ car: CarId, exhaustLevel: Int) {
    queue.async { [self] in
      let started = CACurrentMediaTime()
      let engine = parts[car]?[exhaustLevel] ?? EngineParts(car, exhaustLevel: exhaustLevel)
      parts[car, default: [:]][exhaustLevel] = engine
      synth.install(engine)
      NSLog("GAME engine sound of %@ ready in %.0f ms", car.rawValue, (CACurrentMediaTime() - started) * 1000)
    }
  }
}

/// audio.ts. Everything but its creation belongs to one thread, the one that steps the game.
public final class GameAudio {
  public enum BeepKind { case count, go }

  private let synth: Synth
  private let output: Output
  private let speech = AVSpeechSynthesizer()
  private let voice: AVSpeechSynthesisVoice?
  private var mix = SoundMix()
  private var isMuted: Bool
  private var isRunning = false
  private var lastCalled = 0
  private var car: CarId
  private var exhaustLevel = 0
  private let workshop: Workshop

  /// Makes no sound yet, but takes a while: create it where the game loads.
  public init(isMuted: Bool, car: CarId = .yaris) {
    (self.isMuted, self.car) = (isMuted, car)
    synth = Synth(volume: isMuted ? 0 : VOLUME)
    output = Output(synth)
    workshop = Workshop(synth)
    mix.voice = EngineVoice(car)
    workshop.fit(car, exhaustLevel: 0)
    let british = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-GB" }
    voice = british.first { $0.name.contains("Daniel") } ?? british.first
  }

  /// Changes the engine in the background, in well under a second. Call it in the menus.
  public func change(to next: CarId, exhaustLevel nextLevel: Int = 0) {
    if next == car, nextLevel == exhaustLevel { return }
    (car, exhaustLevel) = (next, nextLevel)
    mix.voice = EngineVoice(next, exhaustLevel: nextLevel)
    workshop.fit(next, exhaustLevel: nextLevel)
  }

  /// Also resumes.
  public func start() {
    (lastCalled, isRunning) = (0, true)
    synth.setVolume(isMuted ? 0 : VOLUME)
    output.setRunning(true)
  }

  public func pause() {
    isRunning = false
    speech.stopSpeaking(at: .immediate)
    output.setRunning(false)
  }

  public func update(_ frame: AudioFrame, delta: Double) {
    if isRunning { mix.update(frame, delta: delta, synth: synth) }
  }

  /// Call it every frame, because it also lowers the car while the co-driver speaks.
  public func callNote(_ upcoming: [PaceNote], arc: Double, speed: Double) {
    if isMuted || !isRunning { return }
    let isSpeaking = speech.isSpeaking
    synth.setVolume(isSpeaking ? VOLUME * DUCKING : VOLUME)
    guard !isSpeaking, let note = noteToCall(upcoming, arc: arc, speed: speed), note.id != lastCalled else { return }

    lastCalled = note.id
    let utterance = AVSpeechUtterance(string: phrase(for: note))
    utterance.voice = voice
    utterance.rate = SPEECH_RATE
    speech.speak(utterance)
  }

  public func beep(_ kind: BeepKind) {
    switch kind {
    case .count: synth.send(.beep(frequency: 520, seconds: 0.16))
    case .go: synth.send(.beep(frequency: 1040, seconds: 0.7))
    }
  }

  public func setMuted(_ next: Bool) {
    isMuted = next
    synth.setVolume(isMuted ? 0 : VOLUME)
    if isMuted { speech.stopSpeaking(at: .immediate) }
  }
}
