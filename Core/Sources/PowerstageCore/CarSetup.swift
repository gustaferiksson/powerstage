import Foundation

public enum ComponentGroup: String, CaseIterable, Sendable { case engine, drivetrain, chassis }

public enum Component: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable {
  case pistons, camshaft, turbo, exhaust, engineComputer
  case gearbox, clutch, differential
  case dampers, brakes, tyres, weight

  public static let maxLevel = 3

  public var group: ComponentGroup {
    switch self {
    case .pistons, .camshaft, .turbo, .exhaust, .engineComputer: .engine
    case .gearbox, .clutch, .differential: .drivetrain
    case .dampers, .brakes, .tyres, .weight: .chassis
    }
  }

  public func name(for car: CarId) -> String {
    switch self {
    case .pistons: "Pistons"
    case .camshaft: "Camshaft"
    case .turbo: car.hasTurbo ? "Turbo" : "Throttle bodies"
    case .exhaust: "Exhaust"
    case .engineComputer: car == .escort ? "Ignition" : "Engine computer"
    case .gearbox: "Gearbox"
    case .clutch: "Clutch"
    case .differential: "Differential"
    case .dampers: "Dampers"
    case .brakes: "Brakes"
    case .tyres: "Tyres"
    case .weight: "Weight"
    }
  }

  /// What a higher level feels like, in one line.
  public func effect(for car: CarId) -> String {
    switch self {
    case .pistons: "Pulls harder at all revs"
    case .camshaft: "Much stronger at high revs, a little weaker low down"
    case .turbo: car.hasTurbo ? "More peak power, but more lag" : "Sharper and stronger in the middle of the revs"
    case .exhaust: car.hasTurbo ? "A little more power, less lag and less weight" : "A little more power and less weight"
    case .engineComputer: car.hasTurbo ? "Less turbo lag and more pull at low revs" : "More pull at low revs"
    case .gearbox: "Closer gears and a harder launch"
    case .clutch: "Faster gear changes"
    case .differential: "Pulls harder out of corners"
    case .dampers: "Calmer over bumps and softer landings"
    case .brakes: "Brakes later and harder"
    case .tyres: "More grip everywhere"
    case .weight: "Lighter: quicker at everything"
    }
  }
}

/// 0 is whole and 1 is worst. A damaged car is slower, but always drives.
public struct CarDamage: Codable, Equatable, Sendable {
  public var engine = 0.0
  public var steering = 0.0
  public var suspension = 0.0

  public init(engine: Double = 0, steering: Double = 0, suspension: Double = 0) {
    (self.engine, self.steering, self.suspension) = (engine, steering, suspension)
  }

  public var total: Double { (engine + steering + suspension) / 3 }

  func adding(_ other: CarDamage) -> CarDamage {
    CarDamage(engine: min(1, engine + other.engine), steering: min(1, steering + other.steering), suspension: min(1, suspension + other.suspension))
  }
}

public struct CarSetup: Codable, Equatable, Sendable {
  public let car: CarId
  public private(set) var levels: [Component: Int]

  public init(_ car: CarId, levels: [Component: Int] = [:]) { (self.car, self.levels) = (car, levels) }

  public subscript(component: Component) -> Int {
    get { min(Component.maxLevel, max(0, levels[component] ?? 0)) }
    set { levels[component] = min(Component.maxLevel, max(0, newValue)) }
  }

  public func spec(damage: CarDamage = CarDamage()) -> CarSpec {
    var spec = car.stock
    let level = { (component: Component) in Double(self[component]) }

    spec.peakDrive *= 1 + 0.05 * level(.pistons)
    spec.power *= 1 + 0.03 * level(.pistons)
    spec.curve.high += 0.07 * level(.camshaft)
    spec.curve.middle += 0.02 * level(.camshaft)
    spec.curve.low -= 0.02 * level(.camshaft)
    if car.hasTurbo {
      spec.power *= 1 + 0.06 * level(.turbo)
      spec.peakDrive *= 1 + 0.03 * level(.turbo)
      spec.turboShare += 0.03 * level(.turbo)
      spec.lag += 0.12 * level(.turbo)
    } else {
      spec.curve.middle += 0.06 * level(.turbo)
      spec.curve.high += 0.03 * level(.turbo)
    }
    spec.power *= 1 + 0.02 * level(.exhaust)
    spec.lag *= 1 - 0.07 * level(.exhaust)
    spec.mass -= 5 * level(.exhaust)
    spec.lag *= 1 - 0.2 * level(.engineComputer)
    spec.curve.low += 0.05 * level(.engineComputer)
    spec.curve.middle += 0.02 * level(.engineComputer)

    for gear in 0..<spec.gearSpeeds.count - 1 { spec.gearSpeeds[gear] += (spec.gearSpeeds[gear + 1] - spec.gearSpeeds[gear]) * 0.04 * level(.gearbox) }
    spec.peakDrive *= 1 + 0.03 * level(.gearbox)
    spec.shiftTime *= 1 - 0.22 * level(.clutch)
    spec.traction.lock += (1 - spec.traction.lock) * 0.28 * level(.differential)
    spec.traction.bonus += 0.02 * level(.differential)
    if spec.drivetrain == .front { spec.traction.tug += 0.012 * level(.differential) }

    spec.damper += (max(spec.damper, 1.55 * (spec.mass / 4 * spec.spring).squareRoot()) - spec.damper) * level(.dampers) / 3
    spec.softLanding += 0.2 * level(.dampers)
    spec.brakeForce *= 1 + 0.08 * level(.brakes)
    spec.brakingBite += 0.03 * level(.brakes)
    spec.grip *= 1 + 0.015 * level(.tyres) + 0.005 * level(.dampers)
    let lightness = 1 - 0.04 * level(.weight)
    spec.mass *= lightness
    spec.yawInertia *= lightness
    spec.pitchInertia *= lightness
    spec.rollInertia *= lightness

    spec.power *= 1 - 0.25 * damage.engine
    spec.peakDrive *= 1 - 0.15 * damage.engine
    spec.steeringRate *= 1 - 0.35 * damage.steering
    spec.steeringPull += 0.02 * damage.steering
    spec.grip *= 1 - 0.1 * damage.suspension
    spec.damper *= 1 - 0.3 * damage.suspension
    return spec
  }
}

extension CarId {
  public var hasTurbo: Bool { self != .golf && self != .escort }

  var stock: CarSpec {
    var spec = CarSpec()
    if self == .yaris { return spec }
    spec.traction = Traction(spending: 0.5, most: 1, lock: 0.45)
    spec.biteFade = 0.5
    spec.holding = 8
    spec.holdsWithThrottle = true
    spec.pitching = 0.75
    spec.assists.brakeLoose = 0.4
    switch self {
    case .golf:
      spec.drivetrain = .front
      spec.setSize(mass: 1090, wheelbase: 2.475, halfTrack: 0.715, balance: 0.24, wheelRadius: 0.305)
      (spec.power, spec.peakDrive, spec.engineBraking) = (142000, 6800, 2600)
      spec.curve = PowerCurve(low: 0.72, middle: 0.92, high: 1)
      spec.gearSpeeds = [13, 21, 29, 37, 47]
      (spec.shiftTime, spec.idleRpm, spec.maxRpm) = (0.24, 1900, 8000)
      (spec.brakeForce, spec.brakingBite) = (12500, 0.24)
      (spec.driveSplit, spec.brakeSplit) = ((0.5, 0), (0.31, 0.19))
      (spec.spring, spec.damper) = (36000, 3500)
      spec.grip = 0.95
      spec.traction.spending = 0.8
      (spec.assists.powerSlide, spec.assists.driftSteer, spec.assists.driftPull, spec.assists.brakeLoose) = (0, 1.4, 5, 0.8)
    case .volvo:
      spec.drivetrain = .rear
      spec.setSize(mass: 1400, wheelbase: 2.65, halfTrack: 0.72, balance: 0.07, wheelRadius: 0.315)
      (spec.power, spec.peakDrive, spec.engineBraking) = (250000, 9800, 2600)
      spec.curve = PowerCurve(low: 0.94, middle: 1, high: 0.9)
      (spec.turboShare, spec.lag) = (0.35, 0.8)
      spec.gearSpeeds = [15, 25, 35, 45, 54]
      (spec.shiftTime, spec.idleRpm, spec.maxRpm) = (0.26, 1500, 6800)
      (spec.brakeForce, spec.brakingBite) = (16000, 0.26)
      (spec.driveSplit, spec.brakeSplit) = ((0, 0.5), (0.31, 0.19))
      (spec.spring, spec.damper) = (42000, 4100)
      spec.grip = 0.97
      spec.traction.spending = 0.65
      (spec.assists.catching, spec.assists.driftAngle) = (2.5, 0.5)
    case .escort:
      spec.drivetrain = .rear
      spec.setSize(mass: 1080, wheelbase: 2.4, halfTrack: 0.7, balance: 0.04, wheelRadius: 0.305)
      (spec.power, spec.peakDrive, spec.engineBraking) = (196000, 8200, 2700)
      spec.curve = PowerCurve(low: 0.66, middle: 0.9, high: 1.06)
      spec.gearSpeeds = [14, 23, 32, 41, 50]
      (spec.shiftTime, spec.idleRpm, spec.maxRpm) = (0.2, 2000, 9000)
      (spec.brakeForce, spec.brakingBite) = (13000, 0.27)
      (spec.driveSplit, spec.brakeSplit) = ((0, 0.5), (0.31, 0.19))
      (spec.spring, spec.damper) = (36000, 3700)
      spec.grip = 0.97
      spec.traction.spending = 0.8
      (spec.assists.catching, spec.assists.driftAngle, spec.assists.driftSteer) = (2, 0.55, 2.5)
    case .delta:
      spec.setSize(mass: 1270, wheelbase: 2.48, halfTrack: 0.725, balance: 0.14, wheelRadius: 0.31)
      (spec.power, spec.peakDrive, spec.engineBraking) = (252000, 10200, 1800)
      spec.curve = PowerCurve(low: 0.8, middle: 1, high: 0.96)
      (spec.turboShare, spec.lag) = (0.45, 0.9)
      spec.gearSpeeds = [14, 23, 32, 41, 52]
      (spec.shiftTime, spec.idleRpm, spec.maxRpm) = (0.17, 1800, 7600)
      (spec.brakeForce, spec.brakingBite) = (16500, 0.3)
      (spec.driveSplit, spec.brakeSplit) = ((0.235, 0.265), (0.325, 0.175))
      (spec.spring, spec.damper) = (42000, 4400)
      spec.grip = 0.99
      spec.assists.catching = 1
    case .impreza:
      spec.setSize(mass: 1300, wheelbase: 2.52, halfTrack: 0.735, balance: 0.12, wheelRadius: 0.32)
      (spec.power, spec.peakDrive, spec.engineBraking) = (270000, 10700, 1800)
      spec.curve = PowerCurve(low: 0.84, middle: 1, high: 0.98)
      (spec.turboShare, spec.lag) = (0.4, 0.7)
      spec.gearSpeeds = [14.5, 24, 33, 43, 54]
      (spec.shiftTime, spec.idleRpm, spec.maxRpm) = (0.14, 1900, 7800)
      (spec.brakeForce, spec.brakingBite) = (17500, 0.32)
      (spec.driveSplit, spec.brakeSplit) = ((0.25, 0.25), (0.325, 0.175))
      (spec.spring, spec.damper) = (43000, 4700)
      spec.grip = 0.99
      spec.assists.catching = 1.5
    case .yaris: break
    }
    return spec
  }
}

private extension CarSpec {
  mutating func setSize(mass: Double, wheelbase: Double, halfTrack: Double, balance: Double, wheelRadius: Double) {
    let size = mass / self.mass
    yawInertia *= size * pow(wheelbase / self.wheelbase, 2)
    pitchInertia *= size
    rollInertia *= size * pow(halfTrack / self.halfTrack, 2)
    (frontAxle, rearAxle) = (wheelbase / 2, -wheelbase / 2)
    (self.mass, self.halfTrack, self.balance, self.wheelRadius) = (mass, halfTrack, balance, wheelRadius)
  }
}
