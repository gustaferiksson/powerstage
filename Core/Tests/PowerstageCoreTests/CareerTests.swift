import XCTest
@testable import PowerstageCore

final class CareerTests: XCTestCase {
  private var defaults: UserDefaults!
  /// A path keeps the file out of the preferences folder.
  private let suite = FileManager.default.temporaryDirectory.appendingPathComponent("powerstage.career.\(UUID().uuidString)").path

  override func setUp() { defaults = UserDefaults(suiteName: suite) }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(atPath: suite + ".plist")
  }

  /// Drives the rally in `share` of the time that a good drive in a standard car takes.
  @discardableResult
  private func driveRally(_ career: Career, share: Double, damage: CarDamage = CarDamage()) -> RallyReport? {
    XCTAssertTrue(career.enterRally())
    var report: StageReport?
    for _ in career.nextRally?.courses ?? [] {
      guard let start = career.beginStage() else { return nil }
      report = career.finishStage(seconds: expectedSeconds(start.course, start.car) * share, damage: damage)
    }
    return report?.rally
  }

  func testRallyFromStartToFinish() throws {
    let career = Career(defaults: defaults)
    XCTAssertEqual(career.selected.setup.car, .golf)
    let (money, rally) = (career.money, try XCTUnwrap(career.nextRally))
    XCTAssertTrue(career.enterRally())
    XCTAssertFalse(career.enterRally())
    XCTAssertFalse(career.select(.golf))
    for (index, course) in rally.courses.enumerated() {
      let start = try XCTUnwrap(career.beginStage())
      XCTAssertEqual(start.course, course)
      XCTAssertEqual(start.penalty, 0)
      let report = try XCTUnwrap(career.finishStage(seconds: 60, damage: CarDamage()))
      XCTAssertEqual(report.standings.map(\.position), Array(1...8))
      XCTAssertEqual(report.standings.map(\.total), report.standings.map(\.total).sorted())
      XCTAssertEqual(report.position, 1)
      XCTAssertEqual(report.rally != nil, index == rally.courses.count - 1)
      guard let end = report.rally else { continue }
      XCTAssertEqual([end.position, end.points, end.stageWins, end.prize], [1, 10, rally.courses.count, career.season.prize(position: 1)])
      XCTAssertEqual(career.money, money + end.prize + end.stageWinMoney)
    }
    XCTAssertNil(career.progress)
    XCTAssertEqual(career.rallyIndex, 1)
    XCTAssertEqual(career.championship.first?.points, 10)
    XCTAssertEqual(career.championship.map(\.points).reduce(0, +), POINTS.reduce(0, +))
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

  func testRivalsAreSpreadAndSteady() {
    for season in Season.all {
      for (index, rally) in season.rallies.enumerated() {
        for (stage, course) in rally.courses.enumerated() {
          let times = RIVALS.indices.map { rivalSeconds($0, season: season, rally: index, stage: stage, seed: 5) / expectedSeconds(course, rivalCar($0, season)) }
          XCTAssertEqual(times, RIVALS.indices.map { rivalSeconds($0, season: season, rally: index, stage: stage, seed: 5) / expectedSeconds(course, rivalCar($0, season)) })
          XCTAssertGreaterThan(times.min()!, season.rivalPace * 0.98)
          XCTAssertLessThan(times.max()!, season.rivalPace * 1.075)
        }
      }
    }
  }

  /// A player who starts 2 % off a good drive, gains 1.6 % for every ten levels, and spends what is left after saving for the next car.
  func testProgressIsSteady() throws {
    Career(defaults: defaults).upgrade(.tyres)
    let saved = try XCTUnwrap(defaults.data(forKey: "powerstage.career").flatMap { String(data: $0, encoding: .utf8) })
    defaults.set(Data(saved.replacingOccurrences(of: #""seed":\d+"#, with: #""seed":5"#, options: .regularExpression).utf8), forKey: "powerstage.career")
    let career = Career(defaults: defaults)
    XCTAssertEqual(career.selected.setup[.tyres], 1)
    var lines: [String] = []
    for season in Season.all {
      if season.number > 1, !career.startSeason(season.number) { return XCTFail("season \(season.number) is locked\n" + lines.joined(separator: "\n")) }
      for index in season.rallies.indices {
        XCTAssertEqual(career.rallyIndex, index)
        let levels = Component.allCases.reduce(0) { $0 + career.selected.setup[$1] }
        let report = try XCTUnwrap(driveRally(career, share: 1.02 - 0.0016 * Double(levels), damage: CarDamage(engine: 0.03, steering: 0.03, suspension: 0.04)))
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
