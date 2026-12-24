import Foundation
import RenderAtomics

// engine-sound.ts, and the engine numbers of audio.ts.

private let VOICE = (
  pipe: 2.6, resonance: 0.55, unevenness: 0.1, punch: 0.0019, rasp: 0.45, drive: 2.2, radiation: 0.95, brightness: 2600.0,
  body: [(120.0, 1.2, 6.0), (300, 1.4, 5), (650, 1.6, 3)]
)
let ENGINE_VOLUME: Float = 1.5
let SHIFT_CUT = 0.09
let SHIFT_LOAD = 0.55

private let ANCHORS = [1100.0, 1700, 2500, 3400, 4500, 5800, 7200, 8600]
private let LOOP_SECONDS = 1.7
private let CYLINDERS = [(level: 1.0, lag: 0.0), (0.66, 0.05), (0.92, -0.03), (0.55, 0.07)]
private let SOUND_SPEED = 480.0
private let LOOP_RATE = 32000.0
private let BACKFIRE_CHANCE = 0.35
private let BANG_SEEDS: [UInt32] = [11, 23, 47, 91]

private struct Random {
  var state: UInt32

  mutating func next() -> Double {
    state = state &* 1664525 &+ 1013904223
    return Double(state) / 2147483648 - 1
  }
}

private struct Peak {
  private let b0, b1, b2, a2: Double
  private var (x1, x2, y1, y2) = (0.0, 0.0, 0.0, 0.0)

  init(_ frequency: Double, _ q: Double, _ decibels: Double) {
    let amplitude = pow(10, decibels / 40)
    let angle = 2 * .pi * frequency / LOOP_RATE
    let alpha = sin(angle) / (2 * q)
    let scale = 1 / (1 + alpha / amplitude)
    (b0, b1, b2, a2) = ((1 + alpha * amplitude) * scale, -2 * cos(angle) * scale, (1 - alpha * amplitude) * scale, (1 - alpha / amplitude) * scale)
  }

  mutating func next(_ x: Double) -> Double {
    let y = b0 * x + b1 * x1 + b2 * x2 - b1 * y1 - a2 * y2
    (x2, x1, y2, y1) = (x1, x, y1, y)
    return y
  }
}

private struct Pipe {
  private let reflection: Double
  private let damping: Double
  private var echo: [Float]
  private var index = 0
  private var dulled = 0.0

  init(metres: Double, reflection: Double, damping: Double) {
    (self.reflection, self.damping) = (reflection, damping)
    echo = [Float](repeating: 0, count: Int((2 * metres * LOOP_RATE / SOUND_SPEED).rounded()))
  }

  mutating func next(_ x: Double) -> Double {
    dulled += (Double(echo[index]) - dulled) * damping
    let y = x - reflection * dulled
    echo[index] = Float(y)
    index = (index + 1) % echo.count
    return y
  }
}

private struct Exhaust {
  private let drive: Double
  private let dulling = 1 - exp(-2 * .pi * VOICE.brightness / LOOP_RATE)
  private var header = Pipe(metres: 0.55, reflection: 0.45, damping: 0.55)
  private var tail = Pipe(metres: VOICE.pipe, reflection: VOICE.resonance, damping: 0.35)
  private var peaks = VOICE.body.map { Peak($0.0, $0.1, $0.2) }
  private var stages = (0.0, 0.0, 0.0)
  private var steady = 0.0
  private var before = 0.0

  init(drive: Double) { self.drive = drive }

  mutating func next(_ x: Double) -> Double {
    let pressure = tail.next(header.next(x))
    steady += (pressure - steady) * 0.004
    let pushed = tanh((pressure - steady) * drive + 0.18) - tanh(0.18)
    var sound = pushed - VOICE.radiation * before
    before = pushed
    for index in peaks.indices { sound = peaks[index].next(sound) }
    stages.0 += (sound - stages.0) * dulling
    stages.1 += (stages.0 - stages.1) * dulling
    stages.2 += (stages.1 - stages.2) * dulling
    return stages.2
  }
}

private func normalise(_ samples: [Float], _ target: Double) -> [Float] {
  let mean = samples.reduce(0) { $0 + Double($1) } / Double(samples.count)
  let loudness = sqrt(samples.reduce(0) { $0 + pow(Double($1) - mean, 2) } / Double(samples.count))
  return samples.map { Float((Double($0) - mean) * target / loudness) }
}

private func renderLoop(_ anchor: Double, isOnPower: Bool) -> (samples: [Float], cycles: Int) {
  var random = Random(state: UInt32(anchor) + (isOnPower ? 1 : 0))
  let cycles = Int((LOOP_SECONDS * anchor / 120).rounded())
  let length = Int((Double(cycles) * 120 * LOOP_RATE / anchor).rounded())
  let spacing = Double(length) / Double(cycles * CYLINDERS.count)
  var pulses = [Float](repeating: 0, count: length)
  var hiss = 0.0
  let unevenness = isOnPower ? VOICE.unevenness : VOICE.unevenness * 2.2
  let (rise, decay, suction) = isOnPower ? (0.00022, VOICE.punch, 0.0045) : (0.0005, VOICE.punch * 0.7, 0.006)
  let shape = (0..<Int(LOOP_RATE * 0.028)).map { step in
    let time = Double(step) / LOOP_RATE
    return (blast: exp(-time / decay) - exp(-time / rise), pull: 0.32 * (time / suction) * exp(1 - time / suction))
  }

  for firing in 0..<cycles * CYLINDERS.count {
    let (level, lag) = CYLINDERS[firing % CYLINDERS.count]
    let strength = level * (1 + random.next() * unevenness)
    let from = Int(((Double(firing) + lag + random.next() * 0.012) * spacing + 0.5).rounded(.down))
    for (step, (blast, pull)) in shape.enumerated() {
      hiss += (random.next() - hiss) * 0.3
      let place = (from + step + length) % length
      pulses[place] = Float(Double(pulses[place]) + strength * (blast * (1 + hiss * 2 * VOICE.rasp) - pull))
    }
  }

  var exhaust = Exhaust(drive: isOnPower ? VOICE.drive : VOICE.drive * 0.45)
  for pulse in pulses { _ = exhaust.next(Double(pulse)) }
  return (normalise(pulses.map { Float(exhaust.next(Double($0))) }, 0.2), cycles)
}

private func renderBang(_ seed: UInt32) -> [Float] {
  var random = Random(state: seed)
  var exhaust = Exhaust(drive: 2)
  var dulled = 0.0
  let samples = (0..<Int(LOOP_RATE * 0.45)).map { step in
    let time = Double(step) / LOOP_RATE
    let burst = (1.6 * exp(-time / 0.014) + random.next() * 1.1 * exp(-time / 0.05)) * (1 - exp(-time / 0.004))
    dulled += (exhaust.next(burst) - dulled) * 0.12
    return Float(dulled)
  }
  return normalise(samples, 0.2)
}

/// Samples that live as long as the app, with the first one repeated at the end for reading between two.
private struct Recording {
  let samples: UnsafeMutablePointer<Float>
  let length: Int
  let cycles: Double

  init(_ source: [Float], cycles: Int, endsWith last: Float) {
    (length, self.cycles) = (source.count, Double(cycles))
    samples = .allocate(capacity: length + 1)
    samples.initialize(from: source, count: length)
    (samples + length).initialize(to: last)
  }

  func read(_ position: Double) -> Float {
    let index = min(Int(position), length - 1)
    return samples[index] + (samples[index + 1] - samples[index]) * Float(position - Double(index))
  }
}

/// The recordings, rendered off the main and audio threads.
struct EngineParts {
  /// On and off power by turns, from the lowest rpm to the highest.
  fileprivate let loops: UnsafeMutablePointer<Recording>
  fileprivate let bangs: UnsafeMutablePointer<Recording>

  init() {
    let (loops, bangs) = (UnsafeMutablePointer<Recording>.allocate(capacity: ANCHORS.count * 2), UnsafeMutablePointer<Recording>.allocate(capacity: BANG_SEEDS.count))
    DispatchQueue.concurrentPerform(iterations: ANCHORS.count * 2 + BANG_SEEDS.count) { index in
      if index < ANCHORS.count * 2 {
        let (samples, cycles) = renderLoop(ANCHORS[index / 2], isOnPower: index % 2 == 0)
        (loops + index).initialize(to: Recording(samples, cycles: cycles, endsWith: samples[0]))
        return
      }
      let bang = index - ANCHORS.count * 2
      (bangs + bang).initialize(to: Recording(renderBang(BANG_SEEDS[bang]), cycles: 1, endsWith: 0))
    }
    (self.loops, self.bangs) = (loops, bangs)
  }
}

/// How loud each loop should be, in the order of EngineParts.
func loopGains(rpm: Double, load: Double) -> SIMD16<Float> {
  let upper = max(1, ANCHORS.firstIndex { $0 > rpm } ?? ANCHORS.count - 1)
  let share = min(max((rpm - ANCHORS[upper - 1]) / (ANCHORS[upper] - ANCHORS[upper - 1]), 0), 1)
  let loudness = 0.55 + 0.45 * min(1, rpm / 7000)
  var gains = SIMD16<Float>()
  for (index, near) in [(upper - 1, 1 - share), (upper, share)] {
    gains[index * 2] = Float(near * load * loudness)
    gains[index * 2 + 1] = Float(near * (1 - load) * 0.5 * loudness)
  }
  return gains
}

let MOST_BANGS = 2

/// The bangs of one lift, one per lane.
struct Backfire {
  var count = 0
  var delays = SIMD2<Double>(), strengths = SIMD2<Float>(), rates = SIMD2<Double>(), recordings = SIMD2<Int32>()

  init(random: () -> Double) {
    count = random() < BACKFIRE_CHANCE ? 1 + Int(random() * Double(MOST_BANGS)) : 0
    for bang in 0..<count {
      delays[bang] = 0.06 + Double(bang) * 0.09 + random() * 0.06
      strengths[bang] = Float(0.1 + random() * 0.12)
      recordings[bang] = Int32(random() * Double(BANG_SEEDS.count))
      rates[bang] = 0.7 + random() * 0.3
    }
  }
}

private struct Bang {
  var from = 0
  var recording: Recording
  var position = 0.0
  var pace = 0.0
  var strength: Float = 0
}

private let BANG_SLOTS = MOST_BANGS * 3
private let LOOPS = 16
private let RATE_FRAMES = 128
private let START_FRAMES = 2400

/// The players of createEngineSound. All loops hold whole engine cycles, so one shared count of cycles keeps them in step.
struct EnginePlayer {
  private let parts: EngineParts
  private let gains: UnsafeMutablePointer<Ramp>
  private let bangs: UnsafeMutablePointer<Bang>
  private var nextBang = 0
  private var rpm = Ramp(Float(ANCHORS[0]))
  private var cycles = 0.0
  private var pace = 0.0
  private var startsAt: Int

  /// Allocates, so it is made where the parts are and only started on the audio thread.
  init(_ parts: EngineParts) {
    self.parts = parts
    startsAt = .max
    gains = .allocate(capacity: LOOPS)
    gains.initialize(repeating: Ramp(0), count: LOOPS)
    bangs = .allocate(capacity: BANG_SLOTS)
    bangs.initialize(repeating: Bang(recording: parts.bangs[0], position: .infinity), count: BANG_SLOTS)
  }

  mutating func start(_ frame: Int) { startsAt = frame + START_FRAMES }

  mutating func aim(rpm wanted: Float, gains wantedGains: SIMD16<Float>) {
    rpm.aim(wanted, 0.03)
    var index = 0
    while index < LOOPS {
      gains[index].aim(wantedGains[index], 0.035)
      index += 1
    }
  }

  mutating func fire(_ backfire: Backfire, _ frame: Int) {
    var index = 0
    while index < backfire.count {
      let exact = Double(frame) + backfire.delays[index] * SAMPLE_RATE
      let from = Int(exact.rounded(.up))
      let pace = backfire.rates[index] * LOOP_RATE / SAMPLE_RATE
      bangs[nextBang] = Bang(
        from: from, recording: parts.bangs[Int(backfire.recordings[index])], position: (Double(from) - exact) * pace, pace: pace, strength: backfire.strengths[index])
      nextBang = (nextBang + 1) % BANG_SLOTS
      index += 1
    }
  }

  mutating func next(_ frame: Int) -> Float {
    // Chrome sets a playback rate once per block, and leaves it alone until the block in which the loops start.
    let turning = frame / RATE_FRAMES < startsAt / RATE_FRAMES ? rpm.value : rpm.next()
    if frame % RATE_FRAMES == 0 { pace = Double(turning) / 120 / SAMPLE_RATE }
    var sound: Float = 0
    var index = 0
    while index < LOOPS {
      let gain = gains[index].next()
      if frame >= startsAt, gain > 1e-6 {
        let loop = parts.loops[index]
        let turns = cycles / loop.cycles
        sound += loop.read((turns - turns.rounded(.down)) * Double(loop.length)) * gain
      }
      index += 1
    }
    if frame >= startsAt { cycles += pace }

    index = 0
    while index < BANG_SLOTS {
      if frame >= bangs[index].from, bangs[index].position < Double(bangs[index].recording.length) {
        sound += bangs[index].recording.read(bangs[index].position) * bangs[index].strength
        bangs[index].position += bangs[index].pace
      }
      index += 1
    }
    return sound * ENGINE_VOLUME
  }
}
