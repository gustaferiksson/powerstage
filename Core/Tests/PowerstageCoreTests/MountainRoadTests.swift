import XCTest
@testable import PowerstageCore

final class MountainRoadTests: XCTestCase {
  func testAutopilotFinishesInEveryCar() {
    let runs = StageLength.allCases.flatMap { length in CarId.allCases.map { (course: Course(stage: .turini, length: length), car: $0) } }
    let results = concurrentMap(runs.count) { index in
      timeStage(Road(runs[index].course.road), .turini, CarSetup(runs[index].car).spec(), DriverPace(CarSetup(runs[index].car).spec(), on: StageId.turini.definition))
    }
    for (run, result) in zip(runs, results) {
      print("autopilot \(run.course.name) \(run.car) \(result.seconds) s, \(result.framesOff) frames off the road")
      XCTAssertLessThan(result.framesOff, 60, "\(run)")
      XCTAssertLessThan(result.seconds, 500, "\(run)")
    }
  }

  func testStaysOnItsOwnLeg() {
    let road = Road(Course(stage: .turini, length: .full).road)
    for station in stride(from: 0, to: road.finishArc, by: 0.5) {
      for offset in stride(from: -7.0, through: 7, by: 0.5) {
        let place = road.place(station, offset)
        XCTAssertEqual(road.locate(place.x, place.z).row.station, station, accuracy: 12, "\(station) \(offset)")
      }
    }
  }

  func testTheGroundHasNoSteps() {
    let road = Road(Course(stage: .turini, length: .full).road)
    for station in stride(from: 0, to: road.finishArc, by: 1) {
      let heights = stride(from: -45.0, through: 45, by: 0.1).map { offset -> Double in
        let place = road.place(station, offset)
        return road.heightAt(place.x, place.z)
      }
      let highest = zip(heights, heights.dropFirst()).map { abs($1 - $0) }.max()!
      XCTAssertLessThan(highest, 0.45, "\(station)")
    }
  }

  func testNothingStandsOnTheRoad() throws {
    let road = Road(Course(stage: .turini, length: .full).road)
    let (plants, scenery) = (try createPlants(road, .turini), try Scenery(road, .turini))
    let found = concurrentMap(Int(road.finishArc / CHUNK_LENGTH)) { plants.createChunk($0).colliders + scenery.createChunk($0).colliders }
    for collider in found.joined() {
      let place = road.locate(collider.x, collider.z)
      XCTAssertGreaterThan(place.distance - collider.radius, place.row.halfWidth + 1, "\(place.row.station)")
    }
  }

  func testAShortCutIsNotCounted() throws {
    let course = Course(stage: .turini, length: .full)
    let stage = try Stage(.turini, Road(course.road))
    let race = Race(course, stage, nil, hasCountdown: false)
    for _ in 0..<120 { _ = race.update(1.0 / 60, driveAlongRoad(stage.road, stage.vehicle.state)) }
    let honest = race.distance
    stage.vehicle.placeOnRoad(900)
    guard case .shortcut = race.update(1.0 / 60, Controls()) else { return XCTFail("counted") }
    XCTAssertEqual(race.distance, honest, accuracy: 0.01)
    XCTAssertEqual(stage.road.locate(stage.vehicle.state.x, stage.vehicle.state.z).row.arc - START_Z, honest, accuracy: 1)
  }

  func testOnlyTheMountainRoadHasHairpins() {
    for stage in StageId.allCases {
      let hairpins = PaceNotes(Road(Course(stage: stage, length: .full).road)).notes.filter { $0.kind == .hairpinLeft || $0.kind == .hairpinRight }
      XCTAssertEqual(hairpins.isEmpty, stage != .turini, "\(stage)")
    }
  }
}
