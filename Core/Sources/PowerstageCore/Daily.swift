import Foundation

private enum Section { case fast, flowing, tight, jump, chicane }

private let CHARACTERS: (loose: [[Section]], paved: [[Section]]) = (
  loose: [
    [.fast, .flowing, .fast, .jump, .flowing],
    [.tight, .tight, .tight, .tight, .flowing, .fast, .chicane],
    [.fast, .tight, .jump, .flowing, .chicane, .tight],
    [.jump, .jump, .jump, .fast, .tight],
  ],
  paved: [
    [.fast, .flowing, .fast, .tight, .flowing],
    [.tight, .tight, .tight, .tight, .tight, .flowing, .fast],
    [.fast, .tight, .flowing, .tight, .flowing],
    [.fast, .tight, .fast, .tight, .fast],
  ]
)
private let SURFACES: [StageId] = [.snow, .sand, .tarmac]
private let NIGHTS = 0.25
private let LENGTHS = 2600.0...3900
private let CHICANE_LENGTH = 45.0
/// These roads are faster than the drawn ones, so with all their short hills the car would hardly touch the ground.
private let SHORT_HILLS = 0.55
/// How much a hill may curve, per metre, where the car must stay on the ground and elsewhere. At 145 km/h it flies from 0.006.
private let CRESTS = (calm: 0.002, other: 0.006, weight: 5.0, choices: 100)
private let FRAME = 1.0 / 60
private let LONGEST_DRIVE = 600.0

public func dayNumber(of date: Date = Date(), in zone: TimeZone = .current) -> Int {
  Int(floor((date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))) / 86400))
}

/// Never the same two days in a row: an odd day avoids what the even days beside it have.
private func pick(_ count: Int, _ day: Int, _ salt: Int) -> Int {
  let random = randomFrom(day &* 7919 &+ salt)
  if day.isMultiple(of: 2) { return Int(random() * Double(count)) }
  let taken = [pick(count, day - 1, salt), pick(count, day + 1, salt)]
  let free = (0..<count).filter { !taken.contains($0) }
  return free[Int(random() * Double(free.count))]
}

extension Course {
  /// Any change to how the road is made gives every day another road.
  public static func daily(_ day: Int) -> Course {
    Course(stage: SURFACES[pick(SURFACES.count, day, 1)], length: .full, isNight: randomFrom(day &* 7919 &+ 2)() < NIGHTS, day: day)
  }
}

private struct Planner {
  let random: () -> Double
  let isPaved: Bool
  var bends: [[Double]] = []
  var jumps: [(afterBend: Int, run: Double, height: Double)] = []
  var chicanes: [(afterBend: Int, run: Double, firstTurn: Double)] = []
  var widths: [(fromBend: Int, toBend: Int, halfWidth: Double)] = []
  var heading = 0.0

  var layout: (bends: [(start: Double, end: Double)], finish: Double) {
    var (places, arc) = ([(start: Double, end: Double)](), 80.0)
    for bend in bends {
      let sweep = abs(bend[0]) * .pi * bend[1] / 180
      places.append((arc, arc + sweep + min(18, sweep * 0.7)))
      arc = places.last!.end + bend[2]
    }
    return (places, arc + 70)
  }

  var calm: [ClosedRange<Double>] {
    let places = layout.bends
    let corners = bends.indices.dropFirst().filter { bends[$0][1] < 200 && bends[$0 - 1][1] > 200 }.map { places[$0].start }
    return corners.map { $0 - 150...$0 + 30 }
      + chicanes.map { places[$0.afterBend].end + $0.run }.map { $0 - 120...$0 + 30 }
      + jumps.map { places[$0.afterBend].end + $0.run }.map { $0 - 80...$0 + 200 }
  }

  func findHills(_ climb: Double) -> Double {
    let (calm, finish) = (calm, layout.finish)
    let limits = stride(from: 0, to: finish, by: 10).map { arc in calm.contains { $0.contains(arc) } ? (CRESTS.calm, CRESTS.weight) : (CRESTS.other, 1.0) }
    let choices = (0..<CRESTS.choices).map { _ -> (from: Double, trouble: Double) in
      let from = whole(1...9999)
      let heights = stride(from: -5, through: finish + 10, by: 5).map { climb * climbAt($0, (from, SHORT_HILLS)) }
      let trouble = limits.enumerated().reduce(0.0) { sum, place in
        let (index, (limit, weight)) = place
        let crest = (2 * heights[2 * index + 1] - heights[2 * index] - heights[2 * index + 2]) / 25
        let excess = max(0, crest - limit)
        return sum + weight * excess * excess
      }
      return (from, trouble)
    }
    return choices.min { $0.trouble < $1.trouble }!.from
  }

  func whole(_ range: ClosedRange<Double>) -> Double {
    range.lowerBound + floor(random() * (range.upperBound - range.lowerBound + 1))
  }

  mutating func bend(to headings: ClosedRange<Double>, radius: ClosedRange<Double>, straight: Double, most: Double = 110) {
    let side = heading == 0 ? (random() < 0.5 ? 1.0 : -1) : -jsSign(heading)
    let turn = min(most, whole(headings) + abs(heading))
    let degrees = side * (turn >= 70 && random() < 0.25 ? jsRound(turn * 0.45) : turn)
    bends.append([degrees, whole(radius), straight])
    heading += degrees
  }

  mutating func add(_ section: Section) {
    let first = bends.count
    switch section {
    case .fast:
      for _ in 0..<Int(whole(3...4)) { bend(to: 12...20, radius: 220...320, straight: whole(55...80), most: 40) }
      if !isPaved { widths.append((first, bends.count - 1, 4.3)) }
    case .flowing:
      for _ in 0..<Int(whole(3...5)) { bend(to: 15...45, radius: 60...130, straight: whole(20...50)) }
      if !isPaved { widths.append((first, bends.count - 1, [3, 3.7, 4.6][Int(random() * 3)])) }
    case .tight:
      for _ in 0..<Int(whole(3...5)) { bend(to: 25...55, radius: random() < 0.5 ? 17...28 : 30...50, straight: whole(10...45)) }
      if !isPaved { widths.append((first, bends.count - 1, [3.1, 3.7, 4.7][Int(random() * 3)])) }
    case .jump:
      let run = whole(28...40)
      bend(to: 12...20, radius: 220...320, straight: whole(40...60), most: 40)
      bend(to: 12...20, radius: 220...320, straight: run + whole(100...120), most: 40)
      jumps.append((bends.count - 1, run, whole(17...26) / 20))
      bend(to: 12...20, radius: 220...320, straight: whole(40...60), most: 40)
      widths.append((first, bends.count - 1, 4.7))
    case .chicane:
      let run = whole(28...54)
      bend(to: 15...45, radius: 60...100, straight: run + CHICANE_LENGTH + whole(35...60))
      chicanes.append((bends.count - 1, run, heading > 0 ? -1 : 1))
      widths.append((first, first, 4.7))
    }
    if isPaved { widths += (first..<bends.count).filter { bends[$0][1] < 23 }.map { ($0, $0, 4.3) } }
  }
}

func dailyRoad(_ day: Int, _ stage: StageId) -> RoadPlan {
  let definition = stage.definition
  let random = randomFrom(day &* 7919 &+ 3)
  let characters = definition.isPaved ? CHARACTERS.paved : CHARACTERS.loose
  let sections = characters[pick(characters.count, day, 4)]
  var planner = Planner(random: random, isPaved: definition.isPaved)
  while !LENGTHS.contains(planner.layout.finish) {
    planner = Planner(random: random, isPaved: definition.isPaved)
    for (section, _) in sections.map({ ($0, random()) }).sorted(by: { $0.1 < $1.1 }) { planner.add(section) }
  }
  return RoadPlan(
    bends: planner.bends, jumps: planner.jumps, chicanes: planner.chicanes, widths: planner.widths,
    rails: definition.road.rails, relief: definition.road.relief, hills: (planner.findHills(definition.road.relief.climb), SHORT_HILLS)
  )
}

public struct TestDrive: Sendable {
  public let seconds: Double
  public let splits: [Double]
  public let trail: [CarPose]
}

public func testDrive(_ course: Course, _ road: Road) -> TestDrive {
  let vehicle = Vehicle(road: road, stage: course.stage.definition, spec: CarSetup(.yaris).spec())
  var recorder = Recorder(vehicle.state)
  var splits: [Double] = []
  var time = 0.0
  while time < LONGEST_DRIVE {
    vehicle.update(FRAME, driveAlongRoad(road, vehicle.state), [])
    time += FRAME
    recorder.record(time, vehicle.state)
    let arc = road.locate(vehicle.state.x, vehicle.state.z).row.arc
    if arc >= road.finishArc { break }
    if arc >= Double(splits.count + 1) * 1000 { splits.append(time) }
  }
  return TestDrive(seconds: time, splits: splits, trail: recorder.trail)
}
