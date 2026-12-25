import Foundation

public let START_Z = 20.0
private let COUNTDOWN = 5.0
private let CAMERA_SETTLE = 5.0
private let HARMLESS = (crash: 4.0, landing: 6.0)
private let HIT_PAUSE = 0.5
/// On a mountain the next leg of the road is close by. Further ahead than this at once is not driven but cut.
private let LONGEST_CUT = 50.0

public final class Race {
  public enum Event {
    case count(Int)
    case split(kilometre: Int, seconds: Double, best: Double?)
    case landed(metres: Double)
    case stranded
    case shortcut
    case finished(seconds: Double, best: Double?)
  }

  public let course: Course
  public private(set) var countdown: Double
  public private(set) var time = 0.0
  public private(set) var distance = 0.0
  public private(set) var isFinished = false
  /// What this run has done to the car. The car feels it from the next stage.
  public private(set) var damage = CarDamage()
  public let car: CarId
  private let stage: Stage
  private let results: Results?
  private let ghost: Ghost?
  public private(set) var chase: Chase?
  public private(set) var figures = RunFigures()
  private var takeoff: (x: Double, z: Double)?
  private var recorder: Recorder
  private var splits: [Double] = []
  private var strandedFor = 0.0
  private var sinceHit = 0.0
  private var furthest = START_Z

  /// Without results there is no ghost and no best time is saved, as in a career.
  public init(_ course: Course, _ stage: Stage, _ results: Results?, car: CarId = .yaris, chase: Chase? = nil, hasCountdown: Bool = true) {
    (self.course, self.stage, self.results, self.car) = (course, stage, results, car)
    countdown = hasCountdown ? COUNTDOWN : 0
    stage.vehicle.placeOnRoad(START_Z)
    stage.world.fill(START_Z)
    stage.chase.update(state: stage.vehicle.state, delta: CAMERA_SETTLE, origin: stage.origin, view: .chase)
    let trail = results?.best(course, car)?.trail ?? []
    self.chase = trail.isEmpty || chase?.rivals.isEmpty == false ? chase : nil
    ghost = self.chase?.ghost ?? (trail.isEmpty ? nil : Ghost(trail, stage.road))
    recorder = Recorder(stage.vehicle.state)
  }

  public var isWaiting: Bool { countdown > 0 }
  public var ghostPose: GhostPose? { ghost?.poseAt(time + (chase?.penalty ?? 0)) }
  public var gap: Double? { ghost.map { time + (chase?.penalty ?? 0) - $0.timeAtArc(row.arc) } }

  /// Back on the road at the same place.
  public func recover() {
    stage.vehicle.placeOnRoad(row.station)
    takeoff = nil
  }

  /// For a car that is put down elsewhere without driving there.
  public func skip(to station: Double) { furthest = max(furthest, station) }

  private var row: RoadRow { stage.road.locate(stage.vehicle.state.x, stage.vehicle.state.z).row }

  /// Moves the car as well as the clock.
  public func update(_ delta: Double, _ controls: Controls) -> Event? {
    let vehicle = stage.vehicle
    if isWaiting { return waitForGo(delta, controls) }
    let wasAirborne = vehicle.state.isAirborne
    vehicle.update(delta, controls, stage.world.treesNear(stage.road.stationNear(vehicle.state.x, vehicle.state.z)))
    let metres = isFinished ? nil : watchJump()
    if !isFinished { takeDamage(delta, isLanding: wasAirborne && !vehicle.state.isAirborne) }
    return isFinished ? nil : trackProgress(delta) ?? metres.map(Event.landed)
  }

  /// The length of a jump that has just ended.
  private func watchJump() -> Double? {
    let state = stage.vehicle.state
    figures.topSpeed = max(figures.topSpeed, state.forwardSpeed * 3.6)
    if state.isAirborne {
      takeoff = takeoff ?? (state.x, state.z)
      return nil
    }
    guard let from = takeoff else { return nil }
    takeoff = nil
    let metres = hypot(state.x - from.x, state.z - from.z)
    figures.longestJump = max(figures.longestJump, metres)
    return metres
  }

  private func waitForGo(_ delta: Double, _ controls: Controls) -> Event? {
    stage.vehicle.hold(delta, controls)
    let shown = ceil(countdown)
    countdown = max(0, countdown - delta)
    let left = ceil(countdown)
    return left == shown ? nil : .count(Int(left))
  }

  private func takeDamage(_ delta: Double, isLanding: Bool) {
    sinceHit += delta
    let force = stage.vehicle.state.impact - (isLanding ? HARMLESS.landing : HARMLESS.crash)
    if force <= 0 || sinceHit < HIT_PAUSE { return }
    sinceHit = 0
    let harm = min(0.35, force * 0.022)
    let landing = harm * (1 - stage.vehicle.spec.softLanding)
    damage = damage.adding(isLanding ? CarDamage(steering: landing * 0.3, suspension: landing) : CarDamage(engine: harm, steering: harm, suspension: harm * 0.4))
  }

  private func trackProgress(_ delta: Double) -> Event? {
    let (state, row) = (stage.vehicle.state, row)
    let best = results?.best(course, car)
    time += delta
    recorder.record(time, state)
    if stage.road.ground != nil, row.arc > furthest + LONGEST_CUT {
      stage.vehicle.placeOnRoad(furthest)
      takeoff = nil
      return .shortcut
    }
    furthest = max(furthest, row.arc)
    distance = max(0, row.arc - START_Z)
    figures.metres = distance
    chase?.update(row.arc, time, isFinished: row.arc >= stage.road.finishArc)

    if row.arc >= stage.road.finishArc {
      isFinished = true
      if best.map({ time < $0.total }) ?? true { results?.save(course, car, RaceResult(total: time, splits: splits, trail: recorder.trail)) }
      return .finished(seconds: time, best: best?.total)
    }
    if row.arc >= Double(splits.count + 1) * 1000 {
      splits.append(time)
      let bestSplit = chase.map { $0.ghost.timeAtArc(row.arc) - $0.penalty } ?? best.flatMap { $0.splits.count >= splits.count ? $0.splits[splits.count - 1] : nil }
      return .split(kilometre: splits.count, seconds: time, best: bestSplit)
    }

    let isStranded = abs(state.offset) > row.halfWidth + 1.5 && abs(state.forwardSpeed) < 2
    strandedFor = isStranded ? strandedFor + delta : 0
    if strandedFor <= 2 { return nil }
    strandedFor = -6
    return .stranded
  }
}
