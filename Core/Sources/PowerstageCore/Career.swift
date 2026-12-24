import Foundation
import Observation

public enum DamagePart: String, CaseIterable, Sendable {
  case engine, steering, suspension

  var field: WritableKeyPath<CarDamage, Double> {
    switch self {
    case .engine: \.engine
    case .steering: \.steering
    case .suspension: \.suspension
    }
  }
}

public struct OwnedCar: Codable, Equatable, Sendable {
  /// The parts that are fitted.
  public internal(set) var setup: CarSetup
  /// The highest level of each part that is paid for.
  public internal(set) var bought: [Component: Int] = [:]
  public internal(set) var damage = CarDamage()

  public var spec: CarSpec { setup.spec(damage: damage) }
}

extension OwnedCar {
  /// Saves from before parts could be taken off have no bought levels: what is fitted is paid for.
  public init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    setup = try values.decode(CarSetup.self, forKey: .setup)
    bought = try values.decodeIfPresent([Component: Int].self, forKey: .bought) ?? setup.levels
    damage = try values.decode(CarDamage.self, forKey: .damage)
  }
}

/// A rally under way. The player's times include penalties.
public struct RallyProgress: Codable, Equatable, Sendable {
  public let car: CarId
  public internal(set) var times: [Double] = []
  /// Starts of the stage that comes next or is being driven.
  public internal(set) var attempts = 0

  public var stage: Int { times.count }
}

struct CareerState: Codable, Equatable {
  var money = 2500
  var cars = [OwnedCar(setup: CarSetup(.golf))]
  var selected = CarId.golf
  var season = 1
  var unlockedSeason = 1
  /// The next rally of the season, as many as there are when the season is over.
  var rally = 0
  /// Championship points, the player first and then RIVALS.
  var points = [Int](repeating: 0, count: RIVALS.count + 1)
  var progress: RallyProgress?
  var seed = Int32.random(in: 1...1_000_000)

  var isSound: Bool {
    let times = progress?.times ?? []
    return Season.all.indices.contains(season - 1) && Season.all.indices.contains(unlockedSeason - 1) && (0...Season.all[season - 1].rallies.count).contains(rally)
      && points.count == RIVALS.count + 1 && money >= 0 && cars.contains { $0.setup.car == selected }
      && (progress == nil || rally < Season.all[season - 1].rallies.count && times.count < Season.all[season - 1].rallies[rally].courses.count && times.allSatisfy { $0.isFinite && $0 > 0 })
  }
}

private struct Save: Codable {
  let version: Int
  let state: CareerState
}

public struct StandingRow: Identifiable, Sendable {
  public let id: Int
  public let name: String
  public let car: CarId
  public let position: Int
  public let total: Double
  /// Seconds behind the leader.
  public let gap: Double
  public let lastStage: Double

  public var isPlayer: Bool { id == 0 }
}

public struct ChampionshipRow: Identifiable, Sendable {
  public let id: Int
  public let name: String
  public let position: Int
  public let points: Int

  public var isPlayer: Bool { id == 0 }
}

public struct StageStart: Sendable {
  public let course: Course
  public let car: CarId
  public let spec: CarSpec
  /// Seconds already added for starting this stage before.
  public let penalty: Double
}

public struct StageReport: Sendable {
  /// With the penalty.
  public let seconds: Double
  public let penalty: Double
  /// On this stage alone.
  public let position: Int
  public let standings: [StandingRow]
  /// Set after the last stage.
  public let rally: RallyReport?
}

public struct RallyReport: Sendable {
  public let name: String
  public let hasRetired: Bool
  public let position: Int
  public let standings: [StandingRow]
  public let points: Int
  public let prize: Int
  public let stageWins: Int
  public let stageWinMoney: Int
  /// Set after the last rally of the season.
  public let season: SeasonReport?
}

public struct SeasonReport: Sendable {
  public let position: Int
  public let bonus: Int
  public let unlocked: Season?

  public var isChampion: Bool { position == 1 }
}

public let RESTART_PENALTY = 20.0
private let VERSION = 1
private let KEY = "powerstage.career"
private let REPLAY_SHARE = 0.6
private let PLACE_THAT_UNLOCKS = 3

/// The player's career. Everything that changes it saves it. Belongs to the main thread.
@Observable
public final class Career {
  private var state: CareerState { didSet { save() } }
  private let defaults: UserDefaults

  /// A save that this version cannot read stays under another key, and the career starts over.
  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    let stored = defaults.data(forKey: KEY)
    if let stored, let save = try? JSONDecoder().decode(Save.self, from: stored), save.version == VERSION, save.state.isSound {
      state = save.state
      return
    }
    if let stored { defaults.set(stored, forKey: KEY + ".unread") }
    state = CareerState()
  }

  private func save() {
    do {
      defaults.set(try JSONEncoder().encode(Save(version: VERSION, state: state)), forKey: KEY)
    } catch {
      NSLog("GAME career was not saved: %@", String(describing: error))
    }
  }

  public func reset() { state = CareerState() }

  // MARK: Garage

  public var money: Int { state.money }
  public var cars: [OwnedCar] { state.cars }
  public var selected: OwnedCar { state.cars[selectedIndex] }
  private var selectedIndex: Int { state.cars.firstIndex { $0.setup.car == state.selected }! }

  public func owns(_ car: CarId) -> Bool { state.cars.contains { $0.setup.car == car } }

  @discardableResult
  public func select(_ car: CarId) -> Bool {
    guard owns(car), state.progress == nil else { return false }
    state.selected = car
    return true
  }

  /// Also selects it, unless a rally is under way.
  @discardableResult
  public func buy(_ car: CarId) -> Bool {
    guard !owns(car), state.money >= car.price else { return false }
    state.money -= car.price
    state.cars.append(OwnedCar(setup: CarSetup(car)))
    select(car)
    return true
  }

  public func boughtLevel(of component: Component) -> Int { selected.bought[component] ?? 0 }

  /// The next level for the selected car, nil at the highest.
  public func price(of component: Component) -> Int? { component.price(after: boughtLevel(of: component), for: state.selected) }

  @discardableResult
  public func upgrade(_ component: Component) -> Bool {
    guard let price = price(of: component), state.money >= price else { return false }
    let level = boughtLevel(of: component) + 1
    var next = state
    next.money -= price
    next.cars[selectedIndex].bought[component] = level
    next.cars[selectedIndex].setup[component] = level
    state = next
    return true
  }

  /// Any level up to the one that is paid for, 0 being the standard part.
  @discardableResult
  public func fit(_ component: Component, level: Int) -> Bool {
    guard (0...boughtLevel(of: component)).contains(level) else { return false }
    state.cars[selectedIndex].setup[component] = level
    return true
  }

  public func repairCost(_ part: DamagePart) -> Int {
    let damage = selected.damage[keyPath: part.field]
    return damage <= 0 ? 0 : max(10, Int(damage * 180 * state.selected.upkeep) * 10)
  }

  @discardableResult
  public func repair(_ part: DamagePart) -> Bool {
    let cost = repairCost(part)
    guard cost > 0, state.money >= cost else { return false }
    state.money -= cost
    state.cars[selectedIndex].damage[keyPath: part.field] = 0
    return true
  }

  // MARK: Season

  public var season: Season { Season.all[state.season - 1] }
  public var unlockedSeasons: [Season] { Array(Season.all.prefix(state.unlockedSeason)) }
  public var isSeasonOver: Bool { state.rally == season.rallies.count }
  public var rallyIndex: Int { state.rally }
  public var nextRally: Rally? { isSeasonOver ? nil : season.rallies[state.rally] }
  public var canEnter: Bool { nextRally != nil && season.cars.contains(state.selected) }
  /// A season that is won already pays less.
  public var payRate: Double { state.season < state.unlockedSeason ? REPLAY_SHARE : 1 }

  /// From the first rally, with no points. The points of an unfinished season are lost.
  @discardableResult
  public func startSeason(_ number: Int) -> Bool {
    guard (1...state.unlockedSeason).contains(number), state.progress == nil else { return false }
    var next = state
    (next.season, next.rally, next.points) = (number, 0, state.points.map { _ in 0 })
    next.seed = Int32.random(in: 1...1_000_000)
    state = next
    return true
  }

  public var championship: [ChampionshipRow] {
    let order = state.points.indices.sorted { (state.points[$0], $1) > (state.points[$1], $0) }
    return order.enumerated().map { place, driver in
      ChampionshipRow(id: driver, name: driver == 0 ? "You" : RIVALS[driver - 1].name, position: place + 1, points: state.points[driver])
    }
  }

  // MARK: Rally

  public var progress: RallyProgress? { state.progress }
  public var nextCourse: Course? { state.progress.map { season.rallies[state.rally].courses[$0.stage] } }
  /// What the next start of the stage costs, in seconds.
  public var nextPenalty: Double { Double(state.progress?.attempts ?? 0) * RESTART_PENALTY }

  @discardableResult
  public func enterRally() -> Bool {
    guard canEnter, state.progress == nil else { return false }
    state.progress = RallyProgress(car: state.selected)
    return true
  }

  /// Call it at the start line, for a restart too. The start is saved at once, so quitting the game costs as much as a restart.
  public func beginStage() -> StageStart? {
    guard let course = nextCourse else { return nil }
    let penalty = nextPenalty
    state.progress!.attempts += 1
    return StageStart(course: course, car: state.selected, spec: selected.spec, penalty: penalty)
  }

  /// Leaves or restarts a stage. The damage stays.
  public func abandonStage(damage: CarDamage) {
    guard state.progress != nil else { return }
    state.cars[selectedIndex].damage = selected.damage.adding(damage)
  }

  /// `seconds` is the time on the clock, `damage` what was added on the stage.
  public func finishStage(seconds: Double, damage: CarDamage) -> StageReport? {
    guard var progress = state.progress, seconds.isFinite, seconds > 0 else { return nil }
    let penalty = Double(max(0, progress.attempts - 1)) * RESTART_PENALTY
    progress.times.append(seconds + penalty)
    progress.attempts = 0

    let standings = standings(progress.times)
    let position = 1 + standings.filter { !$0.isPlayer && $0.lastStage < seconds + penalty }.count
    var next = state
    next.cars[selectedIndex].damage = selected.damage.adding(damage)
    next.progress = progress
    let isLast = progress.stage == season.rallies[state.rally].courses.count
    let report = isLast ? close(&next, standings: standings, times: progress.times) : nil
    state = next
    return StageReport(seconds: seconds + penalty, penalty: penalty, position: position, standings: standings, rally: report)
  }

  /// Gives up the rally: no points and no money.
  public func retireRally() -> RallyReport? {
    guard let progress = state.progress else { return nil }
    var next = state
    let report = close(&next, standings: standings(progress.times), times: nil)
    state = next
    return report
  }

  /// After the stages driven so far, empty before the first.
  public var standings: [StandingRow] { standings(state.progress?.times ?? []) }

  private func standings(_ times: [Double]) -> [StandingRow] {
    if times.isEmpty { return [] }
    let rivals = RIVALS.indices.map { rival in times.indices.map { rivalSeconds(rival, season: season, rally: state.rally, stage: $0, seed: state.seed) } }
    let totals = ([times] + rivals).map { $0.reduce(0, +) }
    let order = totals.indices.sorted { (totals[$0], $0) < (totals[$1], $1) }
    return order.enumerated().map { place, driver in
      StandingRow(
        id: driver, name: driver == 0 ? "You" : RIVALS[driver - 1].name, car: driver == 0 ? state.selected : rivalCar(driver - 1, season),
        position: place + 1, total: totals[driver], gap: totals[driver] - totals[order[0]], lastStage: ([times] + rivals)[driver].last!)
    }
  }

  /// Nil times mean that the player has retired.
  private func close(_ next: inout CareerState, standings: [StandingRow], times: [Double]?) -> RallyReport {
    let rally = season.rallies[state.rally]
    let all = times == nil ? self.standings(rally.courses.map { _ in 1e6 }) : standings
    for row in all where times != nil || !row.isPlayer { next.points[row.id] += POINTS[row.position - 1] }
    let position = all.first { $0.isPlayer }!.position
    let wins = (times ?? []).indices.filter { stage in
      RIVALS.indices.allSatisfy { rivalSeconds($0, season: season, rally: state.rally, stage: stage, seed: state.seed) > times![stage] }
    }.count
    let prize = times == nil ? 0 : Int(Double(season.prize(position: position)) * payRate)
    let winMoney = Int(Double(wins * season.stageWin) * payRate)
    next.money += prize + winMoney
    next.rally += 1
    next.progress = nil

    var report: SeasonReport?
    if next.rally == season.rallies.count {
      let place = 1 + next.points.dropFirst().filter { $0 > next.points[0] }.count
      let bonus = Int(Double(season.bonus(position: place)) * payRate)
      let unlocks = place <= PLACE_THAT_UNLOCKS && state.season == state.unlockedSeason && state.season < Season.all.count
      next.money += bonus
      if unlocks { next.unlockedSeason += 1 }
      report = SeasonReport(position: place, bonus: bonus, unlocked: unlocks ? Season.all[state.season] : nil)
    }
    return RallyReport(
      name: rally.name, hasRetired: times == nil, position: position, standings: all, points: times == nil ? 0 : POINTS[position - 1],
      prize: prize, stageWins: wins, stageWinMoney: winMoney, season: report)
  }
}
