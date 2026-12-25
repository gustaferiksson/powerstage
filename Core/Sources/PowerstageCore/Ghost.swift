import Foundation

private let RATE = 12.0
private let STEPS_PER_UNIT = 250.0
private let FIELDS: [WritableKeyPath<CarPose, Double>] = [\.x, \.y, \.z, \.yaw, \.pitch, \.roll, \.steerAngle]

public struct CarPose: Equatable, Sendable {
  public var x = 0.0, y = 0.0, z = 0.0, yaw = 0.0, pitch = 0.0, roll = 0.0, steerAngle = 0.0

  init() {}

  init(_ state: VehicleState) {
    (x, y, z, yaw, pitch, roll, steerAngle) = (state.x, state.y, state.z, state.yaw, state.pitch, state.roll, state.steerAngle)
  }

  func blended(with other: CarPose, _ share: Double) -> CarPose {
    var pose = self
    for field in FIELDS { pose[keyPath: field] += (other[keyPath: field] - self[keyPath: field]) * share }
    pose.yaw = yaw + atan2(sin(other.yaw - yaw), cos(other.yaw - yaw)) * share
    return pose
  }
}

struct Recorder {
  private(set) var trail: [CarPose]
  private var last: (time: Double, pose: CarPose)

  init(_ start: VehicleState) {
    let first = CarPose(start)
    (trail, last) = ([first], (0, first))
  }

  mutating func record(_ time: Double, _ state: VehicleState) {
    let pose = CarPose(state)
    while Double(trail.count) / RATE <= time {
      let due = Double(trail.count) / RATE
      trail.append(last.pose.blended(with: pose, (due - last.time) / (time - last.time)))
    }
    last = (time, pose)
  }
}

func encodeTrail(_ trail: [CarPose]) -> String {
  var before = FIELDS.map { _ in 0 }
  let steps = trail.flatMap { pose -> [Int] in
    let row = FIELDS.map { Int(jsRound(pose[keyPath: $0] * STEPS_PER_UNIT)) }
    defer { before = row }
    return zip(row, before).map { $0 - $1 }
  }
  return steps.map(String.init).joined(separator: ",")
}

func decodeTrail(_ stored: String, seconds: Double) -> [CarPose] {
  let parts = stored.split(separator: ",", omittingEmptySubsequences: false)
  let steps = parts.compactMap { Int32($0) }
  let isWhole = steps.count == parts.count && steps.count % FIELDS.count == 0
  if !isWhole || abs(Double(steps.count / FIELDS.count) - seconds * RATE) > 2 { return [] }

  var sums = FIELDS.map { _ in 0 }
  return stride(from: 0, to: steps.count, by: FIELDS.count).map { start in
    var pose = CarPose()
    for (column, field) in FIELDS.enumerated() {
      sums[column] += Int(steps[start + column])
      pose[keyPath: field] = Double(sums[column]) / STEPS_PER_UNIT
    }
    return pose
  }
}

public struct GhostPose {
  public let pose: CarPose
  public let rolled: Double
}

public struct Ghost {
  private let trail: [CarPose]
  private let arcs: [Double]
  private let rolled: [Double]
  /// Seconds for every second of the trail.
  private let pace: Double

  init(_ trail: [CarPose], _ road: Road, pace: Double = 1) {
    var arcs: [Double] = []
    var rolled: [Double] = []
    for (index, pose) in trail.enumerated() {
      let before = trail[max(0, index - 1)]
      arcs.append(max(arcs.last ?? -.infinity, road.locate(pose.x, pose.z).row.arc))
      rolled.append((rolled.last ?? 0) + hypot(pose.x - before.x, pose.z - before.z))
    }
    (self.trail, self.arcs, self.rolled, self.pace) = (trail, arcs, rolled, pace)
  }

  public func poseAt(_ seconds: Double) -> GhostPose? {
    let time = seconds / pace
    let index = Int(floor(time * RATE))
    if index + 1 >= trail.count { return nil }
    let share = time * RATE - Double(index)
    return GhostPose(pose: trail[index].blended(with: trail[index + 1], share), rolled: rolled[index] + (rolled[index + 1] - rolled[index]) * share)
  }

  public func timeAtArc(_ arc: Double) -> Double {
    guard let index = arcs.firstIndex(where: { $0 >= arc }) else { return Double(arcs.count - 1) / RATE * pace }
    if index == 0 { return 0 }
    return (Double(index - 1) + (arc - arcs[index - 1]) / (arcs[index] - arcs[index - 1])) / RATE * pace
  }
}
