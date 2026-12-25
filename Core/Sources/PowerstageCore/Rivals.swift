import Foundation

public struct Rival: Sendable {
  public let name: String
  /// Seconds for every second of the fastest rival.
  let strength: Double
  let best: Surface
}

enum Surface { case snow, sand, tarmac, gravel, hairpins, frost, pasture }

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
  /// What the test drive takes in a standard Yaris, and the surface that decides how the cars compare.
  fileprivate var pace: (surface: Surface, full: Double, half: Double) {
    switch self {
    case .snow: (.snow, full: 234.77, half: 120.98)
    case .sand: (.sand, full: 235.87, half: 131.67)
    case .tarmac: (.tarmac, full: 188.07, half: 95.02)
    case .vargasen: (.snow, full: 187.43, half: 105.9)
    case .ouninpohja: (.gravel, full: 240.07, half: 119.9)
    case .turini: (.hairpins, full: 370.07, half: 204.65)
    case .frost: (.frost, full: 183.6, half: 87.68)
    case .pasture: (.pasture, full: 169.02, half: 84.42)
    }
  }
}

/// Seconds of a good player for every second of the test drive. Estimated from what the fastest possible drive has gained since the last time a player was measured.
private let PLAYER_PACE: [Surface: Double] = [.snow: 0.844, .sand: 0.832, .gravel: 0.822, .tarmac: 0.72, .hairpins: 0.777, .frost: 0.801, .pasture: 0.791]
private let NIGHT_PACE = 1.04

/// Seconds of a standard car for every second of a standard Yaris, from the test driver.
private let CAR_PACE: [CarId: [Surface: Double]] = [
  .golf: [.snow: 1.219, .sand: 1.217, .tarmac: 1.282, .gravel: 1.262, .hairpins: 1.261, .frost: 1.232, .pasture: 1.251],
  .volvo: [.snow: 1.183, .sand: 1.172, .tarmac: 1.188, .gravel: 1.174, .hairpins: 1.178, .frost: 1.175, .pasture: 1.174],
  .escort: [.snow: 1.188, .sand: 1.175, .tarmac: 1.186, .gravel: 1.183, .hairpins: 1.177, .frost: 1.171, .pasture: 1.175],
  .delta: [.snow: 1.129, .sand: 1.133, .tarmac: 1.146, .gravel: 1.141, .hairpins: 1.142, .frost: 1.136, .pasture: 1.141],
  .impreza: [.snow: 1.114, .sand: 1.119, .tarmac: 1.127, .gravel: 1.125, .hairpins: 1.125, .frost: 1.124, .pasture: 1.126],
  .quattro: [.snow: 1.067, .sand: 1.067, .tarmac: 1.056, .gravel: 1.06, .hairpins: 1.064, .frost: 1.06, .pasture: 1.062],
  .yaris: [.snow: 1, .sand: 1, .tarmac: 1, .gravel: 1, .hairpins: 1, .frost: 1, .pasture: 1],
]

/// How long a good drive takes in a standard car. A road without a known time needs that of the test drive.
public func expectedSeconds(_ course: Course, _ car: CarId, drive: Double? = nil) -> Double {
  let pace = course.stage.pace
  return (drive ?? (course.length == .full ? pace.full : pace.half)) * PLAYER_PACE[pace.surface]! * CAR_PACE[car]![pace.surface]! * (course.isNight ? NIGHT_PACE : 1)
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
  let surface = course.stage.pace.surface
  let home = rival.best == ([.hairpins: .tarmac, .frost: .snow][surface] ?? surface) ? 1 - BEST_SURFACE : 1
  return expectedSeconds(course, rivalCar(index, season)) * season.rivalPace(in: rally) * rival.strength * luck * home
}

func rivalCar(_ index: Int, _ season: Season) -> CarId { season.cars[index % season.cars.count] }
