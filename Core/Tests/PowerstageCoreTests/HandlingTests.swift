import XCTest
@testable import PowerstageCore

private let frame = 1.0 / 60

private let straight = Road(RoadPlan(
  bends: [[0.001, 5000, 3000]], jumps: [], chicanes: [], widths: [], rails: (valley: 0, hillside: 0),
  relief: Relief(climb: 0, bank: 0, cornerCut: 0, rolling: 0, hills: 0, dunes: 0, hillside: 0)))

/// A flat field without edges: a straight road that moves along with the car.
private struct Field {
  let vehicle: Vehicle

  init(_ spec: CarSpec, _ surface: StageId, speed: Double) {
    vehicle = Vehicle(road: straight, stage: surface.definition, spec: spec)
    vehicle.placeOnRoad(20)
    for _ in 0..<60 { vehicle.update(frame, Controls(), []) }
    vehicle.placeOnRoad(20)
    vehicle.state.velocityZ = speed
    vehicle.state.gear = 1 + (spec.gearSpeeds.dropLast().firstIndex { $0 * 0.95 > speed } ?? spec.gearSpeeds.count - 1)
    vehicle.state.rpm = spec.maxRpm * min(1, speed / spec.gearSpeeds[vehicle.state.gear - 1])
    if speed > 0 { vehicle.state.boost = 0 }
  }

  func drive(_ controls: Controls, seconds: Double, _ watch: (VehicleState) -> Void = { _ in }) {
    for _ in 0..<Int((seconds * 60).rounded()) {
      vehicle.update(frame, controls, [])
      let row = straight.locate(vehicle.state.x, vehicle.state.z).row
      vehicle.state.x = row.x
      if row.arc > 1500 { vehicle.state.z -= 1000 }
      watch(vehicle.state)
    }
  }

  /// A driver who sees the car as it was 0.2 s ago and steers against the slide. Returns the worst angle, nil if the car spins.
  func catchSlide() -> Double? {
    var seen: [(slide: Double, yawRate: Double)] = []
    var worst = 0.0
    for step in 0..<240 {
      seen.append((slide(vehicle.state), vehicle.state.yawRate))
      let (slide, yawRate) = step < 12 ? (0, 0) : seen[step - 12]
      let steer = max(-1, min(1, slide * 0.8 - yawRate * 0.2))
      drive(Controls(throttle: 0.3, steer: step < 12 ? 0.6 : steer), seconds: frame)
      worst = max(worst, abs(PowerstageCoreTests.slide(vehicle.state)))
      if worst > 1.3 { return nil }
    }
    return abs(slide(vehicle.state)) < 0.12 && abs(vehicle.state.yawRate) < 0.35 ? worst : nil
  }
}

private func slide(_ state: VehicleState) -> Double {
  hypot(state.velocityX, state.velocityZ) < 2 ? 0 : atan2(state.lateralSpeed, state.forwardSpeed)
}

private let manoeuvres: [(name: String, controls: Controls)] = [
  ("gas", Controls(throttle: 1, steer: 0.6)),
  ("lift", Controls(steer: 0.6)),
  ("brake", Controls(brake: 0.5, steer: 0.6)),
  ("brake .5 gas .5", Controls(throttle: 0.5, brake: 0.5, steer: 0.6)),
  ("brake .5 gas 1", Controls(throttle: 1, brake: 0.5, steer: 0.6)),
  ("handbrake", Controls(steer: 0.6, handbrake: 1)),
]

final class HandlingTests: XCTestCase {
  func testMeasureHandling() throws {
    guard ProcessInfo.processInfo.environment["POWERSTAGE_HANDLING"] != nil else { throw XCTSkip("Opt-in") }
    let degrees = 180 / Double.pi
    for car in CarId.allCases {
      for surface in SURFACES {
        for speed in [60.0, 100] {
          for (name, controls) in manoeuvres {
            let field = Field(CarSetup(car).spec(), surface, speed: speed / 3.6)
            field.drive(Controls(throttle: 0.5, steer: 0.6), seconds: 0.4)
            var (yaw, angle) = (0.0, 0.0)
            field.drive(controls, seconds: name == "handbrake" ? 0.4 : 1) { yaw = max(yaw, $0.yawRate); angle = max(angle, abs(slide($0))) }
            let atRelease = field
            let turned = atRelease.vehicle.state
            let after = Field(CarSetup(car).spec(), surface, speed: speed / 3.6)
            after.vehicle.state = turned
            let caught = after.catchSlide()
            field.drive(name == "handbrake" ? Controls(throttle: 0.5, steer: 0.6) : controls, seconds: 1) { yaw = max(yaw, $0.yawRate); angle = max(angle, abs(slide($0))) }
            let speedNow = hypot(field.vehicle.state.velocityX, field.vehicle.state.velocityZ) * 3.6
            print(String(format: "H %@ %@ %.0f | %@ | rel %.0f max %.0f yaw %.2f end %.2f v %.0f | %@", car.rawValue, surface.rawValue, speed, name, abs(slide(turned)) * degrees, angle * degrees, yaw, field.vehicle.state.yawRate, speedNow, caught.map { String(format: "ok %.0f", $0 * degrees) } ?? "SPIN"))
          }
        }
      }
    }
  }

  private func angle(_ car: CarId, _ surface: StageId, _ speed: Double, _ controls: Controls) -> (slide: Double, yawRate: Double, speed: Double, boost: Double) {
    let field = Field(CarSetup(car).spec(), surface, speed: speed / 3.6)
    field.drive(Controls(throttle: 0.5, steer: 0.6), seconds: 0.4)
    field.drive(controls, seconds: 1)
    let state = field.vehicle.state
    return (abs(slide(state)) * 180 / .pi, state.yawRate, hypot(state.velocityX, state.velocityZ) * 3.6, state.boost)
  }

  func testNoSlideHoldsBetterThanTheTyres() {
    for car in CarId.allCases {
      let spec = CarSetup(car).spec()
      for surface in StageId.allCases {
        let pressing = 1.18 + spec.downforce * 25 * 25 / (spec.mass * GRAVITY)
        let limit = surface.definition.hold.road * spec.grip * pressing
        for (_, controls) in manoeuvres {
          let field = Field(spec, surface, speed: 70 / 3.6)
          var before = field.vehicle.state
          field.drive(controls, seconds: 2) { state in
            let change = hypot(state.velocityX - before.velocityX, state.velocityZ - before.velocityZ) / frame / GRAVITY
            XCTAssertLessThan(change, limit, "\(car) \(surface)")
            before = state
          }
        }
      }
    }
  }

  func testFrontWheelDriveRotatesOnBrakeAndGas() {
    let gas = angle(.golf, .snow, 60, Controls(throttle: 1, steer: 0.6))
    let lift = angle(.golf, .snow, 60, Controls(steer: 0.6))
    let brake = angle(.golf, .snow, 60, Controls(brake: 0.5, steer: 0.6))
    let both = angle(.golf, .snow, 60, Controls(throttle: 0.5, brake: 0.5, steer: 0.6))
    XCTAssertLessThan(gas.slide, 8, "pushes wide on power")
    XCTAssertGreaterThan(lift.yawRate / lift.speed, gas.yawRate / gas.speed * 1.15, "tightens its line off the throttle")
    XCTAssertGreaterThan(both.slide, brake.slide + 8, "left-foot braking brings the rear round")
  }

  func testRearWheelDriveIsCalmOnBrakeAndGas() {
    for (car, least) in [(CarId.volvo, 0.16), (.escort, 0.28)] {
      let field = Field(CarSetup(car).spec(), .snow, speed: 60 / 3.6)
      field.drive(Controls(throttle: 0.5, steer: 0.6), seconds: 0.4)
      field.drive(Controls(throttle: 0.5, brake: 0.5, steer: 0.6), seconds: 1)
      XCTAssertLessThan(abs(slide(field.vehicle.state)), 0.1, "\(car)")
      var most = 0.0
      field.drive(Controls(throttle: 1, steer: 0.6), seconds: 1.5) { most = max(most, abs(slide($0))) }
      XCTAssertGreaterThan(most, least, "\(car) comes round when the brake is released")
    }
    XCTAssertGreaterThan(angle(.escort, .snow, 60, Controls(throttle: 1, steer: 0.6)).slide, angle(.volvo, .snow, 60, Controls(throttle: 1, steer: 0.6)).slide)
  }

  func testFourWheelDriveKeepsItsBoostOnTheBrakes() {
    for car in [CarId.delta, .impreza] {
      let brake = angle(car, .snow, 100, Controls(brake: 0.5, steer: 0.6))
      let both = angle(car, .snow, 100, Controls(throttle: 1, brake: 0.5, steer: 0.6))
      XCTAssertLessThan(both.slide, 30, "\(car)")
      XCTAssertGreaterThan(both.boost, 0.9, "\(car)")
      XCTAssertLessThan(brake.boost, 0.1, "\(car)")
    }
  }

  func testGasWithTheBrakeCostsBrakingAndBlendsIn() {
    for car in CarId.allCases {
      for speed in [60.0, 100] {
        let angles = (0...10).map { angle(car, .snow, speed, Controls(throttle: Double($0) / 10, brake: 0.5, steer: 0.6)) }
        if car != .golf { XCTAssertGreaterThan(angles[5].speed, angles[0].speed + 0.9, "\(car)") }
        for step in 1...10 { XCTAssertLessThan(abs(angles[step].slide - angles[step - 1].slide), 15, "\(car) \(speed) at \(step)") }
      }
    }
  }

  func testEverySlideCanBeCaught() {
    let isWhole = ProcessInfo.processInfo.environment["POWERSTAGE_PACE"] != nil
    let everything = Dictionary(uniqueKeysWithValues: Component.allCases.map { ($0, Component.maxLevel) })
    let fittings = [[:], everything] + (isWhole ? Component.allCases.map { [$0: Component.maxLevel] } : [])
    for (car, levels) in CarId.allCases.flatMap({ car in fittings.map { (car, $0) } }) {
      for surface in SURFACES {
        for speed in [60.0, 100] {
          for (name, controls) in manoeuvres {
            let field = Field(CarSetup(car, levels: levels).spec(), surface, speed: speed / 3.6)
            field.drive(Controls(throttle: 0.5, steer: 0.6), seconds: 0.4)
            field.drive(controls, seconds: name == "handbrake" ? 0.4 : 1)
            XCTAssertNotNil(field.catchSlide(), "\(car) \(levels) \(surface) \(speed) \(name)")
          }
        }
      }
    }
  }

  func testLaunchFromTheBrakes() {
    for car in CarId.allCases {
      let field = Field(CarSetup(car).spec(), .tarmac, speed: 0)
      let from = field.vehicle.state.z
      field.drive(Controls(throttle: 1, brake: 1), seconds: 2)
      XCTAssertEqual(field.vehicle.state.z, from, accuracy: 0.6, "\(car)")
      XCTAssertGreaterThan(field.vehicle.state.boost, 0.9, "\(car)")
      XCTAssertGreaterThan(field.vehicle.state.rpm, field.vehicle.spec.maxRpm * 0.55, "\(car)")
      field.drive(Controls(throttle: 1), seconds: 2)
      XCTAssertGreaterThan(field.vehicle.state.forwardSpeed, 7, "\(car)")
    }
  }

  /// Every level of all cars takes minutes in a debug build, so that is opt-in and the best parts of the Golf stand for them.
  func testPartsHelpButCostSomething() {
    let isWhole = ProcessInfo.processInfo.environment["POWERSTAGE_PACE"] != nil
    for car in isWhole ? CarId.allCases : [.golf] {
      let stock = timeStages(CarSetup(car))
      let figures = CarFigures(CarSetup(car).spec())
      var withDrawback = 0
      for component in Component.allCases {
        for level in (isWhole ? 1 : Component.maxLevel)...Component.maxLevel {
          let gains = zip(stock, timeStages(CarSetup(car, levels: [component: level]))).map { $0 - $1 }
          XCTAssertGreaterThan(gains.reduce(0, +), -0.8, "\(car) \(component) \(level)")
          XCTAssertGreaterThan(gains.max()!, 0, "\(car) \(component) \(level)")
          let changed = CarFigures(CarSetup(car, levels: [component: level]).spec())
          if level == Component.maxLevel, CarFigures.Kind.allCases.contains(where: { changed.share($0) < figures.share($0) - 0.01 }) { withDrawback += 1 }
        }
      }
      XCTAssertGreaterThanOrEqual(withDrawback, 4, "\(car)")
    }
  }

  func testEffectsFitTheMenu() {
    for car in CarId.allCases {
      for component in Component.allCases {
        let lines = (0...Component.maxLevel).map { component.effect(for: car, level: $0) }
        XCTAssertEqual(Set(lines).count, lines.count)
        XCTAssertTrue(lines[0].hasPrefix("Standard: "))
        XCTAssertLessThanOrEqual(lines.map(\.count).max()!, 60, "\(car) \(component)")
      }
    }
  }

  func testDamageSlowsTheCarGently() {
    let whole = timeStages(CarSetup(.golf)).reduce(0, +)
    let wrecked = timeStages(CarSetup(.golf), damage: CarDamage(engine: 1, steering: 1, suspension: 1)).reduce(0, +)
    XCTAssertGreaterThan(wrecked, whole * 1.02)
    XCTAssertLessThan(wrecked, whole * 1.15)
  }

  func testRivalsKnowTheCars() {
    let yaris = timeStages(CarSetup(.yaris))
    for car in CarId.allCases {
      for (id, (time, reference)) in zip(SURFACES, zip(timeStages(CarSetup(car)), yaris)) {
        let course = Course(stage: id, length: .half)
        XCTAssertEqual(expectedSeconds(course, car) / expectedSeconds(course, .yaris), time / reference, accuracy: 0.01, "\(car) \(id)")
      }
    }
  }

  func testMeasureCharacter() throws {
    guard ProcessInfo.processInfo.environment["POWERSTAGE_PACE"] != nil else { throw XCTSkip("Opt-in") }
    for (car, component) in [CarId.golf, .escort, .impreza].flatMap({ car in Component.allCases.map { (car, $0) } }) {
      for surface in [StageId.snow, .tarmac] {
        for (name, controls) in manoeuvres where name != "brake .5 gas 1" {
          let results = (0...Component.maxLevel).map { level in
            let field = Field(CarSetup(car, levels: [component: level]).spec(), surface, speed: 60 / 3.6)
            field.drive(Controls(throttle: 0.5, steer: 0.6), seconds: 0.4)
            field.drive(controls, seconds: name == "handbrake" ? 0.4 : 1)
            let state = field.vehicle.state
            return String(format: "%.1f/%.2f/%.0f", abs(slide(state)) * 180 / .pi, state.yawRate, hypot(state.velocityX, state.velocityZ) * 3.6)
          }
          print("C", car, component, surface, name, results.joined(separator: "  "))
        }
      }
    }
  }

  /// Seconds per car and level over the three half stages, for tuning.
  func testMeasureComponents() throws {
    guard ProcessInfo.processInfo.environment["POWERSTAGE_PACE"] != nil else { throw XCTSkip("Opt-in") }
    for car in CarId.allCases {
      let stock = timeStages(CarSetup(car))
      let full = timeStages(CarSetup(car, levels: Dictionary(uniqueKeysWithValues: Component.allCases.map { ($0, 3) })))
      let text = { (times: [Double]) in times.map { String(format: "%.2f", $0) }.joined(separator: " ") + String(format: " sum %.2f", times.reduce(0, +)) }
      print("T", car, "stock", text(stock), "full", text(full))
      for component in Component.allCases {
        for level in 1...3 {
          let gains = zip(stock, timeStages(CarSetup(car, levels: [component: level]))).map { $0 - $1 }
          print("T", car, component, level, text(gains))
        }
      }
    }
  }
}

/// One stage of each surface, which the pace of the cars is measured on.
private let SURFACES: [StageId] = [.snow, .sand, .tarmac]
private let halves = SURFACES.map { Road(Course(stage: $0, length: .half).road) }

/// The test driver knows the grip and the brakes of the car, and takes corners as fast as all of them can.
private func timeStages(_ setup: CarSetup, damage: CarDamage = CarDamage()) -> [Double] {
  zip(SURFACES, halves).map { id, road in
    let spec = setup.spec(damage: damage)
    let surface = id.definition.hold.road * (id.definition.isPaved ? spec.pavedGrip : spec.looseGrip)
    var pace = DriverPace()
    pace.cornering = 8 * surface * spec.grip
    pace.braking = 0.45 * min(spec.brakeForce / spec.mass, GRAVITY * surface * spec.grip * spec.brakeUse)
    pace.top = 60
    return timeStage(road, id, spec, pace).seconds
  }
}

func timeStage(_ road: Road, _ surface: StageId, _ spec: CarSpec, _ pace: DriverPace) -> (seconds: Double, framesOff: Int, worstSlide: Double) {
  let vehicle = Vehicle(road: road, stage: surface.definition, spec: spec)
  var (frames, off, worst) = (0, 0, 0.0)
  while frames < 30000 {
    vehicle.update(frame, driveAlongRoad(road, vehicle.state, pace: pace), [])
    frames += 1
    let row = road.locate(vehicle.state.x, vehicle.state.z).row
    if abs(vehicle.state.offset) > row.halfWidth + 0.9 { off += 1 }
    worst = max(worst, abs(slide(vehicle.state)))
    if row.arc >= road.finishArc { break }
  }
  return (Double(frames) / 60, off, worst)
}
