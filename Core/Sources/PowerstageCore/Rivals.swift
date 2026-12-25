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
    case .snow: (.snow, full: 241.5, half: 125.42)
    case .sand: (.sand, full: 240.68, half: 134.62)
    case .tarmac: (.tarmac, full: 189.02, half: 95.45)
    case .vargasen: (.snow, full: 192.1, half: 108.38)
    case .ouninpohja: (.gravel, full: 241.9, half: 120.6)
    case .turini: (.hairpins, full: 372.83, half: 206.43)
    case .frost: (.frost, full: 185.53, half: 88.85)
    case .pasture: (.pasture, full: 170.83, half: 85.18)
    }
  }
}

/// Seconds of a good player for every second of the test drive. Estimated from how much longer the fastest possible drive takes than before the realistic handling.
private let PLAYER_PACE: [Surface: Double] = [.snow: 0.906, .sand: 0.93, .gravel: 0.915, .tarmac: 0.825, .hairpins: 0.86, .frost: 0.906, .pasture: 0.915]
private let NIGHT_PACE = 1.04

/// Seconds of a standard car for every second of a standard Yaris, from the test driver.
private let CAR_PACE: [CarId: [Surface: Double]] = [
  .golf: [.snow: 1.188, .sand: 1.182, .tarmac: 1.236, .gravel: 1.229, .hairpins: 1.245, .frost: 1.177, .pasture: 1.186],
  .volvo: [.snow: 1.167, .sand: 1.157, .tarmac: 1.146, .gravel: 1.16, .hairpins: 1.168, .frost: 1.14, .pasture: 1.147],
  .escort: [.snow: 1.172, .sand: 1.16, .tarmac: 1.151, .gravel: 1.17, .hairpins: 1.175, .frost: 1.139, .pasture: 1.156],
  .delta: [.snow: 1.11, .sand: 1.104, .tarmac: 1.114, .gravel: 1.113, .hairpins: 1.127, .frost: 1.099, .pasture: 1.105],
  .impreza: [.snow: 1.096, .sand: 1.093, .tarmac: 1.101, .gravel: 1.097, .hairpins: 1.112, .frost: 1.085, .pasture: 1.092],
  .quattro: [.snow: 1.066, .sand: 1.059, .tarmac: 1.053, .gravel: 1.045, .hairpins: 1.063, .frost: 1.05, .pasture: 1.054],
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
