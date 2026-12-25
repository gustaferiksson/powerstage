import XCTest
@testable import PowerstageCore

/// 2026-12-13, and the days after it.
private let FIRST = 20800

final class DailyTests: XCTestCase {
  func testEveryDayKeepsTheRules() {
    let days = Array(FIRST..<FIRST + 200)
    let roads = concurrentMap(days.count) { Road(Course.daily(days[$0]).road) }
    for (day, road) in zip(days, roads) {
      let course = Course.daily(day)
      XCTAssertEqual(course, Course.daily(day))
      XCTAssertNotEqual(course.stage, Course.daily(day + 1).stage, course.name)
      XCTAssert((2500...4000).contains(road.finishArc), course.name)

      let steepest = stride(from: 0, to: road.zAtArc(road.finishArc), by: 2).map { abs(road.at($0).heading) }.max()!
      XCTAssertLessThan(steepest, 60 * .pi / 180, course.name)

      let turns = road.bends + road.chicanes.flatMap { [$0.entry, $0.exit] }
      for jump in road.jumps {
        let near = turns.filter { $0.end > jump.lip - 200 && $0.start < jump.lip + jump.landing + 150 }
        XCTAssertGreaterThanOrEqual(near.map(\.radius).min()!, 200, course.name)
      }
      if course.stage == .tarmac { XCTAssert(road.jumps.isEmpty && road.chicanes.isEmpty && !road.rails.isEmpty, course.name) }

      let flatOut = road.bends.split { $0.radius < 200 }.map { $0.last!.end - $0.first!.start }.max() ?? 0
      XCTAssertGreaterThan(flatOut, 400, course.name)
    }
    let nights = days.filter { Course.daily($0).isNight }.count
    XCTAssert((35...65).contains(nights), "\(nights)")
    XCTAssertEqual(Set(days.map { Course.daily($0).stage }), [.snow, .sand, .tarmac])
  }

  /// If this fails, every player gets another road than yesterday's version of the game gives, and best times no longer fit.
  func testTheRoadOfADayNeverChanges() {
    XCTAssertEqual([20812, 20813, 20814].map { Course.daily($0).name }, ["tarmac-full-night-day20812", "snow-full-day20813", "sand-full-day20814"])
    var print: UInt64 = 0xcbf29ce484222325
    for day in FIRST..<FIRST + 100 {
      let plan = Course.daily(day).browserRoad
      let numbers = plan.bends.joined() + plan.jumps.flatMap { [Double($0.afterBend), $0.run, $0.height] }
        + plan.chicanes.flatMap { [Double($0.afterBend), $0.run, $0.firstTurn] } + plan.widths.flatMap { [Double($0.fromBend), Double($0.toBend), $0.halfWidth] } + [plan.hills.from, plan.hills.short]
      for number in numbers { print = (print ^ number.bitPattern) &* 0x100000001b3 }
    }
    XCTAssertEqual(print, 3406365888090433875)
  }

  /// The cars take turns, two a day for 30 days. POWERSTAGE_DAYS=365 drives that many days, in the fastest and the slowest car.
  func testAutopilotFinishesInEveryCar() {
    let runs = ProcessInfo.processInfo.environment["POWERSTAGE_DAYS"].flatMap(Int.init).map { days in
      (FIRST..<FIRST + days).flatMap { day in [CarId.yaris, .golf].map { (course: Course.daily(day), car: $0) } }
    } ?? (0..<60).map { (course: Course.daily(FIRST + $0 / 2 * 11), car: CarId.allCases[$0 % CarId.allCases.count]) }
    let results = concurrentMap(runs.count) { index in
      timeStage(Road(runs[index].course.road), runs[index].course.stage, CarSetup(runs[index].car).spec(), DriverPace(CarSetup(runs[index].car).spec(), on: runs[index].course.stage.definition))
    }
    for (run, result) in zip(runs, results) {
      XCTAssertEqual(result.framesOff, 0, "\(run.course.name) \(run.car)")
      XCTAssertLessThan(result.seconds, 240, "\(run.course.name) \(run.car)")
    }
    print("autopilot \(results.count) drives, \(results.map(\.seconds).min()!) to \(results.map(\.seconds).max()!) s")
  }

  func testTheTestDriveIsWhatTheRivalsAreMeasuredBy() {
    let courses = [Course(stage: .sand, length: .half), Course(stage: .ouninpohja, length: .half, isNight: true), Course(stage: .turini, length: .half)]
    let roads = courses.map { Road($0.road) }
    let drives = concurrentMap(courses.count) { testDrive(courses[$0], roads[$0]) }
    for (index, seconds) in [131.67, 119.9, 204.65].enumerated() {
      let drive = drives[index]
      XCTAssertEqual(drive.seconds, seconds, accuracy: 0.01)
      XCTAssertEqual(Double(drive.trail.count), seconds * 12, accuracy: 2)
      XCTAssertEqual(drive.splits.count, Int(roads[index].finishArc / 1000))
    }
  }

  func testOldDaysAreForgotten() throws {
    let suite = "powerstage-daily-tests"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
    try? FileManager.default.removeItem(at: folder)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer {
      defaults.removePersistentDomain(forName: suite)
      try? FileManager.default.removeItem(at: folder)
    }

    let (old, kept, usual) = (Course.daily(FIRST), Course.daily(FIRST + 1), Course(stage: .snow, length: .full))
    let result = RaceResult(total: 100, splits: [40], trail: [])
    let before = Results(defaults: defaults, folder: folder, today: FIRST + 1)
    for course in [old, kept, usual] {
      before.save(course, .yaris, result)
      before.save(course, .golf, result)
    }

    let after = Results(defaults: defaults, folder: folder, today: FIRST + 8)
    for car in [CarId.yaris, .golf] {
      XCTAssertNil(after.best(old, car))
      XCTAssertEqual(after.best(kept, car)?.total, 100)
      XCTAssertEqual(after.best(usual, car)?.total, 100)
    }
    XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).count, 4)
  }

  func testTheDayIsThatOfTheCalendar() {
    let evening = Date(timeIntervalSince1970: 20812 * 86400 - 1800)
    XCTAssertEqual(dayNumber(of: evening, in: TimeZone(secondsFromGMT: 0)!), 20811)
    XCTAssertEqual(dayNumber(of: evening, in: TimeZone(secondsFromGMT: 3600)!), 20812)
    XCTAssertEqual(dayNumber(of: evening, in: TimeZone(secondsFromGMT: -36000)!), 20811)
  }
}
