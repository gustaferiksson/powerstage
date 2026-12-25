import XCTest
@testable import PowerstageCore

extension UserDefaults: CareerStore {}

private final class SaveLog: UserDefaults {
  var saves: [Data] = []

  override func set(_ value: Any?, forKey key: String) {
    if let data = value as? Data { saves.append(data) }
    super.set(value, forKey: key)
  }
}

final class CareerTests: XCTestCase {
  private let key = "powerstage.career"
  private var cloud: UserDefaults!
  private var second: UserDefaults!
  private var defaults: UserDefaults!
  /// A path keeps the file out of the preferences folder.
  private let suite = FileManager.default.temporaryDirectory.appendingPathComponent("powerstage.career.\(UUID().uuidString)").path

  override func setUp() {
    defaults = UserDefaults(suiteName: suite)
    cloud = UserDefaults(suiteName: suite + ".cloud")
    second = UserDefaults(suiteName: suite + ".second")
  }

  override func tearDown() {
    cloud.removePersistentDomain(forName: suite + ".cloud")
    second.removePersistentDomain(forName: suite + ".second")
    defaults.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(atPath: suite + ".plist")
  }

  /// Drives the rally in `share` of the time that a good drive in a standard car takes.
  @discardableResult
  private func driveRally(_ career: Career, _ deal: Deal? = nil, share: Double, damage: CarDamage = CarDamage()) -> RallyReport? {
    XCTAssertTrue(career.enterRally(deal))
    var report: StageReport?
    for _ in career.nextRally?.courses ?? [] {
      guard let start = career.beginStage() else { return nil }
      report = career.finishStage(seconds: expectedSeconds(start.course, start.car) * share, damage: damage)
    }
    return report?.rally
  }

  func testFirstLaunchAndTakeover() {
    let local = Career(defaults: defaults, store: cloud)
    XCTAssertNil(cloud.data(forKey: key))
    local.upgrade(.tyres)
    let other = Career(defaults: second, store: cloud)
    XCTAssertEqual(other.cars, local.cars)
    other.upgrade(.clutch)
    XCTAssertTrue(local.sync())
    XCTAssertEqual(local.money, other.money)
    XCTAssertEqual(defaults.data(forKey: key), cloud.data(forKey: key))
    XCTAssertFalse(local.sync())
  }

  func testResetReachesOtherDevices() {
    let local = Career(defaults: defaults, store: cloud)
    local.upgrade(.tyres)
    let other = Career(defaults: second, store: cloud)
    let unsynced = Career(defaults: second)
    driveRally(unsynced, share: 0.9)
    local.reset()
    XCTAssertEqual(local.money, 1500)
    XCTAssertEqual(local.boughtLevel(of: .tyres), 0)
    XCTAssertTrue(other.sync())
    XCTAssertEqual(other.money, 1500)
    XCTAssertFalse(local.sync())
    XCTAssertEqual(Career(defaults: second, store: cloud).money, 1500)
    XCTAssertEqual(Career(defaults: defaults, store: cloud).money, 1500)
  }

  func testResetBeatsCloudProgressNotSeenYet() {
    let local = Career(defaults: defaults, store: cloud)
    local.upgrade(.tyres)
    let other = Career(defaults: second, store: cloud)
    driveRally(other, share: 0.9)
    local.reset()
    XCTAssertFalse(local.sync())
    XCTAssertEqual(local.money, 1500)
    XCTAssertTrue(other.sync())
    XCTAssertEqual(other.money, 1500)
    XCTAssertEqual(other.rallyIndex, 0)
  }

  func testResetClearsTimesAndGhosts() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let course = Course(stage: .snow, length: .full)
    let results = Results(defaults: defaults, folder: folder)
    results.save(course, .golf, RaceResult(total: 100, splits: [50], trail: []))
    results.reset()
    XCTAssertNil(results.best(course, .golf))
    XCTAssertNil(Results(defaults: defaults, folder: folder).best(course, .golf))
    XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
  }

  func testOfflineConflictKeepsFinishedRallyAndBacksUpLoser() {
    let local = Career(defaults: defaults, store: cloud)
    local.upgrade(.tyres)
    let other = Career(defaults: second, store: cloud)
    driveRally(other, share: 1)
    local.enterRally()
    XCTAssertFalse(local.sync())
    XCTAssertNotNil(local.progress)
    _ = local.retireRally()
    for _ in 0..<12 { local.select(.golf) }
    let losing = defaults.data(forKey: key)
    XCTAssertTrue(local.sync())
    XCTAssertEqual(local.money, other.money)
    XCTAssertEqual(defaults.data(forKey: key + ".backup"), losing)
    XCTAssertTrue(other.sync())
    XCTAssertNil(second.data(forKey: key + ".backup"))
  }

  func testLocalWinnerRepublishesAfterOfflinePlay() {
    let local = Career(defaults: defaults, store: cloud)
    local.upgrade(.tyres)
    let other = Career(defaults: second, store: cloud)
    other.upgrade(.clutch)
    let losing = cloud.data(forKey: key)
    driveRally(local, share: 1)
    XCTAssertFalse(local.sync())
    XCTAssertEqual(defaults.data(forKey: key + ".backup"), losing)
    XCTAssertTrue(other.sync())
    XCTAssertEqual(other.money, local.money)
    XCTAssertEqual(other.cars, local.cars)
  }

  func testConflictCountsUnfittedParts() {
    let local = Career(defaults: defaults, store: cloud)
    driveRally(local, share: 1, damage: CarDamage(engine: 0.1))
    let other = Career(defaults: second, store: cloud)
    local.upgrade(.tyres)
    local.fit(.tyres, level: 0)
    other.repair(.engine)
    let losing = second.data(forKey: key)
    XCTAssertTrue(other.sync())
    XCTAssertEqual(other.boughtLevel(of: .tyres), 1)
    XCTAssertEqual(second.data(forKey: key + ".backup"), losing)
  }

  func testCorruptCloudKeepsOfflineSave() {
    let offline = Career(defaults: defaults)
    offline.upgrade(.clutch)
    cloud.set(Data("broken".utf8), forKey: key)
    let local = Career(defaults: defaults, store: cloud)
    XCTAssertEqual(local.cars, offline.cars)
    local.upgrade(.tyres)
    XCTAssertEqual(Career(defaults: defaults).cars, local.cars)
    XCTAssertEqual(defaults.data(forKey: key + ".unreadCloud"), Data("broken".utf8))
    XCTAssertEqual(Career(defaults: second, store: cloud).cars, local.cars)
    let future = Data(#"{"version":99}"#.utf8)
    cloud.set(future, forKey: key)
    local.upgrade(.exhaust)
    XCTAssertEqual(cloud.data(forKey: key), future)
  }

  func testLegacySaveWithoutRevision() throws {
    let local = Career(defaults: defaults)
    local.upgrade(.clutch)
    var save = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(defaults.data(forKey: key))) as? [String: Any])
    save.removeValue(forKey: "revision")
    defaults.set(try JSONSerialization.data(withJSONObject: save), forKey: key)
    XCTAssertEqual(Career(defaults: defaults, store: cloud).cars, local.cars)
    XCTAssertEqual(Career(defaults: second, store: cloud).cars, local.cars)
  }

  func testRallyFromStartToFinish() throws {
    let career = Career(defaults: defaults)
    XCTAssertEqual(career.selected.setup.car, .golf)
    let (money, rally) = (career.money, try XCTUnwrap(career.nextRally))
    XCTAssertTrue(career.enterRally())
    XCTAssertFalse(career.enterRally())
    XCTAssertFalse(career.select(.golf))
    var trophies = 0
    for (index, course) in rally.courses.enumerated() {
      let start = try XCTUnwrap(career.beginStage())
      XCTAssertEqual(start.course, course)
      XCTAssertEqual(start.penalty, 0)
      let report = try XCTUnwrap(career.finishStage(seconds: 60, damage: CarDamage()))
      for case .trophy(_, _, let money) in report.news { trophies += money }
      XCTAssertEqual(report.standings.map(\.position), Array(1...8))
      XCTAssertEqual(report.standings.map(\.total), report.standings.map(\.total).sorted())
      XCTAssertEqual(report.position, 1)
      XCTAssertEqual(report.rally != nil, index == rally.courses.count - 1)
      guard let end = report.rally else { continue }
      XCTAssertEqual([end.position, end.points, end.stageWins, end.prize], [1, 10, rally.courses.count, career.season.prize(position: 1)])
      XCTAssertEqual(career.money, money + end.prize + end.stageWinMoney + trophies)
    }
    XCTAssertNil(career.progress)
    XCTAssertEqual(career.rallyIndex, 1)
    XCTAssertEqual(career.championship.first?.points, 10)
    XCTAssertEqual(career.championship.map(\.points).reduce(0, +), POINTS.reduce(0, +))
  }

  func testDrivingAnOldRallyAgainPaysOnlyForABetterPlace() throws {
    var career = Career(defaults: defaults)
    XCTAssertFalse(career.enterAgain(0, in: 1))
    let first = try XCTUnwrap(driveRally(career, share: 1.05))
    let rally = career.season.rallies[0]
    XCTAssertGreaterThan(first.position, 1)
    XCTAssertEqual(career.result(of: rally)?.position, first.position)

    func again(share: Double) throws -> (report: RallyReport, paid: Int) {
      let points = career.championship.map(\.points)
      XCTAssertTrue(career.enterAgain(0, in: 1))
      career = Career(defaults: defaults)
      XCTAssertEqual(career.nextRally?.name, rally.name)
      var (report, paid): (RallyReport?, Int) = (nil, 0)
      for course in rally.courses {
        let start = try XCTUnwrap(career.beginStage())
        XCTAssertEqual(start.course, course)
        let money = career.money
        let stage = try XCTUnwrap(career.finishStage(seconds: expectedSeconds(course, start.car) * share, damage: CarDamage()))
        paid += career.money - money
        for case .trophy(_, _, let money) in stage.news { paid -= money }
        report = stage.rally
      }
      XCTAssertEqual(career.championship.map(\.points), points)
      XCTAssertEqual(career.rallyIndex, 1)
      XCTAssertNil(career.progress)
      return (try XCTUnwrap(report), paid)
    }

    let better = try again(share: 0.8)
    XCTAssertEqual(better.report.position, 1)
    XCTAssertEqual(better.paid, career.season.prize(position: 1) - career.season.prize(position: first.position))
    XCTAssertEqual(try again(share: 0.8).paid, 0)
    XCTAssertEqual(try again(share: 1.2).paid, 0)
    XCTAssertEqual(career.result(of: rally)?.position, 1)
  }

  func testSeasonsKeepTheirPlace() throws {
    let career = Career(defaults: defaults)
    for _ in 0..<3 { driveRally(career, share: 0.8) }
    XCTAssertEqual(career.unlockedSeasons.count, 2)
    XCTAssertTrue(career.startSeason(1))
    driveRally(career, share: 0.8)
    let points = career.championship.map(\.points)
    XCTAssertFalse(career.startSeason(1))
    XCTAssertTrue(career.startSeason(2))
    XCTAssertEqual([career.season.number, career.rallyIndex, career.championship[0].points], [2, 0, 0])
    XCTAssertTrue(career.startSeason(1))
    XCTAssertEqual(career.rallyIndex, 1)
    XCTAssertEqual(career.championship.map(\.points), points)
    XCTAssertEqual(Career(defaults: defaults).driven(in: 2), 0)
  }

  func testStartingAgainCostsTimeAlsoAfterQuitting() throws {
    var career = Career(defaults: defaults)
    career.enterRally()
    XCTAssertEqual(career.beginStage()?.penalty, 0)
    career.abandonStage(damage: CarDamage(engine: 0.2))
    XCTAssertEqual(career.beginStage()?.penalty, RESTART_PENALTY)
    career = Career(defaults: defaults)
    XCTAssertEqual(career.nextPenalty, 2 * RESTART_PENALTY)
    XCTAssertEqual(career.beginStage()?.penalty, 2 * RESTART_PENALTY)
    XCTAssertEqual(career.selected.damage.engine, 0.2)
    XCTAssertEqual(career.finishStage(seconds: 100, damage: CarDamage())?.seconds, 140)
    XCTAssertEqual(career.nextPenalty, 0)
  }

  func testRetiringPaysNothing() throws {
    let career = Career(defaults: defaults)
    let money = career.money
    career.enterRally()
    _ = career.beginStage()
    let report = try XCTUnwrap(career.retireRally())
    XCTAssertTrue(report.hasRetired)
    XCTAssertEqual([report.position, report.points, report.prize], [8, 0, 0])
    XCTAssertEqual(career.money, money)
    XCTAssertEqual(career.rallyIndex, 1)
    XCTAssertEqual(career.championship.last?.isPlayer, true)
  }

  func testDamageAndRepair() throws {
    let career = Career(defaults: defaults)
    career.enterRally()
    _ = career.beginStage()
    _ = career.finishStage(seconds: 100, damage: CarDamage(engine: 0.5, suspension: 0.1))
    XCTAssertLessThan(try XCTUnwrap(career.beginStage()).spec.power, CarSetup(.golf).spec().power)
    let (money, cost) = (career.money, career.repairCost(.engine))
    XCTAssertGreaterThan(cost, career.repairCost(.suspension))
    XCTAssertEqual(career.repairCost(.steering), 0)
    XCTAssertFalse(career.repair(.steering))
    XCTAssertTrue(career.repair(.engine))
    XCTAssertEqual(career.money, money - cost)
    XCTAssertEqual(career.selected.damage, CarDamage(suspension: 0.1))
  }

  func testMoneyBuysPartsAndCars() {
    let career = Career(defaults: defaults)
    XCTAssertFalse(career.buy(.yaris))
    XCTAssertFalse(career.buy(.golf))
    let (money, price) = (career.money, career.price(of: .clutch)!)
    XCTAssertTrue(career.upgrade(.clutch))
    XCTAssertEqual(career.money, money - price)
    XCTAssertEqual(career.selected.setup[.clutch], 1)
    XCTAssertFalse(career.fit(.clutch, level: 2))
    let spent = career.money
    XCTAssertTrue(career.fit(.clutch, level: 0))
    XCTAssertTrue(Career(defaults: defaults).fit(.clutch, level: 1))
    XCTAssertEqual([career.money, career.boughtLevel(of: .clutch)], [spent, 1])
    for _ in 0..<20 { career.upgrade(.clutch) }
    XCTAssertGreaterThanOrEqual(career.money, 0)
  }

  func testSaveSurvivesARoundTrip() {
    let career = Career(defaults: defaults)
    career.upgrade(.tyres)
    driveRally(career, share: 1.02, damage: CarDamage(engine: 0.1))
    career.enterRally()
    _ = career.beginStage()
    _ = career.finishStage(seconds: 120, damage: CarDamage())
    let loaded = Career(defaults: defaults)
    XCTAssertEqual(loaded.money, career.money)
    XCTAssertEqual(loaded.cars, career.cars)
    XCTAssertEqual(loaded.progress, career.progress)
    XCTAssertEqual(loaded.rallyIndex, 1)
    XCTAssertEqual(loaded.standings.map(\.total), career.standings.map(\.total))
    XCTAssertEqual(loaded.championship.map(\.points), career.championship.map(\.points))
  }

  func testSaveWithoutBoughtLevelsKeepsItsParts() throws {
    Career(defaults: defaults).upgrade(.tyres)
    var save = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(defaults.data(forKey: "powerstage.career"))) as? [String: Any])
    var state = try XCTUnwrap(save["state"] as? [String: Any])
    var cars = try XCTUnwrap(state["cars"] as? [[String: Any]])
    XCTAssertNotNil(cars[0].removeValue(forKey: "bought"))
    state["cars"] = cars
    save["state"] = state
    defaults.set(try JSONSerialization.data(withJSONObject: save), forKey: "powerstage.career")
    let loaded = Career(defaults: defaults)
    XCTAssertEqual([loaded.selected.setup[.tyres], loaded.boughtLevel(of: .tyres)], [1, 1])
  }

  func testUnknownAndBrokenSavesStartOver() {
    for stored in [#"{"version":99,"state":{}}"#, "nonsense", #"{"version":1,"state":{"money":-5}}"#] {
      defaults.set(Data(stored.utf8), forKey: "powerstage.career")
      let career = Career(defaults: defaults)
      XCTAssertEqual(career.cars.count, 1)
      XCTAssertEqual(career.season.number, 1)
      XCTAssertEqual(defaults.data(forKey: "powerstage.career.unread"), Data(stored.utf8))
      career.upgrade(.clutch)
      XCTAssertEqual(Career(defaults: defaults).selected.setup[.clutch], 1)
    }
  }

  func testGivingUpEveryRallyPaysNoSeasonBonus() {
    let career = Career(defaults: defaults)
    let money = career.money
    for _ in career.season.rallies {
      XCTAssertTrue(career.enterRally())
      XCTAssertNotNil(career.retireRally())
    }
    XCTAssertTrue(career.isSeasonOver)
    XCTAssertEqual(career.money, money)
  }

  private struct EditedSave: Codable {
    var version = 1
    var state = CareerState()
  }

  private func store(_ edit: (inout CareerState) -> Void) throws -> Data {
    var save = EditedSave()
    edit(&save.state)
    let data = try JSONEncoder().encode(save)
    defaults.set(data, forKey: "powerstage.career")
    return data
  }

  func testNoSeasonIsADeadEnd() throws {
    _ = try store { ($0.money, $0.rally, $0.unlockedSeason) = (100, 3, 2) }
    let career = Career(defaults: defaults)
    XCTAssertEqual(career.startableSeasons.map(\.number), [1, 2])
    XCTAssertTrue(career.startSeason(2))
    XCTAssertFalse(career.canEnter)
    XCTAssertEqual(career.startableSeasons.map(\.number), [1])
    XCTAssertTrue(career.startSeason(1))
    XCTAssertTrue(career.canEnter)
    XCTAssertTrue(career.startableSeasons.isEmpty)
  }

  func testEditedSavesAreSetAside() throws {
    let edits: [(inout CareerState) -> Void] = [
      { $0.season = .min }, { $0.unlockedSeason = .min }, { $0.season = 2 }, { $0.money = .max }, { $0.points[0] = .max },
      { $0.cars[0].bought[.clutch] = -1 }, { $0.cars[0].damage.engine = 1e30 }, { $0.cars[0].damage.suspension = -1 },
      { $0.progress?.attempts = .max }, { $0.progress?.attempts = -1 }, { $0.progress?.times = [1e30] }, { $0.progress?.damage = CarDamage(engine: -5) },
    ]
    for (index, edit) in edits.enumerated() {
      let data = try store {
        $0.progress = RallyProgress(car: .golf)
        edit(&$0)
      }
      XCTAssertNil(Career(defaults: defaults).progress, "\(index)")
      XCTAssertEqual(defaults.data(forKey: "powerstage.career.unread"), data, "\(index)")
    }
  }

  func testNoSaveHasPaidWithoutTheGoods() throws {
    _ = try store { ($0.money, $0.cars[0].damage) = (20000, CarDamage(engine: 0.5)) }
    let log = try XCTUnwrap(SaveLog(suiteName: suite))
    let career = Career(defaults: log)
    XCTAssertTrue(career.repair(.engine))
    XCTAssertTrue(career.buy(.volvo))
    let states = try log.saves.map { try JSONDecoder().decode(EditedSave.self, from: $0).state }
    XCTAssertEqual(states.map(\.money), [19100, 5100])
    XCTAssertEqual(states.first?.cars[0].damage.engine, 0)
    XCTAssertEqual(states.last?.selected, .volvo)
  }

  func testClosingTheGameKeepsTheDamage() {
    let career = Career(defaults: defaults)
    career.enterRally()
    _ = career.beginStage()
    career.keepDamage(CarDamage(engine: 0.2))
    career.keepDamage(CarDamage(engine: 0.3))
    let loaded = Career(defaults: defaults)
    XCTAssertEqual(loaded.selected.damage, CarDamage(engine: 0.3))
    XCTAssertEqual(loaded.nextPenalty, RESTART_PENALTY)

    career.abandonStage(damage: CarDamage(engine: 0.4))
    XCTAssertEqual(Career(defaults: defaults).selected.damage, CarDamage(engine: 0.4))
    _ = career.beginStage()
    career.keepDamage(CarDamage(engine: 0.1))
    _ = career.finishStage(seconds: 100, damage: CarDamage(engine: 0.2))
    XCTAssertEqual(Career(defaults: defaults).selected.damage.engine, 0.6, accuracy: 1e-9)
  }

  func testRivalsAreSpreadAndSteady() {
    for season in Season.all {
      for (index, rally) in season.rallies.enumerated() {
        for (stage, course) in rally.courses.enumerated() {
          let times = RIVALS.indices.map { rivalSeconds($0, season: season, rally: index, stage: stage, seed: 5) / expectedSeconds(course, rivalCar($0, season)) }
          XCTAssertEqual(times, RIVALS.indices.map { rivalSeconds($0, season: season, rally: index, stage: stage, seed: 5) / expectedSeconds(course, rivalCar($0, season)) })
          XCTAssertGreaterThan(times.min()!, season.rivalPace(in: index) * 0.98)
          XCTAssertLessThan(times.max()!, season.rivalPace(in: index) * 1.075)
        }
      }
    }
  }

  /// A player who starts 1.5 % off a good drive, gains 3.2 % for every ten levels, and spends what is left after saving for the next car.
  private func seeded() throws -> Career {
    let saved = try XCTUnwrap(defaults.data(forKey: "powerstage.career").flatMap { String(data: $0, encoding: .utf8) })
    defaults.set(Data(saved.replacingOccurrences(of: #""seed":\d+"#, with: #""seed":5"#, options: .regularExpression).utf8), forKey: "powerstage.career")
    return Career(defaults: defaults)
  }

  func testProgressIsSteady() throws {
    Career(defaults: defaults).upgrade(.tyres)
    var career = try seeded()
    XCTAssertEqual(career.selected.setup[.tyres], 1)
    var lines: [String] = []
    for season in Season.all {
      if season.number > 1, !career.startSeason(season.number) { return XCTFail("season \(season.number) is locked\n" + lines.joined(separator: "\n")) }
      career = try seeded()
      for index in season.rallies.indices {
        XCTAssertEqual(career.rallyIndex, index)
        let levels = Component.allCases.reduce(0) { $0 + career.selected.setup[$1] }
        let report = try XCTUnwrap(driveRally(career, career.offers.first, share: 1.015 - 0.0032 * Double(levels), damage: CarDamage(engine: 0.03, steering: 0.03, suspension: 0.04)))
        for part in DamagePart.allCases { career.repair(part) }
        let affordable = Component.allCases.filter { (career.price(of: $0) ?? .max) <= career.money }.count
        XCTAssertGreaterThan(affordable, 0, report.name)
        lines.append("career \(season.number) \(report.name): place \(report.position), prize \(report.prize), wins \(report.stageWins), money \(career.money), \(affordable) parts within reach, season \(report.season.map { "\($0.position)" } ?? "-")")
        let next = season.number < Season.all.count ? Season.all[season.number].cars.map(\.price).max()! : 0
        let spare = career.isSeasonOver ? 0 : max(career.money - next * (career.rallyIndex + 1) / (season.rallies.count + 1), career.money / 3)
        var left = spare
        for component in Component.allCases.sorted(by: { (career.price(of: $0) ?? .max) < (career.price(of: $1) ?? .max) }) {
          guard let price = career.price(of: component), price <= left else { continue }
          career.upgrade(component)
          left -= price
        }
      }
      guard season.number < Season.all.count else { continue }
      XCTAssertEqual(career.unlockedSeasons.count, season.number + 1)
      lines.append("career season \(season.number) ends with \(career.money)")
      let car = Season.all[season.number].cars.filter { $0.price <= career.money }.last
      XCTAssertTrue(career.buy(try XCTUnwrap(car, "season \(season.number), money \(career.money)")))
    }
    print(lines.joined(separator: "\n") + "\n")
  }
}
