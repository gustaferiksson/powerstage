import Foundation

public struct Rival: Sendable {
  public let name: String
  /// Seconds for every second of the fastest rival.
  let strength: Double
  let best: Surface
}

enum Surface { case snow, sand, tarmac, gravel, hairpins }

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

extension StageId {
  /// What the autopilot of the browser takes in a standard Yaris, and the surface that decides how the cars compare.
  fileprivate var pace: (surface: Surface, full: Double, half: Double) {
    switch self {
    case .snow: (.snow, full: 233.75, half: 120.47)
    case .sand: (.sand, full: 233.4, half: 130.43)
    case .tarmac: (.tarmac, full: 187.88, half: 94.95)
    case .vargasen: (.snow, full: 187.1, half: 105.63)
    case .ouninpohja: (.gravel, full: 240.17, half: 119.9)
    case .turini: (.hairpins, full: 369.47, half: 204.27)
    }
  }
}

/// A good player takes 3:08 where the autopilot takes 233.75 s. Measured on full snow only.
private let PLAYER_PACE = 0.805
private let NIGHT_PACE = 1.04

/// Seconds of a standard car for every second of a standard Yaris, from the test driver.
private let CAR_PACE: [CarId: [Surface: Double]] = [
  .golf: [.snow: 1.09, .sand: 1.096, .tarmac: 1.139, .gravel: 1.15, .hairpins: 1.077],
  .volvo: [.snow: 1.068, .sand: 1.065, .tarmac: 1.074, .gravel: 1.092, .hairpins: 1.047],
  .escort: [.snow: 1.071, .sand: 1.067, .tarmac: 1.08, .gravel: 1.101, .hairpins: 1.052],
  .delta: [.snow: 1.028, .sand: 1.037, .tarmac: 1.05, .gravel: 1.051, .hairpins: 1.036],
  .impreza: [.snow: 1.024, .sand: 1.028, .tarmac: 1.039, .gravel: 1.037, .hairpins: 1.03],
  .yaris: [.snow: 1, .sand: 1, .tarmac: 1, .gravel: 1, .hairpins: 1],
]

/// How long a good drive takes in a standard car. A road without a known time needs that of the test drive.
public func expectedSeconds(_ course: Course, _ car: CarId, drive: Double? = nil) -> Double {
  let pace = course.stage.pace
  return (drive ?? (course.length == .full ? pace.full : pace.half)) * PLAYER_PACE * CAR_PACE[car]![pace.surface]! * (course.isNight ? NIGHT_PACE : 1)
}

public enum Medal: String, Sendable {
  case gold, silver, bronze

  init?(level: Int) {
    guard (1...3).contains(level) else { return nil }
    self = [.bronze, .silver, .gold][level - 1]
  }

  public var level: Int { self == .gold ? 3 : self == .silver ? 2 : 1 }
  /// The slowest time that earns it, in shares of a good drive.
  public var share: Double { self == .gold ? 0.98 : self == .silver ? 1.04 : 1.12 }
}

/// For a time outside the career, against a good drive in the same car as standard.
public func medal(_ seconds: Double, _ course: Course, _ car: CarId, drive: Double? = nil) -> Medal? {
  let share = seconds / expectedSeconds(course, car, drive: drive)
  return [.gold, .silver, .bronze].first { share <= $0.share }
}

/// The same seed, rally and stage always give the same time, so a restart cannot make a rival slower.
func rivalSeconds(_ index: Int, season: Season, rally: Int, stage: Int, seed: Int32) -> Double {
  let (rival, course) = (RIVALS[index], season.rallies[rally].courses[stage])
  let random = randomFrom(Int(seed) + season.number * 7919 + rally * 613 + stage * 97 + index * 13)
  let luck = 1 + (random() + random() - 1) * VARIATION
  let surface = course.stage.pace.surface == .hairpins ? .tarmac : course.stage.pace.surface
  let home = rival.best == surface ? 1 - BEST_SURFACE : 1
  return expectedSeconds(course, rivalCar(index, season)) * season.rivalPace * rival.strength * luck * home
}

func rivalCar(_ index: Int, _ season: Season) -> CarId { season.cars[index % season.cars.count] }
