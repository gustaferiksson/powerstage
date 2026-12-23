import Foundation

let WHEEL_RADIUS = 0.325
let GRAVITY = 9.81
private let MASS = 1360.0
private let YAW_INERTIA = 1500.0
private let PITCH_INERTIA = 1900.0
private let ROLL_INERTIA = 620.0
private let CENTRE_OF_MASS = 0.42
private let SPRING = 46000.0
private let DAMPER = 5200.0
private let STATIC_COMPRESSION = MASS * GRAVITY / 4 / SPRING
private let DROOP = 0.13
private let PEAK_POWER = 330000.0
private let PEAK_DRIVE = 12500.0
private let BRAKE_FORCE = 21000.0
private let BRAKING_BITE = 0.35
private let CORNERING_GRIP = (front: 0.14, rear: 0.12)
private let POWER_SLIDE = 0.35
private let TURNING_RESERVE = 0.35
private let LEAST_TRACTION = 0.35
private let FRONT_AXLE = 1.315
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
private let GEAR_TOP_SPEEDS = [15.0, 24, 34, 44, 57]
private let IDLE_RPM = 2200.0
private let MAX_RPM = 8400.0
private let CAR_RADIUS = 0.95
private let HANDBRAKE_KICK = 3.0
private let HANDBRAKE_PULL = 6.0
private let HANDBRAKE_RELEASE = 8.0
private let DRIFT_ANGLE = 0.6
private let DRIFT_PULL = 6.0
private let DRIFT_STEER = 2.2
private let DRIFT_SCRUB = 0.3
private let AIR_DAMPING = 2.5

public struct Wheel {
  public let left: Double
  public let forward: Double
  public let isFront: Bool
  public var ground = 0.0
  public var compression = STATIC_COMPRESSION
  public var load = 0.0
  public var spin = 0.0
  public var slip = 0.0
  public var x = 0.0
  public var z = 0.0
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
  public var rpm = IDLE_RPM, shiftTimer = 0.0, throttle = 0.0
  public var offset = 0.0, impact = 0.0, handbrake = 0.0, brakeSlide = 0.0
  public var isAirborne = false
  public let restCompression = STATIC_COMPRESSION
  public var wheels = [
    Wheel(left: 0.8, forward: 1.315, isFront: true),
    Wheel(left: -0.8, forward: 1.315, isFront: true),
    Wheel(left: 0.8, forward: -1.315, isFront: false),
    Wheel(left: -0.8, forward: -1.315, isFront: false),
  ]
}

public final class Vehicle {
  public private(set) var state = VehicleState()
  private let road: Road
  private let surface: Grip
  private let steering: Steering
  private let handbrake: HandbrakeFeel
  private let sides: Sides
  private var leftover = 0.0

  public init(road: Road, stage: StageDefinition) {
    self.road = road
    surface = stage.grip
    steering = stage.steering
    handbrake = stage.handbrake
    sides = stage.sides
    placeOnRoad(20)
  }

  public func placeOnRoad(_ z: Double) {
    let row = road.at(z)
    (state.x, state.z, state.y) = (row.x, z, road.heightAt(row.x, z, BANK_FIRMNESS) + 0.05)
    (state.yaw, state.pitch, state.roll) = (row.heading, 0, 0)
    (state.velocityX, state.velocityY, state.velocityZ) = (0, 0, 0)
    (state.yawRate, state.pitchRate, state.rollRate) = (0, 0, 0)
    (state.steerAngle, state.forwardSpeed, state.lateralSpeed) = (0, 0, 0)
    (state.gear, state.impact, state.handbrake, state.brakeSlide) = (1, 0, 0, 0)
  }

  private func integrate(_ controls: Controls, _ halfWidth: Double) {
    let sin = Foundation.sin(state.yaw)
    let cos = Foundation.cos(state.yaw)
    let forward = state.velocityX * sin + state.velocityZ * cos
    let lateral = state.velocityX * cos - state.velocityZ * sin
    let speed = hypot(forward, lateral)
    state.forwardSpeed = forward
    state.lateralSpeed = lateral

    let slipAngle = speed > 3 && forward > 0 ? atan2(lateral, forward) : 0
    let lockup = controls.handbrake * handbrake.strength * max(0, 1 - abs(slipAngle) / handbrake.widest)
    state.handbrake += max(-HANDBRAKE_RELEASE * STEP, min(HANDBRAKE_PULL * STEP, lockup - state.handbrake))
    let steerLimit = 0.54 / (1 + pow(speed / 23, 2)) + 0.08
    let isGripping = surface.keepsTraction && state.handbrake < 0.05
    let countersteer = slipAngle * (0.72 - 0.42 * state.handbrake)
    let wantedSteer = max(-0.62, min(0.62, controls.steer * steerLimit * steering.lock + countersteer))
    let frontPath = atan2(lateral + state.yawRate * FRONT_AXLE, abs(forward) + 0.9)
    let steerRoom = isGripping && forward > 0 ? GRIPPING_SLIP / surface.frontBite : .infinity
    let targetSteer = max(frontPath - steerRoom, min(frontPath + steerRoom, wantedSteer))
    let steerChange = targetSteer - state.steerAngle
    let steerStep = steering.rate * (steerChange * state.yawRate < 0 ? steering.recovery : 1) * STEP
    state.steerAngle += max(-steerStep, min(steerStep, steerChange))

    let isReversing = controls.brake > 0.1 && forward < 1.5
    let available = min(PEAK_DRIVE, PEAK_POWER / max(abs(forward), 5))
    let isShifting = state.shiftTimer > 0
    let engineForce = isShifting ? 0 : controls.throttle * available
    let drive = isReversing && controls.throttle < 0.1 ? -controls.brake * 5000 * max(0, 1 + forward / 9) : engineForce
    let braking = isReversing ? 0 : controls.brake * BRAKE_FORCE

    let isCountering = controls.steer * state.yawRate < 0
    let loosened = isCountering ? 0 : surface.brakeSlide * controls.brake * abs(controls.steer) * max(0, 1 - abs(slipAngle) / BRAKE_SLIDE_ANGLE)
    state.brakeSlide += max(-BRAKE_SLIDE_RELEASE * STEP, min(BRAKE_SLIDE_BUILD * STEP, loosened - state.brakeSlide))
    let planted = smoothstep(0.3, 0.08, abs(slipAngle))
    let frontHold = 1 + planted * CORNERING_GRIP.front
    let rearHold = (surface.rearGrip - state.brakeSlide) * (1 + planted * (CORNERING_GRIP.rear * (1 - POWER_SLIDE * controls.throttle)))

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
      let compression = max(-DROOP, min(0.3, STATIC_COMPRESSION + wheel.ground - mount))
      let compressionRate = (compression - wheel.compression) / STEP
      wheel.compression = compression
      let bumpStop = max(0, compression - 0.17) * 160000
      let load = compression <= 0 ? 0 : max(0, min(26000, compression * SPRING + compressionRate * DAMPER + bumpStop))
      wheel.load = load
      totalUp += load
      pitchTorque -= load * wheel.forward
      rollTorque += load * wheel.left

      let angle = wheel.isFront ? state.steerAngle : 0
      let wheelCos = Foundation.cos(angle)
      let wheelSin = Foundation.sin(angle)
      let localForward = forward - state.yawRate * wheel.left
      let localLeft = lateral + state.yawRate * wheel.forward
      let rolling = localForward * wheelCos + localLeft * wheelSin
      let sliding = localLeft * wheelCos - localForward * wheelSin
      let locked = wheel.isFront ? 0 : state.handbrake
      let demand = drive * (wheel.isFront ? 0.23 : 0.27) - jsSign(rolling) * min(1, abs(rolling)) * braking * (wheel.isFront ? 0.3 : 0.2)

      let spinTarget = rolling / WHEEL_RADIUS * (1 - locked)
      let excess = load > 0 ? max(0, abs(demand) / (load * surface.road) - 0.8) : controls.throttle * 1.5
      let wheelspin = isGripping ? 0 : jsSign(demand) * min(26, excess * 16) * (1 - locked)
      wheel.spin += (spinTarget + wheelspin) * STEP

      if load <= 0 {
        wheel.slip = 0
        continue
      }
      contacts += 1

      let away = abs(state.offset)
      let hold = (wheel.isFront ? frontHold : rearHold) * (away > halfWidth + 0.8 ? surface.loose : surface.road)
      let grip = hold * load * (isReversing ? 1 : 1 + BRAKING_BITE * controls.brake)
      let slip = atan2(sliding, abs(rolling) + 0.9)
      let cornering = -grip * Foundation.sin(1.42 * atan((wheel.isFront ? surface.frontBite : surface.rearBite) * slip))
      let spare = max(grip * LEAST_TRACTION, max(0, grip * grip - cornering * cornering).squareRoot())
      let brakeLimit = wheel.isFront && braking > 0 ? grip * (1 - TURNING_RESERVE * abs(controls.steer)) : .infinity
      let strongest = isGripping ? spare : brakeLimit
      let skid = grip * locked / (hypot(rolling, sliding) + 0.4)
      let wantedAlong = max(-strongest, min(strongest, demand)) * (1 - locked) - rolling * skid * 0.55
      let wantedAcross = cornering * (1 - locked) - sliding * skid * 0.45
      let size = hypot(wantedAlong, wantedAcross)
      let scale = size > grip ? grip / size : 1
      let along = wantedAlong * scale
      let across = wantedAcross * scale
      wheel.slip = min(1, abs(sliding) / 7 + abs(wheelspin) / 26 + locked * min(1, speed / 10))

      let bodyForward = along * wheelCos - across * wheelSin
      let bodyLeft = along * wheelSin + across * wheelCos
      totalForward += bodyForward
      totalLeft += bodyLeft
      yawTorque += wheel.forward * bodyLeft - wheel.left * bodyForward
    }

    let traction = contacts / 4
    let (frontLeft, frontRight, rearLeft, rearRight) = (state.wheels[0].ground, state.wheels[1].ground, state.wheels[2].ground, state.wheels[3].ground)
    let slopeForward = (frontLeft + frontRight - rearLeft - rearRight) / 2 / 2.63
    let slopeLeft = (frontLeft + rearLeft - frontRight - rearRight) / 2 / 1.6
    totalForward -= MASS * GRAVITY * slopeForward * traction + 0.95 * forward * abs(forward) + 160 * max(-1, min(1, forward))
    totalLeft -= MASS * GRAVITY * slopeLeft * traction * 0.8
    pitchTorque -= totalForward * CENTRE_OF_MASS * 0.55
    rollTorque += totalLeft * CENTRE_OF_MASS * 0.75

    for end in [1.7, -1.8] {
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

    let kick = state.handbrake * controls.steer * HANDBRAKE_KICK * min(1, speed / 12)
    let overshoot = slipAngle * state.yawRate < 0 ? max(0, abs(slipAngle) - DRIFT_ANGLE) : 0
    let drift = speed > 4 ? min(1, max(0, abs(slipAngle) - 0.12) / 0.4) * traction * surface.slide : 0
    let pull = -jsSign(slipAngle) * drift * DRIFT_PULL * MASS
    let scrub = drift * DRIFT_SCRUB * (1 - controls.throttle) * MASS
    totalForward -= (pull * lateral + scrub * forward) / max(speed, 1)
    totalLeft += (pull * forward - scrub * lateral) / max(speed, 1)
    let wantedYaw = kick + controls.steer * drift * DRIFT_STEER - state.yawRate * min(12, overshoot * 24)
    yawTorque += wantedYaw * YAW_INERTIA * traction

    state.velocityX += (totalForward * sin + totalLeft * cos) / MASS * STEP
    state.velocityZ += (totalForward * cos - totalLeft * sin) / MASS * STEP
    state.velocityY += (totalUp / MASS - GRAVITY) * STEP
    state.yawRate += yawTorque / YAW_INERTIA * STEP
    state.yawRate *= 1 - 0.9 * STEP
    state.pitchRate += pitchTorque / PITCH_INERTIA * STEP
    state.rollRate += rollTorque / ROLL_INERTIA * STEP
    let tumbleDamping = 1.2 + (contacts == 0 ? AIR_DAMPING : 0)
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

  private func updateGearbox(_ delta: Double, _ throttle: Double) {
    let speed = abs(state.forwardSpeed)
    state.shiftTimer = max(0, state.shiftTimer - delta)
    let spinning = state.wheels.reduce(0) { $0 + $1.slip } / 4
    let ratio = min(1.02, speed / GEAR_TOP_SPEEDS[state.gear - 1] + spinning * throttle * 0.22)
    let isTooFast = ratio > 0.97 && state.gear < GEAR_TOP_SPEEDS.count
    let isTooSlow = state.gear > 1 && speed < GEAR_TOP_SPEEDS[state.gear - 2] * 0.72
    if state.shiftTimer == 0 && (isTooFast || isTooSlow) {
      state.gear += isTooFast ? 1 : -1
      state.shiftTimer = 0.07
    }
    let target = max(IDLE_RPM + throttle * 1500, ratio * MAX_RPM)
    state.rpm += (target - state.rpm) * min(1, delta * 16)
    state.throttle = throttle
  }

  func hold(_ delta: Double, _ controls: Controls) {
    let before = state
    update(delta, Controls(steer: controls.steer, handbrake: 1), [])
    (state.x, state.z, state.yaw) = (before.x, before.z, before.yaw)
    (state.velocityX, state.velocityZ, state.yawRate) = (0, 0, 0)
    state.rpm = max(state.rpm, before.rpm + (controls.throttle * 7600 - before.rpm) * min(1, delta * 7))
  }

  public func update(_ delta: Double, _ controls: Controls, _ trees: [Collider]) {
    state.impact = 0
    leftover = min(0.1, leftover + delta)
    while leftover >= STEP {
      let place = road.locate(state.x, state.z)
      state.offset = place.offset
      integrate(controls, place.row.halfWidth)
      leftover -= STEP
    }
    collide(trees)
    updateGearbox(delta, controls.throttle)
  }
}
