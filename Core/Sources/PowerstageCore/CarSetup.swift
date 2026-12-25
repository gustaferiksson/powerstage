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

  /// What a level does and what it costs, in at most 60 characters.
  public func effect(for car: CarId, level: Int) -> String {
    let drivetrain = car.stock.drivetrain
    let effects = switch self {
    case .pistons: [
      "Standard: light nose, easy off the throttle",
      "Pulls harder, slows more when you lift",
      "Strong pull, heavier nose, firm engine braking",
      "Huge pull, heavy nose, strongest engine braking",
    ]
    case .camshaft: [
      "Standard: even pull from low to high revs",
      "Stronger at high revs, a little weaker low down",
      "Peaky: strong at the top, weak out of slow corners",
      "Race cam: wild at the top, a hole low down",
    ]
    case .turbo: car.hasTurbo ? [
      "Standard: quick to build boost",
      "More top power, a short wait for it",
      "Much more power, clear lag after every lift",
      "Biggest power, long lag: keep the throttle open",
    ] : [
      "Standard: soft and even",
      "Stronger in the middle, softer at low revs",
      "Fat middle revs, weak when the revs drop",
      "Hits hard in the middle, limp at low revs",
    ]
    case .exhaust: [
      "Standard: heavy, but pulls well at low revs",
      "A little lighter and stronger, less low pull",
      "Lighter and freer at high revs, less low pull",
      "Lightest and freest, but thin at low revs",
    ]
    case .engineComputer: [
      "Standard: gentle throttle, easy on snow",
      "Sharper throttle and more low pull",
      "Quick to answer, needs a careful finger on snow",
      "Instant answer, nervous on snow and sand",
    ]
    case .gearbox: [
      "Standard: long gears for the highest top speed",
      "Shorter gears, a little less top speed",
      "Short gears: quick out of corners, lower top speed",
      "Sprint gears: fierce start, runs out on straights",
    ]
    case .clutch: [
      "Standard: slow and smooth gear changes",
      drivetrain == .front ? "Faster changes, a small tug at the front" : "Faster changes, a small kick from the rear",
      drivetrain == .front ? "Quick changes that make the front slip" : "Quick changes that nudge the car sideways",
      drivetrain == .front ? "Instant changes, runs wide if you shift in a corner" : "Instant changes, kicks loose if you shift in a corner",
    ]
    case .differential: [
      "Standard: turns in easily, spins the inner wheel",
      "Better drive out of corners, a little push going in",
      "Strong drive out of corners, pushes going in",
      drivetrain == .front ? "Digs out of corners, tugs the wheel, pushes going in" : "Digs out of corners, needs a slide to turn in",
    ]
    case .dampers: [
      "Standard: soft, best on snow and sand",
      "Firmer: sharper on tarmac, a little less snow grip",
      "Stiff: precise on tarmac, softer landings, loose on snow",
      "Race: glued to tarmac, skittish on snow and sand",
    ]
    case .brakes: [
      "Standard: gentle and stable",
      "Stronger, the rear goes a little light",
      "Hard braking, the rear steps out if you turn",
      "Hardest braking, the rear slides when you turn in",
    ]
    case .tyres: [
      "Standard: less grip, long and easy slides",
      "More grip, slides end a little sooner",
      "Much more grip, slides end quickly",
      "Most grip, but slides let go late and end abruptly",
    ]
    case .weight: [
      "Standard: heavy and settled over bumps",
      "Lighter and quicker to turn, a bit more bounce",
      "Lively and quick to turn, restless over bumps",
      "Darts into corners, unsettled in the air and on bumps",
    ]
    }
    return effects[min(Component.maxLevel, max(0, level))]
  }
}

/// 0 is whole and 1 is worst. A damaged car is slower, but always drives.
public struct CarDamage: Codable, Hashable, Sendable {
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

public struct CarSetup: Codable, Hashable, Sendable {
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
    // The Yaris is a rally car from the start, so its parts have less to give.
    let gain = { (component: Component, share: Double) in 1 + share * (car == .yaris ? 0.6 : 1) * level(component) }

    spec.peakDrive *= gain(.pistons, 0.08)
    spec.power *= gain(.pistons, 0.06)
    spec.engineBraking += 100 * level(.pistons)
    spec.balance += 0.008 * level(.pistons)
    spec.mass += 6 * level(.pistons)
    spec.curve.high += 0.11 * level(.camshaft)
    spec.curve.middle += 0.03 * level(.camshaft)
    spec.curve.low -= 0.05 * level(.camshaft)
    if car.hasTurbo {
      spec.power *= gain(.turbo, 0.12)
      spec.peakDrive *= gain(.turbo, 0.04)
      spec.turboShare += 0.04 * level(.turbo)
      spec.lag += 0.17 * level(.turbo)
    } else {
      spec.power *= gain(.turbo, 0.05)
      spec.curve.middle += 0.09 * level(.turbo)
      spec.curve.low -= 0.05 * level(.turbo)
    }
    spec.power *= gain(.exhaust, 0.04)
    spec.lag *= 1 - 0.07 * level(.exhaust)
    spec.curve.low -= 0.02 * level(.exhaust)
    spec.mass -= 6 * level(.exhaust)
    spec.throttleCurve -= 0.13 * level(.engineComputer)
    spec.lag *= 1 - 0.2 * level(.engineComputer)
    spec.curve.low += 0.06 * level(.engineComputer)

    if self[.gearbox] > 0 {
      spec.gearSpeeds = spec.gearSpeeds.map { $0 * (1 - 0.03 * level(.gearbox)) }
      spec.topSpeed = spec.gearSpeeds.last! * 1.03
      spec.peakDrive *= gain(.gearbox, 0.06)
    }
    spec.shiftTime *= 1 - 0.25 * level(.clutch)
    spec.shiftKick += 0.08 * level(.clutch)
    spec.traction.lock += (1 - spec.traction.lock) * 0.28 * level(.differential)
    spec.traction.bonus += 0.012 * level(.differential)
    spec.entryPush += 0.006 * level(.differential)
    spec.assists.spinGuard += 0.15 * level(.differential)
    spec.assists.catching += 0.4 * level(.differential)
    if spec.drivetrain == .front { spec.traction.tug += 0.012 * level(.differential) }

    spec.damper += (max(spec.damper, 1.55 * (spec.mass / 4 * spec.spring).squareRoot()) - spec.damper) * level(.dampers) / 3
    spec.softLanding += 0.2 * level(.dampers)
    spec.steeringRate *= gain(.dampers, 0.06)
    spec.pavedGrip += 0.025 * level(.dampers)
    spec.looseGrip -= 0.005 * level(.dampers)
    spec.brakeForce *= gain(.brakes, 0.13)
    spec.brakingBite += 0.08 * level(.brakes)
    spec.brakeSplit.front -= 0.004 * level(.brakes)
    spec.brakeSplit.rear += 0.004 * level(.brakes)
    spec.grip *= gain(.tyres, 0.045)
    spec.tyreEdge += 0.02 * level(.tyres)
    let lightness = 1 - 0.04 * level(.weight)
    spec.mass *= lightness
    spec.yawInertia *= 1 - 0.06 * level(.weight)
    spec.pitchInertia *= lightness
    spec.rollInertia *= lightness
    spec.damper *= 1 - 0.06 * level(.weight)
    spec.airCalm -= 0.2 * level(.weight)
    spec.softLanding -= 0.08 * level(.weight)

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
    spec.isRealistic = true
    spec.pitching = 0.95
    (spec.assists.handbrakeKick, spec.assists.driftPull, spec.assists.driftSteer, spec.assists.driftScrub) = (1.5, 0, 0.8, 0)
    (spec.assists.counter, spec.assists.spinGuard, spec.assists.catching) = (0.5, 0.6, 1.5)
    spec.restLoad = spec.mass * GRAVITY / 4
    spec.downforce = switch self {
    case .golf, .volvo, .escort: 0.2
    case .delta: 0.5
    case .impreza: 0.7
    case .quattro: 1.7
    case .yaris: 2.6
    }
    if self == .yaris {
      (spec.traction, spec.holding, spec.holdsWithThrottle) = (Traction(spending: 0.5, most: 1, lock: 0.8), 8, true)
      return spec
    }
    spec.traction = Traction(spending: 0.5, most: 1, lock: 0.45)
    spec.biteFade = 0.5
    spec.holding = 8
    spec.holdsWithThrottle = true
    switch self {
    case .golf:
      spec.drivetrain = .front
      spec.setSize(mass: 1090, wheelbase: 2.475, halfTrack: 0.715, balance: 0.24, wheelRadius: 0.305)
      (spec.power, spec.peakDrive, spec.engineBraking) = (94000, 5200, 2600)
      spec.curve = PowerCurve(low: 0.72, middle: 0.92, high: 1)
      spec.gearSpeeds = [13, 21, 29, 37, 47]
      (spec.shiftTime, spec.idleRpm, spec.maxRpm) = (0.3, 1900, 8000)
      (spec.brakeForce, spec.brakingBite) = (10500, 0.24)
      (spec.driveSplit, spec.brakeSplit) = ((0.5, 0), (0.31, 0.19))
      (spec.spring, spec.damper) = (36000, 3500)
      (spec.grip, spec.rearGrip) = (0.82, 1)
      spec.traction.spending = 0.8
    case .volvo:
      spec.drivetrain = .rear
      spec.setSize(mass: 1400, wheelbase: 2.65, halfTrack: 0.72, balance: 0.07, wheelRadius: 0.315)
      (spec.power, spec.peakDrive, spec.engineBraking) = (160000, 7600, 2600)
      spec.curve = PowerCurve(low: 0.94, middle: 1, high: 0.9)
      (spec.turboShare, spec.lag) = (0.35, 0.8)
      spec.gearSpeeds = [15, 25, 35, 45, 54]
      (spec.shiftTime, spec.idleRpm, spec.maxRpm) = (0.26, 1500, 6800)
      (spec.brakeForce, spec.brakingBite) = (13500, 0.26)
      (spec.driveSplit, spec.brakeSplit) = ((0, 0.5), (0.31, 0.19))
      (spec.spring, spec.damper) = (42000, 4100)
      (spec.grip, spec.rearGrip, spec.steeringRate) = (0.86, 1, 0.85)
      (spec.assists.counter, spec.assists.catching) = (0.58, 2)
      spec.traction.spending = 0.65
    case .escort:
      spec.drivetrain = .rear
      spec.setSize(mass: 1080, wheelbase: 2.4, halfTrack: 0.7, balance: 0.04, wheelRadius: 0.305)
      (spec.power, spec.peakDrive, spec.engineBraking) = (135000, 6600, 2700)
      spec.curve = PowerCurve(low: 0.74, middle: 0.9, high: 1.06)
      spec.gearSpeeds = [14, 23, 32, 41, 50]
      (spec.shiftTime, spec.idleRpm, spec.maxRpm) = (0.2, 2000, 9000)
      (spec.brakeForce, spec.brakingBite) = (11000, 0.27)
      (spec.driveSplit, spec.brakeSplit) = ((0, 0.5), (0.31, 0.19))
      (spec.spring, spec.damper) = (36000, 3700)
      (spec.grip, spec.rearGrip, spec.steeringRate) = (0.86, 0.97, 1.15)
      spec.traction.spending = 0.8
    case .delta:
      spec.setSize(mass: 1270, wheelbase: 2.48, halfTrack: 0.725, balance: 0.14, wheelRadius: 0.31)
      (spec.power, spec.peakDrive, spec.engineBraking) = (175000, 8300, 1800)
      spec.curve = PowerCurve(low: 0.8, middle: 1, high: 0.96)
      (spec.turboShare, spec.lag) = (0.45, 0.9)
      spec.gearSpeeds = [14, 23, 32, 41, 52]
      (spec.shiftTime, spec.idleRpm, spec.maxRpm) = (0.17, 1800, 7600)
      (spec.brakeForce, spec.brakingBite) = (14000, 0.3)
      (spec.driveSplit, spec.brakeSplit) = ((0.29, 0.21), (0.325, 0.175))
      (spec.spring, spec.damper) = (42000, 4400)
      (spec.grip, spec.rearGrip, spec.steeringRate) = (0.87, 0.955, 1.1)
    case .impreza:
      spec.setSize(mass: 1300, wheelbase: 2.52, halfTrack: 0.735, balance: 0.12, wheelRadius: 0.32)
      (spec.power, spec.peakDrive, spec.engineBraking) = (190000, 8700, 1800)
      spec.curve = PowerCurve(low: 0.84, middle: 1, high: 0.98)
      (spec.turboShare, spec.lag) = (0.4, 0.7)
      spec.gearSpeeds = [14.5, 24, 33, 43, 54]
      (spec.shiftTime, spec.idleRpm, spec.maxRpm) = (0.14, 1900, 7800)
      (spec.brakeForce, spec.brakingBite) = (14800, 0.32)
      (spec.driveSplit, spec.brakeSplit) = ((0.19, 0.31), (0.325, 0.175))
      (spec.spring, spec.damper) = (43000, 4700)
      (spec.grip, spec.rearGrip) = (0.875, 1.01)
    case .quattro:
      spec.setSize(mass: 1090, wheelbase: 2.22, halfTrack: 0.76, balance: 0.2, wheelRadius: 0.32)
      (spec.power, spec.peakDrive, spec.engineBraking) = (250000, 10600, 2000)
      spec.curve = PowerCurve(low: 0.74, middle: 0.98, high: 1.02)
      (spec.turboShare, spec.lag) = (0.5, 1)
      spec.gearSpeeds = [14.5, 24, 33.5, 44, 56]
      (spec.shiftTime, spec.idleRpm, spec.maxRpm) = (0.12, 1900, 8200)
      (spec.brakeForce, spec.brakingBite) = (13800, 0.33)
      (spec.driveSplit, spec.brakeSplit) = ((0.25, 0.25), (0.325, 0.175))
      (spec.spring, spec.damper) = (44000, 4700)
      (spec.grip, spec.rearGrip, spec.steeringRate) = (0.93, 0.96, 1)
      (spec.entryPush, spec.traction.lock) = (0.11, 0.7)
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
    restLoad = mass * GRAVITY / 4
  }
}
