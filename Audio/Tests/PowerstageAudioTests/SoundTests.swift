import Accelerate
import AVFoundation
@testable import PowerstageCore
import XCTest
@testable import PowerstageAudio

private let STEP = 768
private let SECONDS = 14

/// The generator that golden/audio.ts puts in the place of Math.random.
private func seeded(_ seed: Int32) -> () -> Double {
  var state = seed
  func shifted(_ value: Int32, _ by: Int32) -> Int32 { Int32(bitPattern: UInt32(bitPattern: value) >> UInt32(by)) }
  return {
    state = state &+ 0x6d2b79f5
    var mixed = (state ^ shifted(state, 15)) &* (1 | state)
    mixed = (mixed &+ (mixed ^ shifted(mixed, 7)) &* (61 | mixed)) ^ mixed
    return Double(UInt32(bitPattern: mixed ^ shifted(mixed, 14))) / 4294967296
  }
}

/// sceneAt of golden/audio.ts.
private func scene(at time: Double) -> AudioFrame {
  func frame(_ rpm: Double, _ throttle: Double, _ speed: Double, slip: Double = 0, impact: Double = 0, isAirborne: Bool = false, isPaved: Bool = false, isOffRoad: Bool = false, gear: Int = 1) -> AudioFrame {
    AudioFrame(rpm: rpm, gear: gear, throttle: throttle, speed: speed, slip: slip, impact: impact, isAirborne: isAirborne, isOffRoad: isOffRoad, isPaved: isPaved)
  }
  switch time {
  case ..<1: return frame(900 + 3600 * time, 0, 0)
  case ..<4: return frame(3000 + 1700 * (time - 1), 1, 12 * (time - 1), slip: 0.1, gear: 1 + Int((time - 1) * 1.5))
  case ..<5: return frame(7600 - 2500 * (time - 4), 0, 36, slip: 0.05)
  case ..<6.5: return frame(5200, 0.7, 30, slip: 0.8)
  case ..<8: return frame(5600, 0.6, 28, slip: 0.55, isPaved: true)
  case ..<9.5: return frame(5600, 0.6, 28, slip: 0.95, isPaved: true)
  case ..<10.5: return frame(4800, 0.5, 25, slip: 0.7, isPaved: true, isOffRoad: true)
  case ..<11: return frame(7000, 1, 40, isAirborne: true)
  case ..<11.5: return frame(6000, 0.4, 38, slip: 0.3, impact: 6)
  case ..<13: return frame(8200, 1, 55)
  default: return frame(3000, 0.2, 10)
  }
}

private let parts = EngineParts()

private func makeSynth(_ random: () -> Double = seeded(9)) -> Synth {
  let synth = Synth(volume: 0.6, random: random)
  synth.install(parts)
  return synth
}

private func renderScene() -> [Float] {
  let random = seeded(9)
  let synth = makeSynth(random)
  var mix = SoundMix()
  let render = synth.render
  var samples = [Float](repeating: 0, count: SECONDS * 48000)
  for start in stride(from: 0, to: samples.count, by: STEP) {
    let time = Double(start) / 48000
    if start == 0 || start == STEP * 30 { synth.send(.beep(frequency: 520, seconds: 0.16)) }
    if start == STEP * 62 { synth.send(.beep(frequency: 1040, seconds: 0.7)) }
    if time > 11.9 && time < 12.8 { synth.setVolume(time > 12 && time < 12.6 ? 0.3 : 0.6) }
    if start == STEP * 850 { synth.setVolume(0) }
    if start == STEP * 870 { synth.setVolume(0.6) }
    mix.update(scene(at: time), delta: start == 0 ? 0 : 0.016, synth: synth, random: random)
    samples.withUnsafeMutableBufferPointer { render($0.baseAddress! + start, STEP) }
  }
  return samples
}

private func decibels(_ power: Float) -> Float { 10 * log10(max(power, 1e-12)) }

/// Power per octave from 31 Hz up, over the Hann windows of 4096 samples that fit in the range.
private func octaves(_ samples: ArraySlice<Float>) -> [Float] {
  let size = 4096
  let transform = vDSP.DFT(count: size, direction: .forward, transformType: .complexComplex, ofType: Float.self)!
  let window = vDSP.window(ofType: Float.self, usingSequence: .hanningNormalized, count: size, isHalfWindow: false)
  var bands = [Float](repeating: 0, count: 9)
  let silence = [Float](repeating: 0, count: size)
  var windows = 0
  for start in stride(from: samples.startIndex, through: samples.endIndex - size, by: size / 2) {
    let (real, imaginary) = transform.transform(inputReal: vDSP.multiply(samples[start..<start + size], window), inputImaginary: silence)
    windows += 1
    for bin in 3..<size / 2 {
      let frequency = Float(bin) * 48000 / Float(size)
      let band = min(8, max(0, Int(log2(frequency / 31.25))))
      bands[band] += (real[bin] * real[bin] + imaginary[bin] * imaginary[bin]) / Float(size * size)
    }
  }
  return bands.map { decibels($0 / Float(windows)) }
}

final class SoundTests: XCTestCase {
  func testMatchesTheBrowser() throws {
    let mine = renderScene()
    let file = try Data(contentsOf: Bundle.module.url(forResource: "browser", withExtension: "f32", subdirectory: "Golden")!)
    let browser = file.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    if let path = ProcessInfo.processInfo.environment["POWERSTAGE_SOUND"] { try mine.withUnsafeBytes { try Data($0).write(to: URL(fileURLWithPath: path)) } }
    XCTAssertEqual(mine.count, browser.count)

    let scenes: [(String, Double, Double)] = [
      ("countdown", 0, 1), ("full throttle", 1, 4), ("lift", 4, 5), ("snow slide", 5, 6.5), ("tarmac grip", 6.7, 8), ("tarmac squeal", 8, 9.5),
      ("grass", 9.6, 10.5), ("airborne", 10.5, 11), ("impact", 11, 11.5), ("top speed", 11.5, 12), ("ducked", 12.2, 12.6), ("muted", 13.75, 13.9),
    ]
    for (name, from, to) in scenes {
      let range = Int(from * 48000)..<Int(to * 48000)
      let (a, b) = (mine[range], browser[range])
      let (level, wanted) = (decibels(vDSP.meanSquare(a)), decibels(vDSP.meanSquare(b)))
      let residual = decibels(vDSP.meanSquare(vDSP.subtract(a, b)))
      let spectrum = zip(octaves(a), octaves(b)).map { ($0, $1) }
      let worst = spectrum.filter { $0.1 > wanted - 40 }.map { abs($0.0 - $0.1) }.max() ?? 0
      print(String(format: "sound %@: %.2f dB, browser %.2f dB, worst octave %.2f dB off, difference %.1f dB", name, level, wanted, worst, residual))
      XCTAssertEqual(level, wanted, accuracy: 0.5, name)
      XCTAssertLessThan(worst, 1.5, name)
    }
  }

  /// The engine and mixer of the app, rendered to memory instead of the speakers.
  func testEngineAddsNothing() throws {
    let engine = makeEngine(makeSynth())
    let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
    try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 512)
    try engine.start()
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512)!
    let render = makeSynth().render
    var expected = [Float](repeating: 0, count: 512)
    for _ in 0..<40 {
      XCTAssertEqual(try engine.renderOffline(512, to: buffer), .success)
      render(&expected, 512)
      for channel in 0..<2 {
        let found = UnsafeBufferPointer(start: buffer.floatChannelData![channel], count: 512)
        XCTAssertLessThan(zip(found, expected).map { abs($0 - $1) }.max()!, 1e-5)
      }
    }
    engine.stop()
  }

  func testRenderingAllocatesNothing() throws {
    let synth = makeSynth()
    let render = synth.render
    var mix = SoundMix()
    let samples = UnsafeMutablePointer<Float>.allocate(capacity: STEP)
    allocations = UnsafeMutablePointer<Int>.allocate(capacity: 1)
    renderThread = pthread_self()
    typealias Logger = @convention(c) (UInt32, UInt, UInt, UInt, UInt, UInt32) -> Void
    let logger = try XCTUnwrap(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "malloc_logger")).assumingMemoryBound(to: Logger?.self)
    let count: Logger = { _, _, _, _, _, _ in if pthread_equal(pthread_self(), renderThread) != 0 { allocations.pointee += 1 } }

    allocations.pointee = 0
    logger.pointee = count
    _ = NSMutableData(length: 5000)
    logger.pointee = nil
    XCTAssertGreaterThan(allocations.pointee, 0, "the counter works")

    var total = 0
    for step in 0..<SECONDS * 60 {
      mix.update(scene(at: Double(step) / 60), delta: 1.0 / 60, synth: synth)
      if step % 90 == 0 { synth.send(.beep(frequency: 520, seconds: 0.16)) }
      synth.setVolume(step % 50 < 25 ? 0.3 : 0.6)
      allocations.pointee = 0
      logger.pointee = count
      render(samples, STEP)
      logger.pointee = nil
      total += allocations.pointee
    }
    XCTAssertEqual(total, 0)
  }

  func testSurvivesNonsenseAndAFullQueue() {
    let synth = makeSynth()
    let render = synth.render
    var mix = SoundMix()
    var samples = [Float](repeating: 0, count: STEP)
    for value in [Double.nan, .infinity, -.infinity, -1e9, 1e9, 0] {
      let frame = AudioFrame(rpm: value, gear: 1, throttle: value, speed: value, slip: value, impact: value, isAirborne: false, isOffRoad: false, isPaved: true)
      for _ in 0..<200 { mix.update(frame, delta: value, synth: synth) }
      for _ in 0..<60 {
        render(&samples, STEP)
        XCTAssertTrue(samples.allSatisfy { abs($0) < 1.2 }, "\(value)")
      }
    }
  }

  func testSendingWhileRendering() {
    let synth = makeSynth()
    let render = synth.render
    let done = expectation(description: "rendered")
    DispatchQueue.global().async {
      var samples = [Float](repeating: 0, count: STEP)
      for _ in 0..<200 { render(&samples, STEP) }
      done.fulfill()
    }
    var mix = SoundMix()
    for step in 0..<2000 {
      mix.update(scene(at: Double(step) / 140), delta: 1.0 / 60, synth: synth)
      synth.setVolume(step % 2 == 0 ? 0.3 : 0.6)
      if step % 20 == 0 { usleep(500) }
    }
    wait(for: [done], timeout: 60)
  }

  func testPhrasesMatchTheBrowser() throws {
    let url = Bundle.module.url(forResource: "phrases", withExtension: "json", subdirectory: "Golden")!
    let wanted = try JSONDecoder().decode([String].self, from: Data(contentsOf: url))
    let kinds: [PaceNote.Kind] = [.left, .right, .crest, .jump, .chicaneLeft, .chicaneRight]
    let found = kinds.flatMap { kind in [0, 1, 6].flatMap { severity in [false, true].map { phrase(for: note(kind, severity: severity, isLong: $0)) } } }
    XCTAssertEqual(found, wanted)
  }

  func testStaysQuietUntilTheEngineIsRendered() {
    let synth = Synth(volume: 0.6)
    let render = synth.render
    var mix = SoundMix()
    var samples = [Float](repeating: 0, count: STEP)
    func level() -> Float {
      for _ in 0..<60 {
        mix.update(scene(at: 0.9), delta: 0.016, synth: synth)
        render(&samples, STEP)
      }
      return decibels(vDSP.meanSquare(samples))
    }
    XCTAssertLessThan(level(), -60)
    synth.install(parts)
    XCTAssertGreaterThan(level(), -25)
  }

  /// Octaves of a car's engine alone at full throttle, and how strong the beat of a whole engine cycle is against that of the cylinders.
  private func listen(to car: CarId, rpm: Double, exhaustLevel: Int = 0) -> (octaves: [Float], burble: Float, level: Float) {
    var player = EnginePlayer(EngineParts(car, exhaustLevel: exhaustLevel))
    player.start(0)
    player.aim(rpm: Float(rpm), gains: loopGains(rpm: rpm, load: 1))
    let samples = (0..<96000).map { player.next($0) }.suffix(65536)
    func power(_ order: Double) -> Float {
      let step = 2 * Double.pi * rpm / 120 * order / 48000
      var (real, imaginary) = (0.0, 0.0)
      for (index, sample) in samples.enumerated() {
        let window = 1 - cos(2 * .pi * Double(index) / Double(samples.count))
        (real, imaginary) = (real + Double(sample) * window * cos(step * Double(index)), imaginary + Double(sample) * window * sin(step * Double(index)))
      }
      return Float((real * real + imaginary * imaginary) / pow(Double(samples.count), 2))
    }
    let uneven = [1.0, 2, 3, 5, 6, 7].map(power).reduce(0, +)
    return (octaves(samples), decibels(uneven) - decibels(power(4) + power(8)), decibels(vDSP.meanSquare(samples)))
  }

  func testEveryCarHasItsOwnVoice() {
    let voices = Dictionary(uniqueKeysWithValues: CarId.allCases.map { ($0, listen(to: $0, rpm: 4000)) })
    for (car, voice) in voices { print("voice \(car): burble \(voice.burble), level \(voice.level), octaves \(voice.octaves.map { ($0 * 10).rounded() / 10 })") }
    func top(_ car: CarId) -> Float { voices[car]!.octaves[5...7].map { pow(10, $0 / 10) }.reduce(0, +) }
    // The beat of a five-cylinder lies between those that are measured.
    for car in CarId.allCases where car != .impreza && car != .quattro { XCTAssertGreaterThan(voices[.impreza]!.burble, voices[car]!.burble + 3, "\(car)") }
    for car in [CarId.volvo, .impreza, .yaris] { XCTAssertGreaterThan(decibels(top(.golf)), decibels(top(car)) + 3, "\(car)") }
    for (car, voice) in voices { XCTAssertEqual(voice.level, voices[.yaris]!.level, accuracy: 3, "\(car)") }
    for car in [CarId.golf, .escort] { XCTAssertEqual(EngineVoice(car).turbo, 0) }
  }

  func testExhaustIsHeardButSeldomPops() {
    for car in CarId.allCases {
      let sounds = (0...3).map { listen(to: car, rpm: 6000, exhaustLevel: $0) }
      print("exhaust \(car): level \(sounds.map(\.level)), 2 kHz octave \(sounds.map { $0.octaves[6] })")
      for level in 1...3 {
        XCTAssertGreaterThan(sounds[level].level, sounds[level - 1].level, "\(car) \(level)")
        XCTAssertGreaterThan(sounds[level].octaves[6], sounds[level - 1].octaves[6], "\(car) \(level)")
        XCTAssertEqual(EngineVoice(car, exhaustLevel: level).turbo, EngineVoice(car).turbo)
      }
      XCTAssertLessThan(sounds[3].level, sounds[0].level + 2.5, "\(car)")
    }

    let lifts = 50000
    func share(_ level: Int, rpm: Double) -> Double {
      let (random, chance) = (seeded(5), EngineVoice(.golf, exhaustLevel: level).popChance(rpm: rpm))
      return Double((0..<lifts).filter { _ in Backfire(chance: chance, random: random).count > 0 }.count) / Double(lifts)
    }
    let high = (0...3).map { share($0, rpm: 7000) }
    print("pops at high revs \(high), below \((0...3).map { share($0, rpm: 5500) })")
    for level in 1...3 {
      XCTAssertGreaterThan(high[level], high[level - 1])
      XCTAssertEqual(share(level, rpm: 5500), share(0, rpm: 5500))
    }
    XCTAssertLessThan(high[3], 0.45)
  }

  func testChangesEngineWhileItSounds() {
    let synth = makeSynth()
    let render = synth.render
    var mix = SoundMix()
    var samples = [Float](repeating: 0, count: STEP)
    for car in [CarId.golf, .impreza, .yaris, .golf] {
      synth.install(EngineParts(car))
      mix.voice = EngineVoice(car)
      for _ in 0..<60 {
        mix.update(scene(at: 2), delta: 0.016, synth: synth)
        render(&samples, STEP)
        XCTAssertTrue(samples.allSatisfy { abs($0) < 1.2 })
      }
      XCTAssertGreaterThan(decibels(vDSP.meanSquare(samples)), -25, "\(car)")
    }
  }

  func testCallsOnlyTheNextNoteAndInTime() {
    let notes = [note(.left, start: 200), note(.right, start: 210)]
    XCTAssertNil(noteToCall(notes, arc: 87.9, speed: 20))
    XCTAssertEqual(noteToCall(notes, arc: 88.1, speed: 20)?.kind, .left)
    XCTAssertNil(noteToCall([], arc: 0, speed: 20))
  }

  func testRumble() {
    var rule = RumbleRule()
    XCTAssertNil(rule.next(isAirborne: false, impact: 1, slide: 0.29, delta: 0.05))
    XCTAssertEqual(rule.next(isAirborne: false, impact: 0, slide: 0.8, delta: 0.05), Rumble(seconds: 0.12, strong: 0, weak: 0.28))
    XCTAssertNil(rule.next(isAirborne: false, impact: 0, slide: 0.8, delta: 0.05))
    for _ in 0..<10 { XCTAssertNil(rule.next(isAirborne: true, impact: 0, slide: 0, delta: 0.04)) }
    let landing = rule.next(isAirborne: false, impact: 0, slide: 0, delta: 0.04)
    XCTAssertEqual(landing?.seconds, 0.18)
    XCTAssertEqual(landing?.strong ?? 0, 0.6, accuracy: 1e-5)
    XCTAssertEqual(rule.next(isAirborne: false, impact: 12, slide: 0, delta: 0.04), Rumble(seconds: 0.18, strong: 1, weak: 0.72))
  }
}

private nonisolated(unsafe) var allocations: UnsafeMutablePointer<Int>!
private nonisolated(unsafe) var renderThread: pthread_t!

private func note(_ kind: PaceNote.Kind, start: Double = 0, severity: Int = 1, isLong: Bool = false) -> PaceNote {
  PaceNote(id: 1, start: start, end: start + 1, kind: kind, severity: severity, isLong: isLong)
}
