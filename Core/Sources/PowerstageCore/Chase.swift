private let PLACE_EVERY = 250.0

/// The times to beat on a stage. All follow the test drive, each at its own pace, and the target gives the gap on the screen.
public struct Chase {
  public let name: String
  /// Seconds that the player starts behind.
  let penalty: Double
  let target: Double
  let rivals: [Double]
  let ghost: Ghost
  private let drive: Double
  public private(set) var place: Int?
  private var nextArc = PLACE_EVERY

  /// Rivals may be left out, and then there is no place.
  public init(_ drive: TestDrive, _ road: Road, name: String, target: Double, rivals: [Double] = [], penalty: Double = 0) {
    (self.name, self.target, self.rivals, self.penalty, self.drive) = (name, target, rivals, penalty, drive.seconds)
    ghost = Ghost(drive.trail, road, pace: target / drive.seconds)
  }

  /// Places change at marks on the road, so that they do not flicker.
  mutating func update(_ arc: Double, _ time: Double, isFinished: Bool) {
    if rivals.isEmpty || (arc < nextArc && !isFinished) { return }
    nextArc = arc + PLACE_EVERY
    let share = isFinished ? 1 : ghost.timeAtArc(arc) / target
    place = 1 + rivals.filter { $0 * share < time + penalty }.count
  }
}
