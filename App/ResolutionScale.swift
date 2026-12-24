import Foundation

/// Lowers the resolution of the scene when the GPU keeps the app waiting, and tries a higher one again after a calm while.
struct ResolutionScale {
  static let steps = [1.0, 0.92, 0.85, 0.78, 0.7]
  private static let shortestPatience = 3.0
  private(set) var step = 0
  /// Share of late frames over about the last quarter of a second.
  private var lateness = 0.0
  private var calmSeconds = 0.0
  /// Nil when the last change was not a raise.
  private var secondsSinceRaise: Double?
  private var patience = shortestPatience

  /// `waited` is the time spent waiting for the GPU to finish the frame before the last one. Its own time is no measure, because its clock follows the load.
  mutating func update(waited: Double, interval: Double) -> Bool {
    lateness += ((waited > interval * 0.05 ? 1 : 0) - lateness) * min(1, interval / 0.25)
    calmSeconds = lateness < 0.15 ? calmSeconds + interval : 0
    secondsSinceRaise? += interval
    let heldFor = secondsSinceRaise ?? 0
    if heldFor > 10 { patience = Self.shortestPatience }

    if lateness > 0.45, step < Self.steps.count - 1 {
      // A raise that did not hold: the next try waits longer.
      if secondsSinceRaise != nil, heldFor < 4 { patience = min(24, patience * 2) }
      secondsSinceRaise = nil
      step += 1
    } else if calmSeconds > patience, step > 0 {
      step -= 1
      secondsSinceRaise = 0
    } else {
      return false
    }
    (lateness, calmSeconds) = (0, 0)
    return true
  }
}
