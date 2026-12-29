import Foundation

let WHEEL_RADIUS = 0.325
let GRAVITY = 9.81
let DRAG = 0.95
let ROLLING = 160.0
private let DROOP = 0.13
private let TURNING_RESERVE = 0.35
private let REAL_TURNING_RESERVE = (front: 0.7, rear: 0.75, pavedRear: 0.97)
/// How far past the best slip angle the front wheels turn on a loose road, in shares of it. More only brakes the car.
private let LOOSE_STEER_ROOM = 1.3
/// How much of the grip the drive takes from cornering. Below 1 a car keeps pulling while it turns, and the rear slides less under power.
private let DRIVE_COST = (front: 0.6, rear: 1.0, paved: 0.7)
private let LEAST_TRACTION = 0.35
private let GRIPPING_SLIP = 1.5
private let BRAKE_SLIDE_ANGLE = 0.2
private let BRAKE_SLIDE_BUILD = 1.0
private let BRAKE_SLIDE_RELEASE = 6.0
private let BANK_FIRMNESS = 0.4
private let CRASH_FRICTION = 0.7
private let BANK_WIDTH = 2.6
private let HARMLESS_TOUCH = 1.0
private let FLANK = 0.9
private let RAIL = (spring: 80000.0, damping: 60000.0, friction: 0.05, thud: 0.6)
private let STEP = 1.0 / 240
private let CAR_RADIUS = 0.95
private let HANDBRAKE_PULL = 6.0
private let REAL_HANDBRAKE_PULL = 14.0
private let HANDBRAKE_RELEASE = 8.0
/// The share of the spin guard that a pulled handbrake switches off, so that a slide can be overdone.
private let HANDBRAKE_FREEDOM = 0.7
/// How wide a car with poise swings before it is held back, in radians.
private let POISED_ANGLE = 0.15
/// How fast the pedals start a slide and how fast the poise returns once the car runs straighter than the angle.
private let SLIDE_START = (byPedals: 4.0, fade: 2.5, straight: 0.1)
private let AIR_DAMPING = 2.5
private let BOOST_FALL = 2.5
private let LAUNCH_REVS = 0.6
/// The share of the grip that is left on the inside of a sharp corner, as on snow.
private let CUT_GRIP = 0.6 / 0.97
/// Twice the load gives a tyre less than twice the grip.
private let LOAD_LOSS = 0.12
/// Radians per second at the front wheels.
private let HANDS = 5.0
/// The share of the wasted traction that a locked differential saves.
private let DIFFERENTIAL_HELP = 0.9
private let LAUNCH = (seconds: 2.0, drive: 0.5, grip: 0.4)
private let REAL_LAUNCH_GRIP = 0.15
private let STANDING_HOLD = 8.0
private let SHIFT_KICK_FADE = 5.0

public struct Wheel {
  public let left: Double
  public let forward: Double
  public let isFront: Bool
  public var ground = 0.0
  public var compression: Double
  public var load = 0.0
  public var spin = 0.0
  public var slip = 0.0
  public var x = 0.0
  public var z = 0.0
}

extension Hold {
  /// The share of the grip at a slip angle: a rise to the peak and a slow fall behind it.
  func share(_ slip: Double, isFront: Bool, edge: Double) -> Double {
    let far = abs(slip) / (isFront ? peak.front : peak.rear)
    return jsSign(slip) * (far < 1 ? far * (2 - far) : 1 - (1 - sliding + edge) * smoothstep(1, 4, far))
  }
}

public struct Controls {
  public var throttle: Double
  public var brake: Double
  public var steer: Double
  public var handbrake: Double

  public init(throttle: Double = 0, brake: Double = 0, steer: Double = 0, handbrake: Double = 0) {
    (self.throttle, self.brake, self.steer, self.handbrake) = (throttle, brake, steer, handbrake)
  }
}

public struct Collider {
  public let x: Double
  public let z: Double
  public let radius: Double
}

public struct VehicleState {
  public var x = 0.0, y = 0.0, z = 0.0, yaw = 0.0, pitch = 0.0, roll = 0.0
  public var velocityX = 0.0, velocityY = 0.0, velocityZ = 0.0
  public var yawRate = 0.0, pitchRate = 0.0, rollRate = 0.0
  public var steerAngle = 0.0, forwardSpeed = 0.0, lateralSpeed = 0.0
  public var gear = 1
  public var rpm: Double, shiftTimer = 0.0, throttle = 0.0, boost = 0.0
  /// The extra bite of a good start, from 1 down to 0.
  public var launch = 0.0
  public var offset = 0.0, impact = 0.0, shiftKick = 0.0, handbrake = 0.0, brakeSlide = 0.0
  /// How far the driver has started a slide, from 0 to 1.
  public var wantedSlide = 0.0
  public var isAirborne = false
  public let restCompression: Double
  public var wheels: [Wheel]

  init(_ spec: CarSpec) {
    rpm = spec.idleRpm
    let rest = spec.staticCompression
    restCompression = rest
    wheels = [(1.0, spec.frontAxle), (-1, spec.frontAxle), (1, spec.rearAxle), (-1, spec.rearAxle)].map { side, axle in
      Wheel(left: side * spec.halfTrack, forward: axle, isFront: axle > 0, compression: rest)
    }
  }
}

public final class Vehicle {
  public internal(set) var state: VehicleState
  public private(set) var spec: CarSpec
  private let road: Road
  private let surface: Grip
  private let realHold: Hold
  private let steering: Steering
  private let handbrake: HandbrakeFeel
  private let sides: Sides
  private let verge: Sides?
  private var leftover = 0.0

  public init(road: Road, stage: StageDefinition, spec: CarSpec = CarSpec()) {
    self.road = road
    self.spec = spec
    state = VehicleState(spec)
    surface = stage.grip
    realHold = stage.hold
    steering = stage.steering
    handbrake = stage.handbrake
    (sides, verge) = (stage.sides, stage.verge)
    placeOnRoad(20)
  }

  /// Another car, or the same with other parts. It takes the place of the old one, standing still.
  public func change(to spec: CarSpec) {
    let place = road.locate(state.x, state.z).row.station
    self.spec = spec
    state = VehicleState(spec)
    placeOnRoad(place)
  }

  /// The same car with another handling, on the move.
  public func adjust(to spec: CarSpec) { self.spec = spec }

  /// Puts the car as it was, for a replay.
  public func show(_ recorded: VehicleState) { state = recorded }

  public func placeOnRoad(_ z: Double) {
    let row = road.at(z)
    (state.x, state.z, state.y) = (row.x, row.z, road.heightAt(row.x, row.z, BANK_FIRMNESS) + 0.05)
    (state.yaw, state.pitch, state.roll) = (row.heading, 0, 0)
    (state.velocityX, state.velocityY, state.velocityZ) = (0, 0, 0)
    (state.yawRate, state.pitchRate, state.rollRate) = (0, 0, 0)
    (state.steerAngle, state.forwardSpeed, state.lateralSpeed) = (0, 0, 0)
    (state.gear, state.impact, state.handbrake, state.brakeSlide) = (1, 0, 0, 0)
    (state.boost, state.shiftKick, state.launch, state.wantedSlide) = (0, 0, 0, 0)
  }

  private func integrate(_ controls: Controls, _ row: RoadRow) {
    let (assists, tyres) = (spec.assists, spec.traction)
    let sin = Foundation.sin(state.yaw)
    let cos = Foundation.cos(state.yaw)
    let forward = state.velocityX * sin + state.velocityZ * cos
    let lateral = state.velocityX * cos - state.velocityZ * sin
    let speed = hypot(forward, lateral)
    state.forwardSpeed = forward
    state.lateralSpeed = lateral

    let slipAngle = speed > 3 && forward > 0 ? atan2(lateral, forward) : 0
    let hold = spec.isRealistic ? realHold : nil
    let lockup = controls.handbrake * (hold == nil ? handbrake.strength * max(0, 1 - abs(slipAngle) / handbrake.widest) : 1)
    state.handbrake += max(-HANDBRAKE_RELEASE * STEP, min((hold == nil ? HANDBRAKE_PULL : REAL_HANDBRAKE_PULL) * STEP, lockup - state.handbrake))
    let steerLimit = 0.54 / (1 + pow(speed / 23, 2)) + 0.08
    let isGripping = surface.keepsTraction && state.handbrake < 0.05
    let countersteer = slipAngle * max(0, assists.counter - 0.42 * state.handbrake)
    let tug = -tyres.tug * controls.throttle * (state.wheels[0].load - state.wheels[1].load) / (state.wheels[0].load + state.wheels[1].load + 1)
    let wantedSteer = max(-0.62, min(0.62, controls.steer * steerLimit * (hold == nil ? steering.lock : 1) + countersteer + spec.steeringPull + tug))
    let frontPath = atan2(lateral + state.yawRate * spec.frontAxle, abs(forward) + 0.9)
    let steerRoom = forward <= 0 || state.handbrake >= 0.05 ? .infinity : hold.map { $0.peak.front * (surface.keepsTraction ? 1.1 : LOOSE_STEER_ROOM) } ?? (isGripping ? GRIPPING_SLIP / surface.frontBite : .infinity)
    let targetSteer = max(frontPath - steerRoom, min(frontPath + steerRoom, wantedSteer))
    let steerChange = targetSteer - state.steerAngle
    let steerStep = (hold == nil ? steering.rate : min(HANDS, steering.rate)) * spec.steeringRate * (steerChange * state.yawRate < 0 ? steering.recovery : 1) * STEP
    state.steerAngle += max(-steerStep, min(steerStep, steerChange))

    let isStanding = isStandingOnBrakes(controls, forward)
    let isReversing = controls.brake > 0.1 && forward < 1.5 && !isStanding && !(spec.holdsWithThrottle && controls.throttle > 0.05)
    let holding = isStanding ? STANDING_HOLD : spec.holding
    let gearSpeed = spec.gearSpeeds[state.gear - 1]
    let turning = min(1, (hold == nil ? abs(forward) : speed) / gearSpeed)
    let revs = state.gear == 1 ? max(LAUNCH_REVS, turning) : turning
    let boostStep = STEP / max(spec.lag, 0.01)
    state.boost += max(-BOOST_FALL * STEP, min(boostStep, controls.throttle * min(1, revs * 1.8) - state.boost))
    let output = spec.curve.at(revs) * (1 - spec.turboShare * (1 - state.boost))
    state.launch = max(0, state.launch - STEP / LAUNCH.seconds)
    let available = min(spec.peakDrive, spec.power / max(abs(forward), 5)) * output * (1 + LAUNCH.drive * state.launch)
    let isShifting = state.shiftTimer > 0
    if !isShifting { state.shiftKick *= 1 - SHIFT_KICK_FADE * STEP }
    let kicked = state.shiftKick * controls.throttle
    let grade = surface.keepsTraction ? spec.pavedGrip : spec.looseGrip
    let dragging = spec.engineBraking * (1 - controls.throttle) * turning * (spec.gearSpeeds[0] / gearSpeed).squareRoot()
    let limiter = min(1, max(0, (spec.topSpeed - forward) / 1.5))
    let engineForce = isShifting ? 0 : pow(controls.throttle, spec.throttleCurve) * available * limiter - jsSign(forward) * dragging
    let drive = isReversing && controls.throttle < 0.1 ? -controls.brake * 5000 * max(0, 1 + forward / 9) : engineForce
    let braking = isReversing ? 0 : controls.brake * spec.brakeForce

    let isCountering = controls.steer * state.yawRate < 0
    let loosened = isCountering || hold != nil ? 0 : surface.brakeSlide * assists.brakeLoose * controls.brake * abs(controls.steer) * max(0, 1 - abs(slipAngle) / BRAKE_SLIDE_ANGLE)
    state.brakeSlide += max(-BRAKE_SLIDE_RELEASE * STEP, min(BRAKE_SLIDE_BUILD * STEP, loosened - state.brakeSlide))
    let pedals = spec.drivetrain == .rear ? controls.throttle : min(1, 2 * min(controls.throttle, controls.brake))
    let slideChange = pedals > state.wantedSlide ? SLIDE_START.byPedals : abs(slipAngle) < SLIDE_START.straight ? -SLIDE_START.fade : 0
    state.wantedSlide = max(state.handbrake, min(1, max(0, state.wantedSlide + slideChange * STEP)))
    let poised = hold == nil || spec.poise == 0 ? 0 : 1 - state.wantedSlide
    let planted = hold == nil ? smoothstep(spec.slideEdge, 0.08, abs(slipAngle)) : 0
    let frontHold = (1 + planted * spec.corneringGrip.front) * (1 - spec.entryPush * (1 - controls.throttle))
    let rearHold = hold.map { spec.rearGrip * $0.rear * (1 + spec.poise * poised) } ?? (surface.rearGrip - state.brakeSlide) * (1 + planted * (spec.corneringGrip.rear * (1 - assists.powerSlide * controls.throttle)))

    let frontLoad = 2 * (spec.balance - spec.rearAxle) / spec.wheelbase
    let (frontSpring, rearSpring) = (spec.spring * frontLoad, spec.spring * (2 - frontLoad))
    let (frontDamper, rearDamper) = (spec.damper * frontLoad, spec.damper * (2 - frontLoad))
    let restCompression = state.restCompression
    let bite = hold == nil ? spec.brakingBite * (1 - spec.biteFade * controls.throttle) : 0
    let braked = hold == nil ? 1 : spec.brakeUse

    var totalForward = 0.0
    var totalLeft = 0.0
    var totalUp = 0.0
    var yawTorque = 0.0
    var pitchTorque = 0.0
    var rollTorque = 0.0
    var contacts = 0.0

    for index in state.wheels.indices {
      var wheel = state.wheels[index]
      defer { state.wheels[index] = wheel }
      wheel.x = state.x + sin * wheel.forward + cos * wheel.left
      wheel.z = state.z + cos * wheel.forward - sin * wheel.left
      wheel.ground = road.heightAt(wheel.x, wheel.z, BANK_FIRMNESS)
      let mount = state.y + wheel.left * state.roll - wheel.forward * state.pitch
      let compression = max(-DROOP, min(0.3, restCompression + wheel.ground - mount))
      let compressionRate = (compression - wheel.compression) / STEP
      wheel.compression = compression
      let bumpStop = max(0, compression - 0.17) * 160000
      let load = compression <= 0 ? 0 : max(0, min(26000, compression * (wheel.isFront ? frontSpring : rearSpring) + compressionRate * (wheel.isFront ? frontDamper : rearDamper) + bumpStop))
      wheel.load = load
      totalUp += load
      pitchTorque -= load * (wheel.forward - spec.balance)
      rollTorque += load * wheel.left

      let angle = wheel.isFront ? state.steerAngle : 0
      let wheelCos = Foundation.cos(angle)
      let wheelSin = Foundation.sin(angle)
      let localForward = forward - state.yawRate * wheel.left
      let localLeft = lateral + state.yawRate * wheel.forward
      let rolling = localForward * wheelCos + localLeft * wheelSin
      let sliding = localLeft * wheelCos - localForward * wheelSin
      let locked = wheel.isFront ? 0 : state.handbrake
      let driveSplit = wheel.isFront ? spec.driveSplit.front : spec.driveSplit.rear
      let demand = drive * driveSplit - jsSign(rolling) * min(1, abs(rolling) * holding) * braking * (wheel.isFront ? spec.brakeSplit.front : spec.brakeSplit.rear)

      let spinTarget = rolling / spec.wheelRadius * (1 - locked)
      let excess = load > 0 ? max(0, abs(demand) / (load * surface.road) - 0.8) : controls.throttle * 1.5
      let wheelspin = isGripping ? 0 : jsSign(demand) * min(26, excess * 16) * (1 - locked)
      wheel.spin += (spinTarget + wheelspin) * STEP

      if load <= 0 {
        wheel.slip = 0
        continue
      }
      contacts += 1

      let away = abs(state.offset)
      let shoulder = state.offset > 0 ? row.leftBank : row.rightBank
      let (onRoad, offRoad) = hold.map { ($0.road * pow(max(load, 300) / spec.restLoad, -LOAD_LOSS), $0.loose) } ?? (surface.road, surface.loose)
      let loose = offRoad + max(0, onRoad * CUT_GRIP - offRoad) * (1 - shoulder)
      let bonus = driveSplit > 0 ? 1 + tyres.bonus * controls.throttle : 1
      let sticking = (wheel.isFront ? frontHold : rearHold) * (away > row.halfWidth + 0.8 ? loose : onRoad * (1 - row.ice)) * spec.grip * grade * bonus * (1 - kicked * 2 * driveSplit) * (1 + (hold == nil ? LAUNCH.grip : REAL_LAUNCH_GRIP) * state.launch)
      let grip = sticking * load * (isReversing ? 1 : 1 + bite * controls.brake)
      let slip = atan2(sliding, abs(rolling) + 0.9)
      let cornering = -grip * (hold.map { $0.share(slip, isFront: wheel.isFront, edge: spec.tyreEdge) } ?? Foundation.sin(1.42 * atan((wheel.isFront ? surface.frontBite : surface.rearBite) * slip)))
      let spare = max(grip * LEAST_TRACTION, max(0, grip * grip - cornering * cornering).squareRoot())
      let brakeLimit = braking > 0 && (wheel.isFront || hold != nil) ? grip * braked * (1 - (hold == nil ? TURNING_RESERVE : wheel.isFront ? REAL_TURNING_RESERVE.front : surface.keepsTraction ? REAL_TURNING_RESERVE.pavedRear : REAL_TURNING_RESERVE.rear) * abs(controls.steer)) : .infinity
      let strongest = isGripping ? spare + (grip - spare) * tyres.spending : brakeLimit
      let lightest = min(1, state.wheels[index ^ 1].load / load)
      let hooked = tyres.most.isFinite ? min(strongest, grip * tyres.most * (lightest + (1 - lightest) * tyres.lock)) : strongest
      let wasted = hold == nil || demand * rolling <= 0 ? 0 : min(1, 3 * max(0, abs(demand) / max(1, min(hooked, grip)) - 1)) * (1 - state.launch)
      let pull = hooked * (1 - (hold?.spinning ?? 0) * (1 - DIFFERENTIAL_HELP * tyres.lock) * wasted)
      let rub = hold.map { ($0.sliding, $0.sliding) } ?? (0.55, 0.45)
      let skid = grip * locked / (hypot(rolling, sliding) + 0.4)
      let wantedAlong = max(-strongest, min(pull, demand)) * (1 - locked) - rolling * skid * rub.0
      let wantedAcross = cornering * (1 - locked) - sliding * skid * rub.1
      let isDriven = hold != nil && wantedAlong * rolling > 0
      let size = hypot(wantedAlong * (!isDriven ? 1 : surface.keepsTraction ? DRIVE_COST.paved : wheel.isFront ? DRIVE_COST.front : DRIVE_COST.rear), wantedAcross)
      let scale = size > grip ? grip / size : 1
      let along = wantedAlong * scale
      let across = wantedAcross * scale
      wheel.slip = min(1, abs(sliding) / 7 + abs(wheelspin) / 26 + locked * min(1, speed / 10))

      let bodyForward = along * wheelCos - across * wheelSin
      let bodyLeft = along * wheelSin + across * wheelCos
      totalForward += bodyForward
      totalLeft += bodyLeft
      yawTorque += (wheel.forward - spec.balance) * bodyLeft - wheel.left * bodyForward
    }

    let traction = contacts / 4
    totalUp -= spec.downforce * forward * forward * traction
    let (frontLeft, frontRight, rearLeft, rearRight) = (state.wheels[0].ground, state.wheels[1].ground, state.wheels[2].ground, state.wheels[3].ground)
    let sides = (spec.isRealistic ? verge : nil) ?? sides
    let slopeForward = (frontLeft + frontRight - rearLeft - rearRight) / 2 / spec.wheelbase
    let slopeLeft = (frontLeft + rearLeft - frontRight - rearRight) / 2 / (spec.halfTrack * 2)
    totalForward -= spec.mass * GRAVITY * slopeForward * traction + DRAG * forward * abs(forward) + ROLLING * max(-1, min(1, forward))
    totalLeft -= spec.mass * GRAVITY * slopeLeft * traction * 0.8
    pitchTorque -= totalForward * spec.centreOfMass * spec.pitching
    rollTorque += totalLeft * spec.centreOfMass * 0.75

    for end in [spec.nose, spec.tail] {
      let x = state.x + sin * end
      let z = state.z + cos * end
      let place = road.locate(x, z)
      let (row, offset) = (place.row, place.offset)
      let side = jsSign(offset)
      let endX = state.velocityX + state.yawRate * cos * end
      let endZ = state.velocityZ - state.yawRate * sin * end
      let headingAcross = Foundation.cos(state.yaw - row.heading)

      let beyondRail = abs(offset) - row.halfWidth - RAIL_GAP
      if abs(beyondRail) < FLANK && road.isRailed(row.arc, side) {
        let face = side * (beyondRail < 0 ? 1 : -1)
        let closing = max(0, (endX * row.cos - endZ * row.sin) * face)
        let press = (FLANK - abs(beyondRail)) * RAIL.spring + closing * RAIL.damping
        let rub = press * RAIL.friction * max(-1, min(1, endX * row.sin + endZ * row.cos))
        let railX = -face * press * row.cos - rub * row.sin
        let railZ = face * press * row.sin - rub * row.cos
        totalForward += railX * sin + railZ * cos
        totalLeft += railX * cos - railZ * sin
        yawTorque -= face * press * headingAcross * end * 0.5
        state.impact = max(state.impact, (closing - HARMLESS_TOUCH) * RAIL.thud)
      }

      let depth = abs(offset) - (row.halfWidth - 0.75)
      if depth <= 0 || contacts == 0 { continue }
      let outward = max(0, (endX * row.cos - endZ * row.sin) * side)
      let along = endX * row.sin + endZ * row.cos
      let height = side > 0 ? row.leftBank : row.rightBank
      let bank = height * min(1, depth / 0.4) * (1 - smoothstep(BANK_WIDTH - 1, BANK_WIDTH, depth))
      let push = bank * (sides.hold + outward * sides.stopping)
      let scrape = push * sides.friction * max(-1, min(1, along))
      let plough = bank * sides.plough + min(1, depth) * sides.drag
      let forceX = -side * push * row.cos - scrape * row.sin - state.velocityX * plough
      let forceZ = side * push * row.sin - scrape * row.cos - state.velocityZ * plough
      totalForward += forceX * sin + forceZ * cos
      totalLeft += forceX * cos - forceZ * sin
      yawTorque -= side * push * headingAcross * end * 0.5
      if depth < BANK_WIDTH { state.impact = max(state.impact, (outward - HARMLESS_TOUCH) * sides.thud * height) }
    }

    let kick = state.handbrake * controls.steer * assists.handbrakeKick * min(1, speed / 12)
    let overshoot = slipAngle * state.yawRate < 0 ? max(0, abs(slipAngle) - assists.driftAngle - (POISED_ANGLE - assists.driftAngle) * poised) : 0
    let snapping = hold != nil && slipAngle * state.yawRate > 0 ? spec.slideHold * state.wantedSlide * (0.4 + 0.6 * controls.throttle) : 0
    let drift = speed > 4 ? min(1, max(0, abs(slipAngle) - 0.12) / 0.4) * traction * surface.slide : 0
    let pull = -jsSign(slipAngle) * drift * assists.driftPull * spec.mass
    let scrub = drift * assists.driftScrub * (1 - controls.throttle) * spec.mass
    totalForward -= (pull * lateral + scrub * forward) / max(speed, 1)
    totalLeft += (pull * forward - scrub * lateral) / max(speed, 1)
    let wantedYaw = kick + controls.steer * drift * assists.driftSteer - state.yawRate * (snapping + min(12, overshoot * 24) * assists.spinGuard * (hold == nil ? 1 : 1 - HANDBRAKE_FREEDOM * state.handbrake) + (isCountering ? assists.catching * min(1, abs(slipAngle) / 0.2) : 0))
    yawTorque += wantedYaw * spec.yawInertia * traction

    state.velocityX += (totalForward * sin + totalLeft * cos) / spec.mass * STEP
    state.velocityZ += (totalForward * cos - totalLeft * sin) / spec.mass * STEP
    state.velocityY += (totalUp / spec.mass - GRAVITY) * STEP
    state.yawRate += yawTorque / spec.yawInertia * STEP
    state.yawRate *= 1 - spec.yawDamping * STEP
    state.pitchRate += pitchTorque / spec.pitchInertia * STEP
    state.rollRate += rollTorque / spec.rollInertia * STEP
    let tumbleDamping = 1.2 + (contacts == 0 ? AIR_DAMPING * spec.airCalm : 0)
    state.pitchRate *= 1 - tumbleDamping * STEP
    state.rollRate *= 1 - tumbleDamping * STEP

    state.x += state.velocityX * STEP
    state.y += state.velocityY * STEP
    state.z += state.velocityZ * STEP
    state.yaw += state.yawRate * STEP
    state.pitch = max(-0.6, min(0.6, state.pitch + state.pitchRate * STEP))
    state.roll = max(-0.6, min(0.6, state.roll + state.rollRate * STEP))

    let floor = (frontLeft + frontRight + rearLeft + rearRight) / 4 - 0.12
    if state.y < floor {
      state.y = floor
      state.velocityY = max(0, state.velocityY)
    }
    if state.isAirborne && contacts > 0 { state.impact = max(state.impact, slopeForward * forward - state.velocityY) }
    state.isAirborne = contacts == 0
  }

  private func collide(_ trees: [Collider]) {
    for tree in trees {
      for end in [1.15, -1.15] {
        let x = state.x + sin(state.yaw) * end
        let z = state.z + cos(state.yaw) * end
        let deltaX = x - tree.x
        let deltaZ = z - tree.z
        let distance = hypot(deltaX, deltaZ)
        let overlap = CAR_RADIUS + tree.radius - distance
        if overlap <= 0 || distance == 0 { continue }
        let normalX = deltaX / distance
        let normalZ = deltaZ / distance
        state.x += normalX * overlap
        state.z += normalZ * overlap
        let closing = state.velocityX * normalX + state.velocityZ * normalZ
        if closing >= 0 { continue }
        let kept = max(0, min(0.8, 1 + CRASH_FRICTION * closing / hypot(state.velocityX, state.velocityZ)))
        state.velocityX = (state.velocityX - normalX * closing * 1.25) * kept
        state.velocityZ = (state.velocityZ - normalZ * closing * 1.25) * kept
        let lever = end * (cos(state.yaw) * normalX - sin(state.yaw) * normalZ)
        state.yawRate -= closing * lever * 0.22
        state.impact = max(state.impact, -closing)
      }
    }
  }

  private func isStandingOnBrakes(_ controls: Controls, _ forward: Double) -> Bool {
    controls.brake > 0.1 && controls.throttle > 0.05 && abs(forward) < 1.5
  }

  private func updateGearbox(_ delta: Double, _ controls: Controls) {
    let throttle = controls.throttle
    let speed = spec.isRealistic ? hypot(state.forwardSpeed, state.lateralSpeed) : abs(state.forwardSpeed)
    state.shiftTimer = max(0, state.shiftTimer - delta)
    let spinning = state.wheels.reduce(0) { $0 + $1.slip } / 4
    let ratio = min(1.02, speed / spec.gearSpeeds[state.gear - 1] + spinning * throttle * 0.22)
    let isHeld = spec.holdsWithThrottle && controls.brake > 0.1 && speed < spec.gearSpeeds[state.gear - 1] * 0.97
    let isTooFast = (spec.isRealistic ? speed / spec.gearSpeeds[state.gear - 1] : ratio) > 0.97 && !isHeld && state.gear < spec.gearSpeeds.count
    let isTooSlow = state.gear > 1 && speed < spec.gearSpeeds[state.gear - 2] * 0.72
    if state.shiftTimer == 0 && (isTooFast || isTooSlow) {
      state.gear += isTooFast ? 1 : -1
      state.shiftKick = spec.shiftKick
      state.shiftTimer = spec.shiftTime
    }
    let launch = (spec.holdsWithThrottle || isStandingOnBrakes(controls, state.forwardSpeed)) && state.gear == 1 ? LAUNCH_REVS * spec.maxRpm * throttle : 0
    let target = max(spec.idleRpm + throttle * 1500, ratio * spec.maxRpm, launch)
    state.rpm += (target - state.rpm) * min(1, delta * 16)
    state.throttle = throttle
  }

  func hold(_ delta: Double, _ controls: Controls) {
    let before = state
    update(delta, Controls(steer: controls.steer, handbrake: 1), [])
    (state.x, state.z, state.yaw) = (before.x, before.z, before.yaw)
    (state.velocityX, state.velocityZ, state.yawRate) = (0, 0, 0)
    state.rpm = max(state.rpm, before.rpm + (controls.throttle * (spec.maxRpm - 800) - before.rpm) * min(1, delta * 7))
  }

  public func update(_ delta: Double, _ controls: Controls, _ trees: [Collider]) {
    state.impact = 0
    leftover = min(0.1, leftover + delta)
    while leftover >= STEP {
      let place = road.locate(state.x, state.z)
      state.offset = place.offset
      integrate(controls, place.row)
      leftover -= STEP
    }
    collide(trees)
    updateGearbox(delta, controls)
  }
}
