import XCTest
@testable import PowerstageCore

final class MappedRoadTests: XCTestCase {
  func testAutopilotFinishesTheMappedRoads() {
    let runs = [StageId.vargasen, .ouninpohja, .frost, .pasture].flatMap { stage in
      StageLength.allCases.flatMap { length in [CarId.golf, .yaris].map { (course: Course(stage: stage, length: length), car: $0) } }
    }
    let results = concurrentMap(runs.count) { index in
      timeStage(Road(runs[index].course.road), runs[index].course.stage, CarSetup(runs[index].car).spec(), DriverPace(CarSetup(runs[index].car).spec(), on: runs[index].course.stage.definition))
    }
    for (run, result) in zip(runs, results) {
      print("autopilot \(run.course.name) \(run.car) \(result.seconds) s, \(result.framesOff) frames off the road")
      XCTAssertEqual(result.framesOff, 0, "\(run)")
      XCTAssertLessThan(result.seconds, 500, "\(run)")
    }
  }

  func testTheLastPaceNoteIsTheFinish() {
    for stage in StageId.allCases {
      let road = Road(Course(stage: stage, length: .half).road)
      let notes = PaceNotes(road)
      XCTAssertEqual(notes.upcoming(road.finishArc - 200).last?.kind, .finish, "\(stage)")
      XCTAssertTrue(notes.upcoming(road.finishArc).isEmpty, "\(stage)")
    }
  }

  func testHalfRoadsKeepTheFamousJump() {
    for stage in [StageId.vargasen, .ouninpohja] {
      let (full, half) = (Road(Course(stage: stage, length: .full).road), Road(Course(stage: stage, length: .half).road))
      let (lip, halfLip) = stage == .vargasen ? (full.jumps.last!.lip, half.jumps.last!.lip) : (full.jumps[0].lip, half.jumps[0].lip)
      for step in stride(from: -250.0, through: 150, by: 10) {
        let (wanted, found) = (full.at(full.zAtArc(lip + step)), half.at(half.zAtArc(halfLip + step)))
        let (wantedLip, foundLip) = (full.at(full.zAtArc(lip)), half.at(half.zAtArc(halfLip)))
        XCTAssertEqual(found.heading, wanted.heading, accuracy: 0.01, "\(stage) \(step)")
        XCTAssertEqual(found.curvature, wanted.curvature, accuracy: 1e-4, "\(stage) \(step)")
        XCTAssertEqual(found.halfWidth, wanted.halfWidth, accuracy: 0.01, "\(stage) \(step)")
        XCTAssertEqual(found.elevation - foundLip.elevation, wanted.elevation - wantedLip.elevation, accuracy: 0.02, "\(stage) \(step)")
      }
    }
  }
}
