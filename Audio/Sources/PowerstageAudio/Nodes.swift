import Accelerate
import Foundation

// The Web Audio nodes that audio.ts uses, with the numbers of Chrome. Values only: nothing here allocates after it is made.

let SAMPLE_RATE = 48000.0

/// An AudioParam that is only moved with setTargetAtTime.
struct Ramp {
  private(set) var value: Float
  private var target: Float
  private var pace: Float = 0

  init(_ value: Float) { (self.value, target) = (value, value) }

  mutating func aim(_ target: Float, _ seconds: Double) {
    self.target = target
    pace = Float(1 - exp(-1 / (SAMPLE_RATE * seconds)))
  }

  mutating func next() -> Float {
    let current = value
    value += (target - value) * pace
    return current
  }
}

private let WAVE_SIZE = 4096
private let WAVE_RANGES = 36

/// One table per third of an octave, with only the partials that fit below half the sample rate.
struct Wave {
  private let tables: UnsafeMutablePointer<Float>

  /// Partials are (cosine, sine) amplitudes, the first being the fundamental.
  init(_ partials: [(cosine: Double, sine: Double)]) {
    tables = .allocate(capacity: WAVE_RANGES * (WAVE_SIZE + 1))
    let circle = (0..<WAVE_SIZE).map { sin(2 * .pi * Double($0) / Double(WAVE_SIZE)) }
    var sum = [Double](repeating: 0, count: WAVE_SIZE)
    var added = 0
    for range in (0..<WAVE_RANGES).reversed() {
      let fitting = Int(Double(WAVE_SIZE / 2) * pow(2, -Double(range) / 3))
      while added < min(fitting, partials.count) {
        let (cosine, sine) = partials[added]
        added += 1
        for index in 0..<WAVE_SIZE {
          let angle = index * added
          sum[index] += sine * circle[angle & (WAVE_SIZE - 1)] + cosine * circle[(angle + WAVE_SIZE / 4) & (WAVE_SIZE - 1)]
        }
      }
      for index in 0...WAVE_SIZE { tables[range * (WAVE_SIZE + 1) + index] = Float(sum[index & (WAVE_SIZE - 1)]) }
    }
    var scale = Float(1 / sum.reduce(0) { max($0, abs($1)) })
    vDSP_vsmul(tables, 1, &scale, tables, 1, vDSP_Length(WAVE_RANGES * (WAVE_SIZE + 1)))
  }

  init(amplitudes: [Double]) {
    self.init(amplitudes.enumerated().map { index, amplitude in
      let phase = Double(index * index) * 2.4
      return (amplitude * cos(phase), amplitude * sin(phase))
    })
  }

  static let sine = Wave([(0, 1)])

  func tables(at frequency: Double) -> (rich: UnsafePointer<Float>, poor: UnsafePointer<Float>, share: Float) {
    let lowest = SAMPLE_RATE / Double(WAVE_SIZE)
    let range = min(max(1 + 3 * log2(max(abs(frequency), 0.001) / lowest), 0), Double(WAVE_RANGES - 1))
    let first = Int(range)
    let second = min(first + 1, WAVE_RANGES - 1)
    return (UnsafePointer(tables + first * (WAVE_SIZE + 1)), UnsafePointer(tables + second * (WAVE_SIZE + 1)), Float(range - Double(first)))
  }
}

struct Oscillator {
  private let wave: Wave
  private var position = 0.0
  private var tables: (rich: UnsafePointer<Float>, poor: UnsafePointer<Float>, share: Float)

  init(_ wave: Wave, _ frequency: Double) {
    self.wave = wave
    tables = wave.tables(at: frequency)
  }

  mutating func choosePartials(_ frequency: Float) { tables = wave.tables(at: Double(frequency)) }

  mutating func next(_ frequency: Float) -> Float {
    let index = Int(position)
    let between = Float(position - Double(index))
    func read(_ table: UnsafePointer<Float>) -> Float { table[index] + (table[index + 1] - table[index]) * between }
    let sample = read(tables.rich) * (1 - tables.share) + read(tables.poor) * tables.share

    position += Double(frequency) * Double(WAVE_SIZE) / SAMPLE_RATE
    if position >= Double(WAVE_SIZE) { position -= Double(WAVE_SIZE) }
    if position < 0 { position += Double(WAVE_SIZE) }
    return sample
  }
}

struct Biquad {
  enum Kind { case lowpass, bandpass }

  private let kind: Kind
  private let quality: Double
  private var (b0, b1, b2, a1, a2) = (0.0, 0.0, 0.0, 0.0, 0.0)
  private var (x1, x2, y1, y2) = (0.0, 0.0, 0.0, 0.0)

  init(_ kind: Kind, _ frequency: Float, _ q: Double) {
    self.kind = kind
    // Web Audio reads the Q of a lowpass in decibels.
    quality = kind == .lowpass ? pow(10, q / 20) : q
    tune(frequency)
  }

  mutating func tune(_ frequency: Float) {
    let angle = 2 * .pi * min(max(Double(frequency) / SAMPLE_RATE, 0.00001), 0.4999)
    let (cosine, alpha) = (cos(angle), sin(angle) / (2 * quality))
    let scale = 1 / (1 + alpha)
    (a1, a2) = (-2 * cosine * scale, (1 - alpha) * scale)
    switch kind {
    case .lowpass: (b0, b1, b2) = ((1 - cosine) / 2 * scale, (1 - cosine) * scale, (1 - cosine) / 2 * scale)
    case .bandpass: (b0, b1, b2) = (alpha * scale, 0, -alpha * scale)
    }
  }

  mutating func next(_ sample: Float) -> Float {
    let x = Double(sample)
    let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
    (x2, x1, y2, y1) = (x1, x, y1, y)
    return Float(y)
  }
}

/// A ring that keeps every sample twice, so that the last `length` samples always lie in one piece.
private struct History {
  private let samples: UnsafeMutablePointer<Float>
  private let length: Int
  private var next = 0

  init(_ length: Int) {
    self.length = length
    samples = .allocate(capacity: length * 2)
    samples.initialize(repeating: 0, count: length * 2)
  }

  /// Oldest first.
  mutating func push(_ sample: Float) -> UnsafePointer<Float> {
    (samples[next], samples[next + length]) = (sample, sample)
    next = (next + 1) % length
    return UnsafePointer(samples + next)
  }
}

private func toDecibels(_ gain: Double) -> Double { 20 * log10(gain) }
private func toGain(_ decibels: Double) -> Double { pow(10, decibels / 20) }

private struct Knee {
  let threshold = -18.0
  let knee = 8.0
  let ratio = 6.0
  let linearThreshold: Double
  let kneeEnd: Double
  let kneeEndLevel: Double
  let bend: Double

  init() {
    let start = toGain(-18)
    let end = toGain(-18 + 8)
    func curve(_ x: Double, _ bend: Double) -> Double { x < start ? x : start + (1 - exp(-bend * (x - start))) / bend }
    var (low, high, bend) = (0.1, 10000.0, 5.0)
    for _ in 0..<15 {
      let slope = (toDecibels(curve(end * 1.001, bend)) - toDecibels(curve(end, bend))) / (toDecibels(end * 1.001) - toDecibels(end))
      if slope < 1 / ratio { high = bend } else { low = bend }
      bend = sqrt(low * high)
    }
    (linearThreshold, kneeEnd, self.bend) = (start, end, bend)
    kneeEndLevel = toDecibels(curve(end, bend))
  }

  func saturate(_ x: Double) -> Double {
    if x < linearThreshold { return x }
    if x < kneeEnd { return linearThreshold + (1 - exp(-bend * (x - linearThreshold))) / bend }
    return toGain(kneeEndLevel + (toDecibels(x) - (threshold + knee)) / ratio)
  }
}

private let DIVISION = 32
private let ATTACK = 0.004
private let RELEASE = 0.18

/// DynamicsCompressorNode of Chrome, with its look-ahead, its release that adapts and its make-up gain.
struct Compressor {
  private let knee = Knee()
  private let makeUp: Double
  private let release: SIMD8<Double>
  private var delay = History(Int(0.006 * SAMPLE_RATE) + 1)
  private var detector = 0.0
  private var gain = 1.0
  private var deepest = -1.0
  private var wanted = 0.0
  private var rate = 1.0
  private var frame = 0

  init() {
    makeUp = pow(1 / knee.saturate(1), 0.6)
    let frames = SAMPLE_RATE * RELEASE
    let (y1, y2, y3, y4) = (frames * 0.09, frames * 0.16, frames * 0.42, frames * 0.98)
    let a = 0.9999999999999998 * y1 + 1.8432219684323923e-16 * y2 - 1.9373394351676423e-16 * y3 + 8.824516011816245e-18 * y4
    let b = -1.5788320352845888 * y1 + 2.3305837032074286 * y2 - 0.9141194204840429 * y3 + 0.1623677525612032 * y4
    let c = 0.5334142869106424 * y1 - 1.272736789213631 * y2 + 0.9258856042207512 * y3 - 0.18656310191776226 * y4
    let d = 0.08783463138207234 * y1 - 0.1694162967925622 * y2 + 0.08588057951595272 * y3 - 0.00429891410546283 * y4
    let e = -0.042416883008123074 * y1 + 0.1115693827987602 * y2 - 0.09764676325265872 * y3 + 0.028494263462021576 * y4
    release = SIMD8(a, b, c, d, e, 0, 0, 0)
  }

  private mutating func choosePace() {
    wanted = asin(min(max(detector, 0), 1)) / (.pi / 2)
    let difference = wanted > 0 ? toDecibels(max(gain, 1e-9) / wanted) : 0
    if wanted > gain {
      deepest = -1
      let x = 0.25 * (min(max(difference, -12), 0) + 12)
      let frames = release[0] + x * (release[1] + x * (release[2] + x * (release[3] + x * release[4])))
      rate = toGain(5 / frames)
      return
    }
    deepest = max(deepest, difference)
    rate = 1 - pow(0.25 / max(0.5, deepest), 1 / (ATTACK * SAMPLE_RATE))
  }

  mutating func next(_ sample: Float) -> Float {
    if frame % DIVISION == 0 { choosePace() }
    frame = (frame + 1) % DIVISION

    let level = abs(Double(sample))
    let attenuation = level <= 0.0001 ? 1 : knee.saturate(level) / level
    let recovery = toGain(max(2, -toDecibels(attenuation)) / (0.0025 * SAMPLE_RATE)) - 1
    detector = min(1, detector + (attenuation - detector) * (attenuation > detector ? recovery : 1))
    gain = rate < 1 ? gain + (wanted - gain) * rate : min(1, gain * rate)
    return Float(Double(delay.push(sample)[0]) * makeUp * sin(.pi / 2 * gain))
  }
}
