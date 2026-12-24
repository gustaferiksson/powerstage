import Foundation

public struct Rival: Sendable {
  public let name: String
  /// Seconds for every second of the fastest rival.
  let strength: Double
  let best: StageId
}

public let RIVALS = [
  Rival(name: "Aksel Nordvik", strength: 1, best: .snow),
  Rival(name: "Lucia Ferrante", strength: 1.008, best: .tarmac),
  Rival(name: "Idris Benhalim", strength: 1.017, best: .sand),
  Rival(name: "Tereza Volkova", strength: 1.027, best: .snow),
  Rival(name: "Rhys Cadwell", strength: 1.037, best: .tarmac),
  Rival(name: "Kenji Morioka", strength: 1.048, best: .sand),
  Rival(name: "Odette Marchal", strength: 1.06, best: .tarmac),
]

private let VARIATION = 0.012
private let BEST_SURFACE = 0.006

/// What the autopilot of the browser takes in a standard Yaris.
private let AUTOPILOT_SECONDS: [Course: Double] = [
  Course(stage: .snow, length: .full): 233.75, Course(stage: .snow, length: .half): 120.47,
  Course(stage: .sand, length: .full): 233.4, Course(stage: .sand, length: .half): 130.43,
  Course(stage: .tarmac, length: .full): 187.88, Course(stage: .tarmac, length: .half): 94.95,
]

/// A good player takes 3:08 where the autopilot takes 233.75 s. Measured on full snow only.
private let PLAYER_PACE = 0.805

/// Seconds of a standard car for every second of a standard Yaris, from the test driver.
private let CAR_PACE: [CarId: [StageId: Double]] = [
  .golf: [.snow: 1.09, .sand: 1.096, .tarmac: 1.139],
  .volvo: [.snow: 1.068, .sand: 1.065, .tarmac: 1.074],
  .escort: [.snow: 1.071, .sand: 1.067, .tarmac: 1.08],
  .delta: [.snow: 1.028, .sand: 1.037, .tarmac: 1.05],
  .impreza: [.snow: 1.024, .sand: 1.028, .tarmac: 1.039],
  .yaris: [.snow: 1, .sand: 1, .tarmac: 1],
]

/// How long a good drive takes in a standard car.
public func expectedSeconds(_ course: Course, _ car: CarId) -> Double { AUTOPILOT_SECONDS[course]! * PLAYER_PACE * CAR_PACE[car]![course.stage]! }

/// The same seed, rally and stage always give the same time, so a restart cannot make a rival slower.
func rivalSeconds(_ index: Int, season: Season, rally: Int, stage: Int, seed: Int32) -> Double {
  let (rival, course) = (RIVALS[index], season.rallies[rally].courses[stage])
  let random = randomFrom(Int(seed) + season.number * 7919 + rally * 613 + stage * 97 + index * 13)
  let luck = 1 + (random() + random() - 1) * VARIATION
  let home = rival.best == course.stage ? 1 - BEST_SURFACE : 1
  return expectedSeconds(course, rivalCar(index, season)) * season.rivalPace * rival.strength * luck * home
}

func rivalCar(_ index: Int, _ season: Season) -> CarId { season.cars[index % season.cars.count] }
