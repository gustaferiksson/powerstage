import Foundation

public let START_Z = 20.0
private let COUNTDOWN = 5.0
private let CAMERA_SETTLE = 5.0

public final class Race {
  public enum Event {
    case count(Int)
    case split(kilometre: Int, seconds: Double, best: Double?)
    case stranded
    case finished(seconds: Double, best: Double?)
  }

  public let course: Course
  public private(set) var countdown: Double
  public private(set) var time = 0.0
  public private(set) var distance = 0.0
  public private(set) var isFinished = false
  private let stage: Stage
  private let results: Results
  private let ghost: Ghost?
  private var recorder: Recorder
  private var splits: [Double] = []
  private var strandedFor = 0.0

  public init(_ course: Course, _ stage: Stage, _ results: Results, hasCountdown: Bool = true) {
    (self.course, self.stage, self.results) = (course, stage, results)
    countdown = hasCountdown ? COUNTDOWN : 0
    stage.vehicle.placeOnRoad(START_Z)
    stage.world.fill(START_Z)
    stage.chase.update(state: stage.vehicle.state, delta: CAMERA_SETTLE, origin: stage.origin, view: .chase)
    let trail = results.best(course)?.trail ?? []
    ghost = trail.isEmpty ? nil : Ghost(trail, stage.road)
    recorder = Recorder(stage.vehicle.state)
  }

  public var isWaiting: Bool { countdown > 0 }
  public var ghostPose: GhostPose? { ghost?.poseAt(time) }
  public var gap: Double? { ghost.map { time - $0.timeAtArc(row.arc) } }

  private var row: RoadRow { stage.road.locate(stage.vehicle.state.x, stage.vehicle.state.z).row }

  /// Moves the car as well as the clock.
  public func update(_ delta: Double, _ controls: Controls) -> Event? {
    let vehicle = stage.vehicle
    if isWaiting { return waitForGo(delta, controls) }
    vehicle.update(delta, controls, stage.world.treesNear(vehicle.state.z))
    return isFinished ? nil : trackProgress(delta)
  }

  private func waitForGo(_ delta: Double, _ controls: Controls) -> Event? {
    stage.vehicle.hold(delta, controls)
    let shown = ceil(countdown)
    countdown = max(0, countdown - delta)
    let left = ceil(countdown)
    return left == shown ? nil : .count(Int(left))
  }

  private func trackProgress(_ delta: Double) -> Event? {
    let (state, row) = (stage.vehicle.state, row)
    let best = results.best(course)
    time += delta
    recorder.record(time, state)
    distance = max(0, row.arc - START_Z)

    if row.arc >= stage.road.finishArc {
      isFinished = true
      if best.map({ time < $0.total }) ?? true { results.save(course, RaceResult(total: time, splits: splits, trail: recorder.trail)) }
      return .finished(seconds: time, best: best?.total)
    }
    if row.arc >= Double(splits.count + 1) * 1000 {
      splits.append(time)
      let bestSplit = best.flatMap { $0.splits.count >= splits.count ? $0.splits[splits.count - 1] : nil }
      return .split(kilometre: splits.count, seconds: time, best: bestSplit)
    }

    let isStranded = abs(state.offset) > row.halfWidth + 1.5 && abs(state.forwardSpeed) < 2
    strandedFor = isStranded ? strandedFor + delta : 0
    if strandedFor <= 2 { return nil }
    strandedFor = -6
    return .stranded
  }
}
