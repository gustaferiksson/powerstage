import Foundation

extension CarId: CodingKeyRepresentable {}

/// What a finished run was like. Damage is what the run added.
public struct RunFigures: Sendable {
  public internal(set) var metres = 0.0
  /// In km/h.
  public internal(set) var topSpeed = 0.0
  /// In metres.
  public internal(set) var longestJump = 0.0

  public init() {}
}

public enum Trophy: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable {
  case distance, stages, stageWins, rallyWins, titles, clean, jump, speed, nights, deals, daily, streak

  /// Bronze, silver and gold.
  public var steps: [Double] {
    switch self {
    case .distance: [25, 100, 400]
    case .stages: [5, 40, 150]
    case .stageWins: [1, 10, 40]
    case .rallyWins: [1, 5, 15]
    case .titles: [1, 2, 4]
    case .clean: [3, 25, 80]
    case .jump: [20, 35, 50]
    case .speed: [140, 165, 185]
    case .nights: [2, 12, 40]
    case .deals: [1, 8, 25]
    case .daily: [1, 10, 50]
    case .streak: [3, 7, 21]
    }
  }

  public var name: String {
    switch self {
    case .distance: "Kilometres driven"
    case .stages: "Stages finished"
    case .stageWins: "Stage wins"
    case .rallyWins: "Rally wins"
    case .titles: "Championships"
    case .clean: "Clean stages"
    case .jump: "Longest jump, metres"
    case .speed: "Top speed, km/h"
    case .nights: "Night stages"
    case .deals: "Sponsor goals met"
    case .daily: "Stages of the day"
    case .streak: "Days in a row"
    }
  }

  var isBest: Bool { self == .jump || self == .speed || self == .streak }
}

public struct CarRecord: Codable, Equatable, Sendable {
  public internal(set) var stages = 0
  /// Stage wins in a career and gold medals outside it.
  public internal(set) var wins = 0
  public internal(set) var rallies = 0

  /// Each livery asks for its own thing, so a later one may come first.
  public func hasEarned(_ livery: Int) -> Bool {
    switch livery {
    case 0: true
    case 1: stages >= LIVERY_STAGES
    case 2: wins > 0
    default: rallies > 0
    }
  }

  public static func task(for livery: Int) -> String {
    switch livery {
    case 0: "The standard paint."
    case 1: "Finish \(LIVERY_STAGES) stages in this car."
    case 2: "Win a stage or take a gold medal in this car."
    default: "Win a rally in this car."
    }
  }
}

private let LIVERY_STAGES = 3
public let LIVERIES = 4

public struct DriverRecord: Codable, Equatable, Sendable {
  public internal(set) var figures: [Trophy: Double] = [:]
  public internal(set) var cars: [CarId: CarRecord] = [:]

  public subscript(trophy: Trophy) -> Double { figures[trophy] ?? 0 }

  /// 0 for none, up to 3 for gold.
  public func level(of trophy: Trophy) -> Int { trophy.steps.filter { self[trophy] >= $0 }.count }

  /// The one that is closest, from half way.
  public var next: Trophy? {
    let open = Trophy.allCases.filter { !$0.isBest && level(of: $0) < $0.steps.count }
    let shares = open.map { ($0, self[$0] / $0.steps[level(of: $0)]) }
    return shares.filter { $0.1 >= 0.5 }.max { $0.1 < $1.1 }?.0
  }

  var isSound: Bool {
    figures.values.allSatisfy { (0...1e9).contains($0) }
      && cars.values.allSatisfy { [$0.stages, $0.wins, $0.rallies].allSatisfy((0...1_000_000_000).contains) }
  }

  mutating func add(_ value: Double, to trophy: Trophy) {
    figures[trophy] = trophy.isBest ? max(self[trophy], value) : self[trophy] + value
  }

  mutating func add(_ run: RunFigures, _ course: Course, _ car: CarId, damage: CarDamage, isWin: Bool) {
    add(run.metres / 1000, to: .distance)
    add(run.longestJump, to: .jump)
    add(run.topSpeed, to: .speed)
    add(1, to: .stages)
    if course.isNight { add(1, to: .nights) }
    if damage.total == 0 { add(1, to: .clean) }
    cars[car, default: CarRecord()].stages += 1
    if isWin { cars[car, default: CarRecord()].wins += 1 }
  }
}

/// Something earned, to be told at the finish.
public enum News: Hashable, Sendable {
  case trophy(Trophy, level: Int, money: Int)
  case livery(CarId, Int)
}

private let TROPHY_MONEY = [500, 1500, 5000]

/// What is new in the record, and the money for it.
func news(from before: DriverRecord, to after: DriverRecord) -> [News] {
  let trophies = Trophy.allCases.flatMap { trophy in
    (before.level(of: trophy)..<max(before.level(of: trophy), after.level(of: trophy))).map { News.trophy(trophy, level: $0 + 1, money: TROPHY_MONEY[$0]) }
  }
  let liveries = CarId.allCases.flatMap { car in
    (1..<LIVERIES).filter { (after.cars[car] ?? CarRecord()).hasEarned($0) && !(before.cars[car] ?? CarRecord()).hasEarned($0) }.map { News.livery(car, $0) }
  }
  return trophies + liveries
}

/// The last stage of the day that was finished.
struct DailyProgress: Codable, Equatable {
  var day: Int
  var streak: Int
  var medal: Int
  var best: Double

  var isSound: Bool { (0...1_000_000).contains(day) && (1...1_000_000).contains(streak) && (0...3).contains(medal) && best > 0 && best < 1e9 }
}

public struct DailyReport: Sendable {
  public let seconds: Double
  /// From an earlier run on the same day.
  public let best: Double?
  public let medal: Medal?
  public let money: Int
  public let streak: Int
  public let news: [News]
}

/// For finishing, and with a bronze, silver and gold medal.
let DAILY_MONEY = [300.0, 700, 1200, 2000]
let STREAK_BONUS = (share: 0.1, days: 7)
