import CoreHaptics
import GameController

struct Rumble: Equatable {
  let seconds: Double
  let strong: Float
  let weak: Float
}

private let RETRY_SECONDS = 2.0

/// When the pad shakes, and how much: the airTime rule of main.ts and rumble of input.ts.
struct RumbleRule {
  private var clock = 0.0
  private var airTime = 0.0
  private var nextSlide = 0.0

  mutating func next(isAirborne: Bool, impact: Double, slide: Double, delta: Double) -> Rumble? {
    clock += delta
    let landing = isAirborne ? 0 : airTime * 1.5
    airTime = isAirborne ? airTime + delta : 0
    let jolt = max(landing, impact / 10)
    let isJolt = jolt > 0.15
    if !isJolt && (slide < 0.3 || clock < nextSlide) { return nil }

    let seconds = isJolt ? 0.18 : 0.12
    nextSlide = clock + (isJolt ? seconds : 0.1)
    return Rumble(seconds: seconds, strong: Float(min(1, jolt)), weak: Float(min(1, max(jolt * 0.6, slide * 0.35))))
  }
}

/// Shakes the pad that drives. A pad without motors, or one that refuses, is left alone.
public final class PadRumble {
  private struct Motor {
    let engine: CHHapticEngine
    let sharpness: Float
    let strength: (Rumble) -> Float
    var player: CHHapticPatternPlayer?
  }

  private var rule = RumbleRule()
  private let queue = DispatchQueue(label: "powerstage.rumble", qos: .userInitiated)
  private weak var pad: GCController?
  private var motors: [Motor] = []
  private var lastAttempt = DispatchTime(uptimeNanoseconds: 0)

  public init() {
    NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: nil) { [weak self] _ in self?.stop() }
  }

  public func update(isAirborne: Bool, impact: Double, slide: Double, delta: Double) {
    guard let rumble = rule.next(isAirborne: isAirborne, impact: impact, slide: slide, delta: delta) else { return }
    let pads = [GCController.current].compactMap { $0 } + GCController.controllers()
    guard let pad = pads.first(where: { $0.extendedGamepad != nil }) else { return }
    queue.async { self.play(rumble, on: pad) }
  }

  /// The next shake starts the motors again.
  public func stop() {
    queue.async { self.forget() }
  }

  private func forget() {
    for motor in motors { motor.engine.stop() }
    (motors, pad) = ([], nil)
  }

  private func play(_ rumble: Rumble, on next: GCController) {
    if next !== pad { forget() }
    if motors.isEmpty {
      // A pad that has just connected may not offer its motors yet, and one without them must not be asked every frame.
      guard next !== pad || DispatchTime.now() > lastAttempt + RETRY_SECONDS else { return }
      (pad, motors, lastAttempt) = (next, connect(next), .now())
    }
    do {
      for index in motors.indices {
        let strength = motors[index].strength(rumble)
        try? motors[index].player?.stop(atTime: CHHapticTimeImmediate)
        motors[index].player = strength > 0 ? try shake(motors[index], strength, rumble.seconds) : nil
      }
    } catch {
      motors = []
    }
  }

  private func shake(_ motor: Motor, _ strength: Float, _ seconds: Double) throws -> CHHapticPatternPlayer {
    let parameters = [
      CHHapticEventParameter(parameterID: .hapticIntensity, value: strength),
      CHHapticEventParameter(parameterID: .hapticSharpness, value: motor.sharpness),
    ]
    let event = CHHapticEvent(eventType: .hapticContinuous, parameters: parameters, relativeTime: 0, duration: seconds)
    let player = try motor.engine.makePlayer(with: CHHapticPattern(events: [event], parameters: []))
    try player.start(atTime: CHHapticTimeImmediate)
    return player
  }

  private func connect(_ pad: GCController) -> [Motor] {
    guard let haptics = pad.haptics else { return [] }
    func motor(_ locality: GCHapticsLocality, sharpness: Float, _ strength: @escaping (Rumble) -> Float) -> Motor? {
      guard let engine = haptics.createEngine(withLocality: locality) else { return nil }
      engine.playsHapticsOnly = true
      let drop = { [weak self, weak engine] in
        self?.queue.async {
          guard let self, self.motors.contains(where: { $0.engine === engine }) else { return }
          (self.motors, self.pad) = ([], nil)
        }
      }
      engine.stoppedHandler = { _ in drop() }
      engine.resetHandler = { drop() }
      do { try engine.start() } catch { return nil }
      return Motor(engine: engine, sharpness: sharpness, strength: strength)
    }
    if haptics.supportedLocalities.isSuperset(of: [.leftHandle, .rightHandle]) {
      return [motor(.leftHandle, sharpness: 0.2) { $0.strong }, motor(.rightHandle, sharpness: 0.7) { $0.weak }].compactMap { $0 }
    }
    return [motor(.default, sharpness: 0.4) { max($0.strong, $0.weak) }].compactMap { $0 }
  }
}
