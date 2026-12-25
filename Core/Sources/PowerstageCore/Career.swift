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
  /// Nil is the standard paint.
  var paint: Int?

  public var livery: Int { paint ?? 0 }
  public var spec: CarSpec { setup.spec(damage: damage) }
}

extension OwnedCar {
  /// Saves from before parts could be taken off have no bought levels: what is fitted is paid for.
  public init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    setup = try values.decode(CarSetup.self, forKey: .setup)
    bought = try values.decodeIfPresent([Component: Int].self, forKey: .bought) ?? setup.levels
    damage = try values.decode(CarDamage.self, forKey: .damage)
    paint = try values.decodeIfPresent(Int.self, forKey: .paint)
  }
}

public struct RallyAgain: Codable, Equatable, Sendable {
  let season: Int
  let rally: Int
  /// The car to go back to afterwards.
  let home: CarId
}

/// The best finish in a rally.
public struct RallyResult: Codable, Equatable, Sendable {
  public let position: Int
  public let times: [Double]
  public let car: CarId

  public var total: Double { times.reduce(0, +) }
}

/// Where a season stands that was left for another.
struct SeasonProgress: Codable, Equatable {
  var rally = 0
  var points = [Int](repeating: 0, count: RIVALS.count + 1)
  var seed = Int32.random(in: 1...1_000_000)

  func isSound(in season: Season) -> Bool {
    (0...season.rallies.count).contains(rally) && points.count == RIVALS.count + 1 && points.allSatisfy { (0...1000).contains($0) }
  }
}

/// A rally under way. The player's times include penalties.
public struct RallyProgress: Codable, Equatable, Sendable {
  public let car: CarId
  /// Set when an old rally is driven again, outside the championship.
  public internal(set) var again: RallyAgain?
  public internal(set) var times: [Double] = []
  /// Starts of the stage that comes next or is being driven.
  public internal(set) var attempts = 0
  /// What the stage under way had done to the car when the game last paused.
  var damage: CarDamage?
  public internal(set) var deal: Deal?
  /// Damage taken in the whole rally, repaired or not.
  var worn: CarDamage?
  var restarts: Int?

  public var stage: Int { times.count }
}

struct CareerState: Codable, Equatable {
  var money = 1500
  var cars = [OwnedCar(setup: CarSetup(.golf))]
  var selected = CarId.golf
  var season = 1
  var unlockedSeason = 1
  /// The next rally of the season, as many as there are when the season is over.
  var rally = 0
  var finished: Int?
  /// Championship points, the player first and then RIVALS.
  var points = [Int](repeating: 0, count: RIVALS.count + 1)
  var progress: RallyProgress?
  var seed = Int32.random(in: 1...1_000_000)
  // Saves from before these have none, so they stay optional.
  var record: DriverRecord?
  var daily: DailyProgress?
  /// By the name of the rally.
  var results: [String: RallyResult]?
  var shelved: [Int: SeasonProgress]?
  var resets: Int?

  var isSound: Bool {
    guard (1...Season.all.count).contains(unlockedSeason), (1...unlockedSeason).contains(season),
      (0...1_000_000_000).contains(money), (0...1_000_000_000).contains(finished ?? 0),
      points.count == RIVALS.count + 1, points.allSatisfy({ (0...1000).contains($0) }),
      Set(cars.map(\.setup.car)).count == cars.count, cars.contains(where: { $0.setup.car == selected }) else { return false }
    guard record?.isSound ?? true, daily?.isSound ?? true, (0...1_000_000).contains(resets ?? 0) else { return false }
    guard (results ?? [:]).values.allSatisfy({ (1...RIVALS.count + 1).contains($0.position) && $0.times.allSatisfy { $0 > 0 && $0 < 1e9 } }),
      (shelved ?? [:]).allSatisfy({ (1...unlockedSeason).contains($0.key) && $0.value.isSound(in: Season.all[$0.key - 1]) }) else { return false }
    for car in cars {
      guard (0..<LIVERIES).contains(car.livery), car.bought.values.allSatisfy({ (0...Component.maxLevel).contains($0) }),
        car.setup.levels.allSatisfy({ (0...(car.bought[$0.key] ?? 0)).contains($0.value) }),
        DamagePart.allCases.allSatisfy({ (0...1).contains(car.damage[keyPath: $0.field]) }) else { return false }
    }

    let rallies = Season.all[season - 1].rallies
    guard (0...rallies.count).contains(rally) else { return false }
    guard let progress else { return true }
    let again = progress.again
    guard (1...unlockedSeason).contains(again?.season ?? season), cars.contains(where: { $0.setup.car == again?.home ?? selected }) else { return false }
    let (driven, index) = (Season.all[(again?.season ?? season) - 1].rallies, again?.rally ?? rally)
    return driven.indices.contains(index) && progress.car == selected && progress.times.count < driven[index].courses.count
      && progress.times.allSatisfy { $0 > 0 && $0 < 1e9 } && (0...1_000_000).contains(progress.attempts)
      && DamagePart.allCases.allSatisfy { (0...1e9).contains(progress.damage?[keyPath: $0.field] ?? 0) && (0...1).contains(progress.worn?[keyPath: $0.field] ?? 0) }
      && progress.deal.map { $0.goal.isSound && (0...1_000_000).contains($0.reward) } ?? true && (0...1_000_000).contains(progress.restarts ?? 0)
  }

  /// The damage of a run that ended with the game stays, as when a stage is left.
  mutating func settleDamage() {
    guard let damage = progress?.damage, let index = cars.firstIndex(where: { $0.setup.car == selected }) else { return }
    cars[index].damage = cars[index].damage.adding(damage)
    let worn = progress?.worn ?? CarDamage()
    progress?.worn = worn.adding(damage)
    progress?.damage = nil
  }
}

public protocol CareerStore: AnyObject {
  func data(forKey key: String) -> Data?
  func set(_ value: Any?, forKey key: String)
}

extension NSUbiquitousKeyValueStore: CareerStore {}

private struct Revision: Codable {
  let device: String
  let counter: Int
  let seen: [String: Int]
}

private struct Save: Codable {
  let version: Int
  let state: CareerState
  let revision: Revision?

  static func read(_ data: Data) -> Save? {
    guard let save = try? JSONDecoder().decode(Save.self, from: data),
      save.version == VERSION, save.state.isSound else { return nil }
    if let revision = save.revision {
      guard !revision.device.isEmpty, (1...Int.max / 2).contains(revision.counter),
        revision.seen[revision.device] == revision.counter,
        revision.seen.values.allSatisfy({ (1...revision.counter).contains($0) }) else { return nil }
    }
    return save
  }

  /// A reset beats everything that was driven before it on another device.
  var rank: (Int, Int, Int, Int, String) {
    var value = state.money
    for car in state.cars {
      for (part, levels) in car.bought {
        for level in 0..<levels { value += part.price(after: level, for: car.setup.car) ?? 0 }
      }
    }
    return (state.resets ?? 0, state.finished ?? state.rally, value, revision?.counter ?? 0, revision?.device ?? String(state.seed))
  }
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
  public let news: [News]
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
  public let deal: Deal?
  public let isDealMet: Bool
  /// Set after the last rally of the season.
  public let season: SeasonReport?
  public var isAgain = false
  /// The best finish before this one.
  public var previous: RallyResult?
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
  private var state: CareerState { didSet { if !adopting { save() } } }
  private let defaults: UserDefaults
  private let store: CareerStore?
  private let device: String
  @ObservationIgnored private var revision: Revision?
  @ObservationIgnored private var adopting = false

  public init(defaults: UserDefaults = .standard, store: CareerStore? = nil) {
    self.defaults = defaults
    self.store = store
    device = defaults.string(forKey: KEY + ".device") ?? UUID().uuidString
    defaults.set(device, forKey: KEY + ".device")
    let stored = defaults.data(forKey: KEY)
    let local = stored.flatMap(Save.read)
    if let stored, local == nil { defaults.set(stored, forKey: KEY + ".unread") }
    var saved = local?.state ?? CareerState()
    saved.settleDamage()
    state = saved
    revision = local?.revision
    sync()
  }

  private func save(replacing previous: Data? = nil) {
    var seen = revision?.seen ?? [:]
    let counter = (revision?.counter ?? 0) + 1
    seen[device] = counter
    revision = Revision(device: device, counter: counter, seen: seen)
    do {
      let data = try JSONEncoder().encode(Save(version: VERSION, state: state, revision: revision))
      defaults.set(data, forKey: KEY)
      guard let store else { return }
      if let other = store.data(forKey: KEY), other != previous {
        if let remote = Save.read(other) {
          guard let prior = remote.revision, seen[prior.device, default: 0] >= prior.counter else { return }
        } else {
          let object = try? JSONSerialization.jsonObject(with: other) as? [String: Any]
          if let version = object?["version"] as? Int, version != VERSION { return }
          defaults.set(other, forKey: KEY + ".unreadCloud")
        }
      }
      store.set(data, forKey: KEY)
    } catch {
      NSLog("GAME career was not saved: %@", String(describing: error))
    }
  }

  @discardableResult
  public func sync() -> Bool {
    guard let store, state.progress == nil else { return false }
    let data = defaults.data(forKey: KEY)
    let local = data.flatMap(Save.read)
    guard let other = store.data(forKey: KEY) else {
      if let local {
        if local.revision == nil { save() } else { store.set(data, forKey: KEY) }
      }
      return false
    }
    guard let remote = Save.read(other) else { return false }
    adopting = true
    defer { adopting = false }

    if let local, let data {
      let here = revision?.seen ?? [:]
      let there = remote.revision?.seen ?? [:]
      if here == there && local.state == remote.state {
        if revision == nil { save(replacing: other) }
        return false
      }
      let knowsRemote = remote.revision.map { here[$0.device, default: 0] >= $0.counter } ?? false
      let knowsLocal = revision.map { there[$0.device, default: 0] >= $0.counter } ?? false
      if knowsRemote {
        store.set(data, forKey: KEY)
        return false
      }
      if !knowsLocal {
        let takeRemote = remote.rank > local.rank
        defaults.set(takeRemote ? data : other, forKey: KEY + ".backup")
        revision = Revision(device: device, counter: max(revision?.counter ?? 0, remote.revision?.counter ?? 0), seen: here.merging(there, uniquingKeysWith: max))
        if takeRemote { state = remote.state }
        save(replacing: other)
        return takeRemote
      }
    }
    defaults.set(other, forKey: KEY)
    revision = remote.revision
    state = remote.state
    if revision == nil { save(replacing: other) }
    return true
  }

  /// Also for the player's other devices.
  public func reset() {
    let other = store?.data(forKey: KEY)
    let remote = other.flatMap(Save.read)
    let seen = (revision?.seen ?? [:]).merging(remote?.revision?.seen ?? [:], uniquingKeysWith: max)
    revision = Revision(device: device, counter: seen.values.max() ?? 0, seen: seen)
    var next = CareerState()
    next.resets = max(state.resets ?? 0, remote?.state.resets ?? 0) + 1
    adopting = true
    defer { adopting = false }
    state = next
    save(replacing: remote == nil ? nil : other)
  }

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
    var next = state
    next.money -= car.price
    next.cars.append(OwnedCar(setup: CarSetup(car)))
    if next.progress == nil { next.selected = car }
    state = next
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

  @discardableResult
  public func paint(_ livery: Int) -> Bool {
    guard (0..<LIVERIES).contains(livery), record(of: state.selected).hasEarned(livery) else { return false }
    state.cars[selectedIndex].paint = livery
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
    var next = state
    next.money -= cost
    next.cars[selectedIndex].damage[keyPath: part.field] = 0
    state = next
    return true
  }

  // MARK: Driver

  public var record: DriverRecord { state.record ?? DriverRecord() }
  public func record(of car: CarId) -> CarRecord { record.cars[car] ?? CarRecord() }

  /// Pays for new trophies.
  private func settle(_ next: inout CareerState) -> [News] {
    let news = news(from: record, to: next.record ?? DriverRecord())
    for case .trophy(_, _, let money) in news { next.money += money }
    return news
  }

  /// A stage of free play. Gold counts as a win.
  public func note(_ run: RunFigures, _ course: Course, _ car: CarId, damage: CarDamage, medal: Medal?) -> [News] {
    var next = state
    next.record = record
    next.record!.add(run, course, car, damage: damage, isWin: medal == .gold)
    let news = settle(&next)
    state = next
    return news
  }

  // MARK: Stage of the day

  public func dailyBest(on day: Int) -> Double? { state.daily.flatMap { $0.day == day ? $0.best : nil } }
  public func dailyMedal(on day: Int) -> Medal? { state.daily.flatMap { $0.day == day ? Medal(level: $0.medal) : nil } }
  /// Days in a row, counting today only once it is driven.
  public func streak(on day: Int) -> Int { state.daily.map { $0.day >= day - 1 ? $0.streak : 0 } ?? 0 }
  /// For a first finish today with this medal.
  public func dailyMoney(_ medal: Medal?, streak: Int) -> Int {
    let bonus = 1 + STREAK_BONUS.share * Double(min(streak, STREAK_BONUS.days) - 1)
    return Int(DAILY_MONEY[medal?.level ?? 0] * bonus * Season.all[state.unlockedSeason - 1].wealth / 10) * 10
  }

  /// A better medal later the same day pays the difference. A day before the last one pays nothing.
  public func finishDaily(_ day: Int, seconds: Double, medal: Medal?, _ run: RunFigures, _ course: Course, _ car: CarId, damage: CarDamage) -> DailyReport {
    var next = state
    next.record = record
    next.record!.add(run, course, car, damage: damage, isWin: medal == .gold && dailyMedal(on: day) != .gold)
    let last = state.daily
    let isRepeat = last?.day == day
    let best = dailyBest(on: day)
    var (streak, money) = (last?.streak ?? 1, 0)
    if last == nil || day >= last!.day {
      streak = isRepeat ? last!.streak : last?.day == day - 1 ? last!.streak + 1 : 1
      let level = max(medal?.level ?? 0, isRepeat ? last!.medal : 0)
      money = dailyMoney(Medal(level: level), streak: streak) - (isRepeat ? dailyMoney(Medal(level: last!.medal), streak: streak) : 0)
      next.daily = DailyProgress(day: day, streak: streak, medal: level, best: min(seconds, best ?? .infinity))
      next.money += max(0, money)
      if !isRepeat { next.record!.add(1, to: .daily) }
      next.record!.add(Double(streak), to: .streak)
    }
    let news = settle(&next)
    state = next
    return DailyReport(seconds: seconds, best: best, medal: medal, money: max(0, money), streak: streak, news: news)
  }

  // MARK: Season

  /// The one that is driven now, which is another when an old rally is driven again.
  public var season: Season { Season.all[(state.progress?.again?.season ?? state.season) - 1] }
  public var unlockedSeasons: [Season] { Array(Season.all.prefix(state.unlockedSeason)) }
  public var isSeasonOver: Bool { state.rally == Season.all[state.season - 1].rallies.count }
  /// What can be started now. Without a car of the class and the money for one, an earlier season is the only way on.
  public var startableSeasons: [Season] {
    if isSeasonOver { return unlockedSeasons }
    return season.cars.contains { owns($0) || state.money >= $0.price } ? [] : unlockedSeasons.filter { $0.number < state.season }
  }
  public var rallyIndex: Int { state.progress?.again?.rally ?? state.rally }
  public var nextRally: Rally? { season.rallies.indices.contains(rallyIndex) ? season.rallies[rallyIndex] : nil }
  public func result(of rally: Rally) -> RallyResult? { state.results?[rally.name] }
  /// How many rallies of a season are behind the player, nil when it is not under way.
  public func driven(in number: Int) -> Int? { number == state.season ? state.rally : state.shelved?[number]?.rally }
  public func isDone(_ rally: Int, in number: Int) -> Bool {
    number < state.unlockedSeason || rally < driven(in: number) ?? 0 || result(of: Season.all[number - 1].rallies[rally]) != nil
  }
  public var canEnter: Bool { nextRally != nil && season.cars.contains(state.selected) }
  /// A season that is won already pays less.
  public var payRate: Double { state.season < state.unlockedSeason ? REPLAY_SHARE : 1 }

  /// Goes on where the season was left, or from the first rally when it is new or over. The season under way keeps its place.
  @discardableResult
  public func startSeason(_ number: Int) -> Bool {
    guard (1...state.unlockedSeason).contains(number), state.progress == nil, number != state.season || isSeasonOver else { return false }
    var next = state
    var shelved = state.shelved ?? [:]
    shelved[state.season] = SeasonProgress(rally: state.rally, points: state.points, seed: state.seed)
    let kept = shelved.removeValue(forKey: number)
    let place = kept.flatMap { $0.rally < Season.all[number - 1].rallies.count ? $0 : nil } ?? SeasonProgress()
    next.finished = state.finished ?? state.rally
    (next.season, next.rally, next.points, next.seed, next.shelved) = (number, place.rally, place.points, place.seed, shelved)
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

  /// Damage taken since the start of the rally, from 0 to 1.
  public var worn: Double { state.progress?.worn?.total ?? 0 }
  public var progress: RallyProgress? { state.progress }
  public var nextCourse: Course? { state.progress.map { season.rallies[rallyIndex].courses[$0.stage] } }
  /// What the next start of the stage costs, in seconds.
  public var nextPenalty: Double { Double(state.progress?.attempts ?? 0) * RESTART_PENALTY }

  /// What the sponsors offer for the next rally.
  public var offers: [Deal] { nextRally == nil ? [] : deals(for: season, rally: state.rally, seed: state.seed, payRate: payRate) }

  @discardableResult
  public func enterRally(_ deal: Deal? = nil) -> Bool {
    guard canEnter, state.progress == nil else { return false }
    state.progress = RallyProgress(car: state.selected, deal: deal)
    return true
  }

  /// Drives an old rally again. Only a better place than before pays, and the championship stays as it is.
  @discardableResult
  public func enterAgain(_ rally: Int, in number: Int) -> Bool {
    guard state.progress == nil, (1...state.unlockedSeason).contains(number), Season.all[number - 1].rallies.indices.contains(rally), isDone(rally, in: number) else { return false }
    let allowed = Season.all[number - 1].cars
    guard let car = allowed.contains(state.selected) ? state.selected : allowed.first(where: owns) else { return false }
    var next = state
    next.progress = RallyProgress(car: car, again: RallyAgain(season: number, rally: rally, home: state.selected))
    next.selected = car
    state = next
    return true
  }

  /// Call it at the start line, for a restart too. The start is saved at once, so quitting the game costs as much as a restart.
  public func beginStage() -> StageStart? {
    guard let course = nextCourse else { return nil }
    let penalty = nextPenalty
    state.progress!.attempts += 1
    return StageStart(course: course, car: state.selected, spec: selected.spec, penalty: penalty)
  }

  /// The driver to beat on the next stage: the one just ahead in the rally, or behind when leading. Before the first stage the championship decides.
  public var target: Int {
    if case .beat(let rival) = state.progress?.deal?.goal { return rival }
    let order = standings.isEmpty ? championship.map(\.id) : standings.map(\.id)
    let place = order.firstIndex(of: 0)!
    return order[place == 0 ? 1 : place - 1] - 1
  }

  /// What every rival takes on the next stage.
  public var rivalTimes: [Double] {
    guard let progress = state.progress else { return [] }
    return RIVALS.indices.map { rivalSeconds($0, season: season, rally: rallyIndex, stage: progress.stage, seed: state.seed) }
  }

  /// Leaves or restarts a stage. The damage stays.
  public func abandonStage(damage: CarDamage) {
    guard state.progress != nil else { return }
    var next = state
    next.progress?.damage = damage
    next.settleDamage()
    state = next
  }

  /// Call it when a stage pauses, because the game may be closed then.
  public func keepDamage(_ damage: CarDamage) { state.progress?.damage = damage }

  /// `seconds` is the time on the clock, `damage` what was added on the stage.
  public func finishStage(seconds: Double, damage: CarDamage, _ run: RunFigures = RunFigures()) -> StageReport? {
    guard var progress = state.progress, let course = nextCourse, seconds.isFinite, seconds > 0 else { return nil }
    let penalty = Double(max(0, progress.attempts - 1)) * RESTART_PENALTY
    progress.times.append(seconds + penalty)
    progress.restarts = (progress.restarts ?? 0) + max(0, progress.attempts - 1)
    progress.worn = (progress.worn ?? CarDamage()).adding(damage)
    (progress.attempts, progress.damage) = (0, nil)

    let standings = standings(progress.times)
    let position = 1 + standings.filter { !$0.isPlayer && $0.lastStage < seconds + penalty }.count
    var next = state
    next.cars[selectedIndex].damage = selected.damage.adding(damage)
    next.progress = progress
    next.record = record
    next.record!.add(run, course, progress.car, damage: damage, isWin: position == 1)
    if position == 1 { next.record!.add(1, to: .stageWins) }
    let isLast = progress.stage == season.rallies[rallyIndex].courses.count
    let report = isLast ? close(&next, standings: standings, times: progress.times) : nil
    let news = settle(&next)
    state = next
    return StageReport(seconds: seconds + penalty, penalty: penalty, position: position, standings: standings, rally: report, news: news)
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
    let rivals = RIVALS.indices.map { rival in times.indices.map { rivalSeconds(rival, season: season, rally: rallyIndex, stage: $0, seed: state.seed) } }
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
    let rally = season.rallies[rallyIndex]
    let all = times == nil ? self.standings(rally.courses.map { _ in 1e6 }) : standings
    let position = all.first { $0.isPlayer }!.position
    let previous = result(of: rally)
    if let times, (position, times.reduce(0, +)) < (previous?.position ?? .max, previous?.total ?? .infinity) {
      next.results = next.results ?? [:]
      next.results![rally.name] = RallyResult(position: position, times: times, car: state.selected)
    }
    let wins = (times ?? []).indices.filter { stage in
      RIVALS.indices.allSatisfy { rivalSeconds($0, season: season, rally: rallyIndex, stage: stage, seed: state.seed) > times![stage] }
    }.count
    if let again = state.progress?.again {
      // Without a result from before the rally counts as paid in full.
      let prize = times == nil ? 0 : max(0, season.prize(position: position) - season.prize(position: previous?.position ?? 1))
      next.money += prize
      (next.selected, next.progress) = (again.home, nil)
      return RallyReport(
        name: rally.name, hasRetired: times == nil, position: position, standings: all, points: 0,
        prize: prize, stageWins: wins, stageWinMoney: 0, deal: nil, isDealMet: false, season: nil, isAgain: true, previous: previous)
    }

    for row in all where times != nil || !row.isPlayer { next.points[row.id] += POINTS[row.position - 1] }
    let prize = times == nil ? 0 : Int(Double(season.prize(position: position)) * payRate)
    let winMoney = Int(Double(wins * season.stageWin) * payRate)
    let deal = next.progress?.deal
    let isMet = switch deal?.goal {
    case nil: false
    case .place(let place): position <= place
    case .beat(let rival): position < all.first { $0.id == rival + 1 }!.position
    case .stageWins(let count): wins >= count
    case .lightDamage: (next.progress?.worn ?? CarDamage()).total < LIGHT_DAMAGE
    case .noRestarts: (next.progress?.restarts ?? 0) == 0
    }
    let isDealMet = times != nil && isMet
    next.money += prize + winMoney + (isDealMet ? deal!.reward : 0)
    if times != nil {
      next.record = next.record ?? DriverRecord()
      if isDealMet { next.record!.add(1, to: .deals) }
      if position == 1 {
        next.record!.add(1, to: .rallyWins)
        next.record!.cars[state.selected, default: CarRecord()].rallies += 1
      }
    }
    next.finished = (next.finished ?? next.rally) + (times == nil ? 0 : 1)
    next.rally += 1
    next.progress = nil

    var report: SeasonReport?
    if next.rally == season.rallies.count {
      let place = 1 + next.points.dropFirst().filter { $0 > next.points[0] }.count
      // Every rally that is finished gives points, so none means that all were given up.
      let bonus = next.points[0] == 0 ? 0 : Int(Double(season.bonus(position: place)) * payRate)
      let unlocks = place <= PLACE_THAT_UNLOCKS && state.season == state.unlockedSeason && state.season < Season.all.count
      next.money += bonus
      if place == 1, next.points[0] > 0 {
        next.record = next.record ?? DriverRecord()
        next.record!.add(1, to: .titles)
      }
      if unlocks { next.unlockedSeason += 1 }
      report = SeasonReport(position: place, bonus: bonus, unlocked: unlocks ? Season.all[state.season] : nil)
    }
    return RallyReport(
      name: rally.name, hasRetired: times == nil, position: position, standings: all, points: times == nil ? 0 : POINTS[position - 1],
      prize: prize, stageWins: wins, stageWinMoney: winMoney, deal: deal, isDealMet: isDealMet, season: report)
  }
}
