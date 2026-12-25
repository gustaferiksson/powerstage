import Foundation
import RenderAtomics

struct Targets {
  var rpm: Float = 1100, loopGains = SIMD16<Float>()
  var whine: Float = 200, whineGain: Float = 0, whistle: Float = 2200, whistleGain: Float = 0
  var turbo: Float = 3000, turboGain: Float = 0
  var squeal: Float = 800, squealGain: Float = 0
  var roll: Float = 500, rollGain: Float = 0, studs: Float = 4200, studsGain: Float = 0
  var wind: Float = 500, windGain: Float = 0
}

enum Message {
  case targets(Targets)
  case lift(boost: Float, blowOff: Float, Backfire)
  case impact(strength: Float)
  case beep(frequency: Float, seconds: Double)
}

let BLOW_OFF_PULSES = 6

/// Every setTargetAtTime still to come on one parameter.
private struct Schedule {
  private typealias Step = (frame: Int, target: Float, seconds: Double)
  private static let capacity = 24
  private let steps = UnsafeMutablePointer<Step>.allocate(capacity: Schedule.capacity)
  private var (first, count) = (0, 0)
  private(set) var gain = Ramp(0)

  mutating func cancel() { (first, count) = (0, 0) }

  mutating func add(_ frame: Int, _ target: Float, _ seconds: Double) {
    guard count < Schedule.capacity else { return }
    var place = count
    while place > first, steps[place - 1].frame > frame {
      steps[place] = steps[place - 1]
      place -= 1
    }
    steps[place] = (frame, target, seconds)
    count += 1
  }

  mutating func next(_ frame: Int) -> Float {
    while first < count, steps[first].frame <= frame {
      gain.aim(steps[first].target, steps[first].seconds)
      first += 1
    }
    return gain.next()
  }
}

private struct NoiseBand {
  var filter: Biquad
  var frequency: Ramp
  var gain = Ramp(0)

  init(_ kind: Biquad.Kind, _ frequency: Float, _ q: Double) {
    (filter, self.frequency) = (Biquad(kind, frequency, q), Ramp(frequency))
  }

  mutating func next(_ noise: Float, tunes: Bool) -> Float {
    let place = frequency.next()
    if tunes { filter.tune(place) }
    return filter.next(noise) * gain.next()
  }
}

private struct Beep {
  var oscillator = Oscillator(.sine, 520)
  var frequency: Float = 0
  var gain = Ramp(0)
  var (end, stop) = (0, 0)

  mutating func next(_ frame: Int) -> Float {
    if frame >= stop { return 0 }
    if frame == end { gain.aim(0, 0.02) }
    return oscillator.next(frequency) * gain.next()
  }
}

private let NOISE_FRAMES = Int(SAMPLE_RATE) * 3
private let QUEUE = 64
private let CONTROL_FRAMES = 32

/// What the render thread owns. It lives behind a pointer, because a class would bring reference counts and access checks.
private struct Voices {
  private let noise: UnsafeMutablePointer<Float>
  private let queue: UnsafeMutablePointer<Message>
  private let cells: Cells
  private var noiseAt = 0
  private var frame = 0

  private var engine: EnginePlayer?
  private var engines: UInt32 = 0
  private var whineAt = Ramp(200), whineGain = Ramp(0), whistleAt = Ramp(2200), whistleGain = Ramp(0)
  private var squealAt = Ramp(800), squealGain = Ramp(0)
  private var output: Ramp
  private var volume: Float

  private var whine = Oscillator(Wave(amplitudes: [1, 0.45, 0.2, 0.1]), 200), whistle = Oscillator(.sine, 2200)
  private var squeal = Oscillator(Wave(amplitudes: [1, 0.5, 0.35, 0.12, 0.08]), 800), thump = Oscillator(.sine, 58)

  private var wobble = Biquad(.lowpass, 40, 0.7)
  private var turbo = NoiseBand(.bandpass, 3000, 6), roll = NoiseBand(.lowpass, 500, 0.8)
  private var studs = NoiseBand(.bandpass, 4200, 1.4), wind = NoiseBand(.bandpass, 500, 0.5)
  private var blowOffFilter = Biquad(.bandpass, 2300, 1.8), thudFilter = Biquad(.lowpass, 220, 1)
  private var blowOff = Schedule(), thud = Schedule(), thumpGain = Schedule()
  private var beeps = (Beep(), Beep(), Beep())
  private var nextBeep = 0

  private var compressor = Compressor()

  init(cells: Cells, queue: UnsafeMutablePointer<Message>, volume: Float, random: () -> Double) {
    (self.cells, self.queue, self.volume, output) = (cells, queue, volume, Ramp(volume))
    noise = .allocate(capacity: NOISE_FRAMES)
    for index in 0..<NOISE_FRAMES { noise[index] = Float(random() * 2 - 1) }
  }

  private mutating func aim(_ to: Targets) {
    engine?.aim(rpm: to.rpm, gains: to.loopGains)
    whineAt.aim(to.whine, 0.04)
    whineGain.aim(to.whineGain, 0.08)
    whistleAt.aim(to.whistle, 0.06)
    whistleGain.aim(to.whistleGain, 0.06)
    turbo.frequency.aim(to.turbo, 0.06)
    turbo.gain.aim(to.turboGain, 0.06)
    squealAt.aim(to.squeal, 0.05)
    squealGain.aim(to.squealGain, 0.05)
    roll.frequency.aim(to.roll, 0.1)
    roll.gain.aim(to.rollGain, 0.06)
    studs.gain.aim(to.studsGain, 0.05)
    studs.frequency.aim(to.studs, 0.08)
    wind.frequency.aim(to.wind, 0.15)
    wind.gain.aim(to.windGain, 0.15)
  }

  private mutating func receive(_ message: Message) {
    func at(_ seconds: Double) -> Int { frame + Int((seconds * SAMPLE_RATE).rounded(.up)) }
    switch message {
    case .targets(let targets): aim(targets)
    case .lift(let boost, let loudness, let backfire):
      blowOff.cancel()
      var level = 0.32 * (0.4 + boost) * loudness
      var pulse = 0
      while pulse < BLOW_OFF_PULSES {
        let start = Double(pulse) * 0.048
        blowOff.add(at(start), level, 0.004)
        blowOff.add(at(start + 0.018), 0, 0.008)
        level *= 0.75
        pulse += 1
      }
      engine?.fire(backfire, frame)
    case .impact(let strength):
      thumpGain.cancel()
      thumpGain.add(frame, 0.9 * strength, 0.004)
      thumpGain.add(at(0.04), 0, 0.07)
      thud.cancel()
      thud.add(frame, 1.3 * strength, 0.003)
      thud.add(at(0.03), 0, 0.09)
    case .beep(let frequency, let seconds):
      var beep = Beep()
      beep.frequency = frequency
      (beep.end, beep.stop) = (at(seconds), at(seconds + 0.2))
      beep.gain.aim(0.4, 0.004)
      if nextBeep == 0 { beeps.0 = beep } else if nextBeep == 1 { beeps.1 = beep } else { beeps.2 = beep }
      nextBeep = (nextBeep + 1) % 3
    }
  }

  private mutating func control() {
    let installed = loadAcquire(cells.installed)
    if installed != engines {
      engines = installed
      engine = cells.engines[Int(installed) % 2]
      engine?.start(frame)
    }
    let written = loadAcquire(cells.written)
    var read = loadAcquire(cells.read)
    while read != written {
      receive(queue[Int(read) % QUEUE])
      read &+= 1
    }
    storeRelease(cells.read, read)

    let wanted = Float(bitPattern: loadAcquire(cells.volume))
    if wanted != volume {
      output.aim(wanted, wanted == 0 || volume == 0 ? 0.03 : 0.08)
      volume = wanted
    }

    whine.choosePartials(whineAt.value)
    squeal.choosePartials(squealAt.value)
  }

  mutating func next() -> Float {
    let isControl = frame % CONTROL_FRAMES == 0
    if isControl { control() }
    let hiss = noise[noiseAt]
    noiseAt = noiseAt + 1 == NOISE_FRAMES ? 0 : noiseAt + 1

    var mix = engine?.next(frame) ?? 0
    mix += whine.next(whineAt.next()) * whineGain.next() + whistle.next(whistleAt.next()) * whistleGain.next()
    mix += squeal.next(squealAt.next() + 900 * wobble.next(hiss)) * squealGain.next()
    mix += turbo.next(hiss, tunes: isControl) + roll.next(hiss, tunes: isControl) + studs.next(hiss, tunes: isControl) + wind.next(hiss, tunes: isControl)
    mix += blowOffFilter.next(hiss) * blowOff.next(frame)
    mix += thudFilter.next(hiss) * thud.next(frame) + thump.next(58) * thumpGain.next(frame)

    let sample = (compressor.next(mix) + beeps.0.next(frame) + beeps.1.next(frame) + beeps.2.next(frame)) * output.next()
    frame += 1
    return sample
  }
}

private struct Cells {
  let written: UnsafeMutablePointer<UInt32>
  let read: UnsafeMutablePointer<UInt32>
  let volume: UnsafeMutablePointer<UInt32>
  /// How many engines there have been. The newest is in the place of its number, odd or even, and is written first.
  let installed: UnsafeMutablePointer<UInt32>
  let engines = UnsafeMutablePointer<EnginePlayer>.allocate(capacity: 2)
}

/// createGraph of audio.ts. One thread sends, one thread renders, and neither waits for the other. Lives as long as the app, so nothing is freed.
final class Synth {
  private let voices = UnsafeMutablePointer<Voices>.allocate(capacity: 1)
  private let queue = UnsafeMutablePointer<Message>.allocate(capacity: QUEUE)
  private let cells: Cells

  init(volume: Float, random: () -> Double = { Double.random(in: 0..<1) }) {
    func cell(_ value: UInt32) -> UnsafeMutablePointer<UInt32> {
      let cell = UnsafeMutablePointer<UInt32>.allocate(capacity: 1)
      cell.initialize(to: value)
      return cell
    }
    cells = Cells(written: cell(0), read: cell(0), volume: cell(volume.bitPattern), installed: cell(0))
    voices.initialize(to: Voices(cells: cells, queue: queue, volume: volume, random: random))
  }

  /// Drops the message when nothing has been rendered for a long while, as when paused.
  func send(_ message: Message) {
    let written = loadAcquire(cells.written)
    guard written &- loadAcquire(cells.read) < UInt32(QUEUE) else { return }
    queue[Int(written) % QUEUE] = message
    storeRelease(cells.written, written &+ 1)
  }

  /// From one thread at a time, with long enough between for the render thread to pick up the last one. The engine is silent until the first.
  func install(_ parts: EngineParts) {
    let next = loadAcquire(cells.installed) &+ 1
    (cells.engines + Int(next) % 2).initialize(to: EnginePlayer(parts))
    storeRelease(cells.installed, next)
  }

  func setVolume(_ volume: Float) { storeRelease(cells.volume, volume.bitPattern) }

  /// Allocates nothing and takes no lock.
  var render: (UnsafeMutablePointer<Float>, Int) -> Void {
    { [voices] samples, count in
      // A for loop allocates in a debug build.
      var index = 0
      while index < count {
        samples[index] = voices.pointee.next()
        index += 1
      }
    }
  }
}
