import Foundation

private let FRAME = 1.0 / 60
private let LEVEL_ROAD = Road(RoadPlan(
  bends: [[0.001, 5000, 3000]], jumps: [], chicanes: [], widths: [], rails: (valley: 0, hillside: 0),
  relief: Relief(climb: 0, bank: 0, cornerCut: 0, rolling: 0, hills: 0, dunes: 0, hillside: 0)))

/// A car with its parts and its damage.
public struct Build: Hashable, Sendable {
  public var setup: CarSetup
  public var damage = CarDamage()

  public init(_ car: OwnedCar) { (setup, damage) = (car.setup, car.damage) }
  public init(_ car: CarId) { setup = CarSetup(car) }

  public var spec: CarSpec { setup.spec(damage: damage) }

  public mutating func repair(_ part: DamagePart) { damage[keyPath: part.field] = 0 }
}

/// What a car can do, measured by driving it on a level road.
public struct CarFigures: Equatable, Sendable {
  public enum Kind: CaseIterable, Sendable { case acceleration, exit, topSpeed, braking, tarmacGrip, snowGrip, turning, calm }

  private let values: [Kind: Double]

  public subscript(kind: Kind) -> Double { values[kind]! }

  /// From 0 to 1, between a poor car and the best one with every part.
  public func share(_ kind: Kind) -> Double {
    let (worst, best) = switch kind {
    case .acceleration: (10.0, 2.0)
    case .exit: (6.0, 48.0)
    case .topSpeed: (130.0, 255.0)
    case .braking: (44.0, 25.0)
    case .tarmacGrip: (1.0, 1.62)
    case .snowGrip: (0.67, 0.97)
    case .turning: (0.55, 0.95)
    case .calm: (54.0, 8.0)
    }
    return max(0.03, min(1, (self[kind] - worst) / (best - worst)))
  }

  public init(_ spec: CarSpec) {
    let slides = [Controls(throttle: 1, steer: 0.6), Controls(steer: 0.6), Controls(brake: 0.5, steer: 0.6)].map { controls in
      let car = rolling(spec, .snow, 60)
      drive(car, Controls(throttle: 0.5, steer: 0.6)) { $1 >= 0.4 }
      drive(car, controls) { $1 >= 1 }
      return abs(atan2(car.state.lateralSpeed, car.state.forwardSpeed)) * 180 / .pi
    }
    let turning = rolling(spec, .snow, 80)
    drive(turning, Controls(steer: 0.6)) { $1 >= 0.5 }
    let exit = rolling(spec, .snow, 45)
    drive(exit, Controls(throttle: 0.8, steer: 0.25)) { $1 >= 2 }
    let braking = rolling(spec, .tarmac, 100)
    let from = braking.state.z
    drive(braking, Controls(brake: 1)) { state, seconds in seconds > 0.1 && state.forwardSpeed < 1 }

    values = [
      .acceleration: drive(rolling(spec, .tarmac, 0), Controls(throttle: 1)) { state, _ in state.forwardSpeed >= 100 / 3.6 },
      .exit: hypot(exit.state.velocityX, exit.state.velocityZ) * 3.6 - 45,
      .topSpeed: topSpeed(spec),
      .braking: braking.state.z - from,
      .tarmacGrip: StageId.tarmac.definition.hold.road * spec.grip * spec.pavedGrip,
      .snowGrip: StageId.snow.definition.hold.road * spec.grip * spec.looseGrip,
      .turning: abs(turning.state.yawRate),
      .calm: slides.reduce(0, +) / Double(slides.count),
    ]
  }
}

private func rolling(_ spec: CarSpec, _ surface: StageId, _ kilometresPerHour: Double) -> Vehicle {
  let car = Vehicle(road: LEVEL_ROAD, stage: surface.definition, spec: spec)
  drive(car, Controls()) { $1 >= 1 }
  car.placeOnRoad(20)
  let speed = kilometresPerHour / 3.6
  car.state.velocityZ = speed
  car.state.gear = 1 + (spec.gearSpeeds.dropLast().firstIndex { $0 * 0.95 > speed } ?? spec.gearSpeeds.count - 1)
  return car
}

/// Returns the seconds until it is done.
@discardableResult
private func drive(_ car: Vehicle, _ controls: Controls, until isDone: (VehicleState, Double) -> Bool) -> Double {
  var seconds = 0.0
  while seconds < 30, !isDone(car.state, seconds) {
    car.update(FRAME, controls, [])
    car.state.x = LEVEL_ROAD.locate(car.state.x, car.state.z).row.x
    seconds += FRAME
  }
  return seconds
}

/// Where the drag takes all the power, in kilometres per hour.
private func topSpeed(_ spec: CarSpec) -> Double {
  var speed = 20.0
  while speed < spec.topSpeed, spec.power / speed * spec.curve.at(min(1, speed / spec.gearSpeeds.last!)) > DRAG * speed * speed + ROLLING { speed += 0.1 }
  return speed * 3.6
}
