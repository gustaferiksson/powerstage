import Foundation

public struct AudioFrame {
  public var rpm = 0.0, throttle = 0.0, speed = 0.0, slip = 0.0, impact = 0.0
  public var gear = 1
  public var isAirborne = false, isOffRoad = false, isPaved = false

  public init(rpm: Double, gear: Int, throttle: Double, speed: Double, slip: Double, impact: Double, isAirborne: Bool, isOffRoad: Bool, isPaved: Bool) {
    (self.rpm, self.gear, self.throttle, self.speed, self.slip, self.impact) = (rpm, gear, throttle, speed, slip, impact)
    (self.isAirborne, self.isOffRoad, self.isPaved) = (isAirborne, isOffRoad, isPaved)
  }
}

private func bounded(_ value: Double, _ most: Double) -> Double { value.isFinite ? min(most, max(0, value)) : 0 }

/// update of audio.ts: what the car does becomes what the synth aims for.
struct SoundMix {
  var voice = EngineVoice(.yaris)
  private var boost = 0.0
  private var isOnPower = false
  private var lastImpact = 0.0
  private var lastGear = 1
  private var cutUntil = 0.0
  private var now = 0.0

  mutating func update(_ frame: AudioFrame, delta: Double, synth: Synth, random: () -> Double = { Double.random(in: 0..<1) }) {
    let rpm = max(900, bounded(frame.rpm, 9000))
    let (throttle, speed, slip) = (bounded(frame.throttle, 1), bounded(frame.speed, 90), bounded(frame.slip, 1))
    let impact = bounded(frame.impact, 12)
    let passed = bounded(delta, 0.1)
    now += passed

    let boostTarget = throttle * bounded((rpm - 2500) / 2500, 1)
    boost += (boostTarget - boost) * (1 - exp(-passed * (boostTarget > boost ? 3.5 : 6)))

    let isLifting = isOnPower && throttle < 0.25
    if throttle > 0.6 { isOnPower = true }
    if isLifting { isOnPower = false }
    if isLifting && rpm > 4800 {
      synth.send(.lift(boost: Float(boost), blowOff: Float(voice.turbo), Backfire(chance: voice.popChance(rpm: rpm), random: random)))
    }

    if frame.gear > lastGear && throttle > 0.5 { cutUntil = now + SHIFT_CUT }
    lastGear = frame.gear
    let load = (0.12 + 0.88 * throttle) * (now < cutUntil ? SHIFT_LOAD : 1)
    let wobble = 1 + 0.004 * sin(now * 31) + 0.003 * sin(now * 53)

    if impact > 1 && impact > lastImpact + 0.5 { synth.send(.impact(strength: Float(bounded(impact / 8, 1)))) }
    lastImpact = impact

    let isOnTarmac = frame.isPaved && !frame.isOffRoad
    let moving = bounded(speed / 8, 1)
    let screech = isOnTarmac && !frame.isAirborne ? bounded((slip - 0.6) * 2.5, 1) * moving : 0
    let contact = frame.isAirborne ? 0 : bounded(speed / 30, 1)
    let looseness = isOnTarmac ? 0.12 : 1
    let scrape = frame.isAirborne ? 0 : 0.16 * slip * moving
    let gale = bounded(speed / 55, 1)

    synth.send(.targets(Targets(
      rpm: Float(rpm * wobble), loopGains: loopGains(rpm: rpm, load: load),
      whine: Float(180 + speed * 42), whineGain: Float(bounded(speed / 25, 1) * (0.005 + 0.006 * throttle) * voice.gearWhine),
      whistle: Float(2200 + 5200 * boost), whistleGain: Float(0.006 * boost * boost * voice.turbo),
      turbo: Float(1800 + 4000 * boost), turboGain: Float(0.07 * boost * voice.turbo),
      squeal: Float(720 + speed * 5 + slip * 160), squealGain: Float(0.09 * screech),
      roll: Float(frame.isOffRoad ? 260 + speed * 4 : 600 + speed * 22),
      rollGain: Float(contact * (frame.isOffRoad ? 0.55 : 0.2) * (1 + 1.2 * slip)),
      studs: Float(3200 + speed * 30 - slip * 800),
      studsGain: Float(looseness * (contact * (frame.isOffRoad ? 0.02 : 0.045) + scrape)),
      wind: Float(300 + speed * 14), windGain: Float(0.28 * gale * gale))))
  }
}
