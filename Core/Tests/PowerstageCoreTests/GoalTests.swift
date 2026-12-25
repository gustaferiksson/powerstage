import XCTest
@testable import PowerstageCore

final class GoalTests: XCTestCase {
  private let suite = FileManager.default.temporaryDirectory.appendingPathComponent("powerstage.goals.\(UUID().uuidString)").path
  private var defaults: UserDefaults!

  override func setUp() { defaults = UserDefaults(suiteName: suite) }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(atPath: suite + ".plist")
  }

  private func drive(_ career: Career, _ deal: Deal?, share: Double, damage: CarDamage = CarDamage(), restarts: Int = 0) throws -> RallyReport {
    XCTAssertTrue(career.enterRally(deal))
    var report: StageReport?
    for stage in career.nextRally!.courses.indices {
      if stage == 0 { for _ in 0..<restarts { _ = career.beginStage(); career.abandonStage(damage: CarDamage()) } }
      let start = try XCTUnwrap(career.beginStage())
      report = career.finishStage(seconds: expectedSeconds(start.course, start.car) * share, damage: damage)
    }
    return try XCTUnwrap(report?.rally)
  }

  /// Written by the version before goals, in the middle of a rally.
  func testSaveFromBeforeGoalsIsKept() {
    let save = #"{"revision":{"seen":{"device-a":8},"device":"device-a","counter":8},"version":1,"state":{"cars":[{"setup":{"levels":{"tyres":1,"clutch":0},"car":"golf"},"damage":{"steering":0.2,"engine":0.1,"suspension":0.05},"bought":{"clutch":1,"tyres":1}}],"unlockedSeason":1,"selected":"golf","progress":{"car":"golf","times":[100],"damage":{"steering":0,"engine":0.05,"suspension":0},"attempts":1},"points":[0,0,0,0,0,0,0,0],"money":1100,"rally":0,"seed":105006,"season":1}}"#
    defaults.set(Data(save.utf8), forKey: "powerstage.career")
    let career = Career(defaults: defaults)
    XCTAssertEqual(career.money, 1100)
    XCTAssertEqual(career.boughtLevel(of: .clutch), 1)
    XCTAssertEqual(career.progress?.times, [100])
    XCTAssertEqual(career.selected.damage.engine, 0.15, accuracy: 1e-9)
    XCTAssertEqual(career.selected.livery, 0)
    XCTAssertEqual(career.record, DriverRecord())
    XCTAssertNil(defaults.data(forKey: "powerstage.career.unread"))
  }

  func testDealsPayOnlyWhenMet() throws {
    let goals: [(Goal, share: Double, damage: Double, restarts: Int, isMet: Bool)] = [
      (.place(1), 0.8, 0, 0, true), (.place(1), 1.05, 0, 0, false), (.beat(0), 0.8, 0, 0, true), (.beat(0), 1.3, 0, 0, false),
      (.stageWins(2), 0.8, 0, 0, true), (.stageWins(1), 1.3, 0, 0, false), (.lightDamage, 1, 0.03, 0, true), (.lightDamage, 1, 0.05, 0, false),
      (.noRestarts, 1, 0, 0, true), (.noRestarts, 1, 0, 1, false),
    ]
    for (goal, share, damage, restarts, isMet) in goals {
      defaults.removeObject(forKey: "powerstage.career")
      let career = Career(defaults: defaults)
      let money = career.money
      let report = try drive(career, Deal(sponsor: "Test", goal: goal, reward: 777), share: share, damage: CarDamage(engine: damage, steering: damage, suspension: damage), restarts: restarts)
      XCTAssertEqual(report.isDealMet, isMet, "\(goal)")
      let trophies = career.record.figures.keys.reduce(0) { sum, trophy in sum + [500, 1500, 5000].prefix(career.record.level(of: trophy)).reduce(0, +) }
      XCTAssertEqual(career.money - money - report.prize - report.stageWinMoney - trophies, isMet ? 777 : 0, "\(goal)")
    }
  }

  func testOffersAreSteadyAndRetiringPaysNone() {
    let career = Career(defaults: defaults)
    let offers = career.offers
    XCTAssertEqual(offers, career.offers)
    XCTAssertEqual(Set(offers.map(\.sponsor)).count, 3)
    XCTAssertEqual(offers.map(\.reward), offers.map(\.reward).sorted())
    career.enterRally(offers[0])
    _ = career.beginStage()
    let money = career.money
    XCTAssertEqual(Career(defaults: defaults).progress?.deal, offers[0])
    XCTAssertEqual(career.retireRally()?.isDealMet, false)
    XCTAssertEqual(career.money, money)
  }

  func testWinsEarnLiveriesAndTrophies() throws {
    let career = Career(defaults: defaults)
    XCTAssertFalse(career.paint(1))
    let start = try drive(career, nil, share: 0.8)
    XCTAssertEqual(start.position, 1)
    XCTAssertEqual(career.record(of: .golf), { var car = CarRecord(); (car.stages, car.wins, car.rallies) = (3, 3, 1); return car }())
    XCTAssertEqual(career.record.level(of: .rallyWins), 1)
    for livery in 1..<LIVERIES { XCTAssertTrue(career.paint(livery)) }
    XCTAssertFalse(career.paint(LIVERIES))
    XCTAssertEqual(Career(defaults: defaults).selected.livery, 3)
    XCTAssertEqual(career.record(of: .yaris), CarRecord())
  }

  func testStageOfTheDay() {
    let career = Career(defaults: defaults)
    let course = Course(stage: .snow, length: .full)
    func finish(_ day: Int, _ medal: Medal?, _ seconds: Double = 100) -> DailyReport {
      career.finishDaily(day, seconds: seconds, medal: medal, RunFigures(), course, .delta, damage: CarDamage(engine: 0.1))
    }
    XCTAssertEqual(finish(100, nil).money, 300)
    let better = finish(100, .gold, 90)
    XCTAssertEqual(better.money, 1700)
    XCTAssertEqual(better.best, 100)
    XCTAssertEqual(finish(100, .silver, 95).money, 0)
    XCTAssertEqual(career.dailyMedal(on: 100), .gold)
    XCTAssertEqual(career.dailyBest(on: 100), 90)
    XCTAssertEqual(career.record[.daily], 1)
    XCTAssertEqual(career.streak(on: 101), 1)
    XCTAssertEqual(finish(101, nil).streak, 2)
    XCTAssertEqual(career.streak(on: 103), 0)
    XCTAssertEqual(finish(100, .gold).money, 0, "the clock was set back")
    XCTAssertEqual(career.dailyMedal(on: 101), nil)
    let third = finish(102, nil)
    XCTAssertEqual(third.streak, 3)
    XCTAssertEqual(third.news, [.trophy(.streak, level: 1, money: 500)])
    XCTAssertEqual(finish(110, nil).streak, 1)
    XCTAssertEqual(career.record[.streak], 3)
  }

  /// What is shown on the stage must agree with the report after it.
  func testPlaceOnTheRoadAgreesWithTheReport() throws {
    let career = Career(defaults: defaults)
    career.enterRally()
    _ = career.beginStage()
    career.abandonStage(damage: CarDamage())
    let (times, target) = (career.rivalTimes, career.target)
    let start = try XCTUnwrap(career.beginStage())
    let road = Road(start.course.road)
    let stage = try Stage(start.course.stage, road, car: start.spec)
    let chase = Chase(testDrive(start.course, road), road, name: "", target: times[target], rivals: times, penalty: start.penalty)
    let race = Race(start.course, stage, nil, car: start.car, chase: chase, hasCountdown: false)
    var seconds: Double?
    while seconds == nil, race.time < 600 {
      if case .finished(let time, _) = race.update(1.0 / 60, driveAlongRoad(road, stage.vehicle.state)) { seconds = time }
    }
    let gap = try XCTUnwrap(race.gap)
    let report = try XCTUnwrap(career.finishStage(seconds: XCTUnwrap(seconds), damage: race.damage, race.figures))
    XCTAssertEqual(report.penalty, RESTART_PENALTY)
    XCTAssertEqual(race.chase?.place, report.position)
    XCTAssertEqual(gap, report.seconds - times[target], accuracy: 0.3)
    XCTAssertEqual(race.figures.metres, road.finishArc - START_Z, accuracy: 2)
    XCTAssertGreaterThan(race.figures.topSpeed, 60)
  }
}
