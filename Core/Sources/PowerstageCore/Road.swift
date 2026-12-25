import Foundation

public let ROAD_HALF_WIDTH = 3.7

private let LEAD = 300.0
private let LEAD_IN = 80.0
private let RUN_OFF = 1100.0
private let FINISH_STRAIGHT = 70.0
private let Z_STEP = 0.5
private let ARC_STEP = 0.1
private let SURVEY = (step: 5.0, entryRadius: 90.0, gentlest: 25, leastTurn: 0.14)
private let CELL = 8.0
private let SIDE_ROOM = 470.0
private let WIDTH_FADE = 22.0
private let NARROWEST = 2.9
private let WIDEST = 5.2
private let CORNER_BANKS = (gentlest: 130.0, sharpest: 18.0, run: 20.0, fade: 12.0, outside: 0.65)
private let OPEN_GROUND = 24.0
private let VALLEY_SIDE = -1.0
let RAIL_GAP = 1.4
private let ICE_FADE = 14.0
/// A wall stands where the land 14 m beside the road is this much lower, sooner on the outside of a bend, and not around the inside of a hairpin.
private let PARAPET = (drop: 5.5, leastDrop: 2.5, bend: 90.0, inside: 25.0, gap: 14.0, shortest: 14.0)

@inline(__always) private func lattice(_ x: Int32, _ y: Int32) -> Double {
  let a = x &* 374761393 &+ y &* 668265263
  let b = (a ^ Int32(bitPattern: UInt32(bitPattern: a) >> 13)) &* 1274126177
  return Double(UInt32(bitPattern: b) ^ (UInt32(bitPattern: b) >> 16)) / 2147483648 - 1
}

public func noise(_ x: Double, _ y: Double) -> Double {
  let (floorX, floorY) = (floor(x), floor(y))
  let (xi, yi) = (Int32(floorX), Int32(floorY))
  let fx = x - floorX
  let fy = y - floorY
  let u = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
  let v = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
  let top = lattice(xi, yi) * (1 - u) + lattice(xi + 1, yi) * u
  let bottom = lattice(xi, yi + 1) * (1 - u) + lattice(xi + 1, yi + 1) * u
  return top * (1 - v) + bottom * v
}

public func smoothstep(_ from: Double, _ to: Double, _ value: Double) -> Double {
  let t = min(1, max(0, (value - from) / (to - from)))
  return t * t * (3 - 2 * t)
}

public struct Relief {
  let climb: Double
  var bank: Double
  var cornerCut: Double
  let rolling: Double
  let hills: Double
  let dunes: Double
  let hillside: Double
  var ditch = 0.0
}

struct Survey {
  let startHeading: Double
  let heightStep: Double
  // Every 5 m of arc, in 1/10000 per metre, positive is left.
  let curvatures: [Int]
  // Metres above the start.
  let heights: [Double]

  /// The part between two distances, which must be multiples of heightStep.
  func cut(_ from: Double, _ to: Double) -> Survey {
    let (first, last) = (Int(from / SURVEY.step), Int(to / SURVEY.step))
    let before = curvatures[...first]
    let turned = Double(2 * before.reduce(0, +) - before.first! - before.last!) / 20000 * SURVEY.step
    return Survey(
      startHeading: startHeading + turned * 180 / .pi,
      heightStep: heightStep,
      curvatures: Array(curvatures[first...last]),
      heights: Array(heights[Int(from / heightStep)...Int(to / heightStep)])
    )
  }
}

/// A road from a survey, with what is placed on it by hand. All distances are metres from the start of the survey.
struct MappedRoad {
  let survey: Survey
  let jumps: [(at: Double, height: Double)]
  let widths: [(from: Double, to: Double, halfWidth: Double)]
  let fields: [(from: Double, to: Double)]
  let crowds: [Double]
  var yellowHouse: (at: Double, offset: Double)?
  let half: (from: Double, to: Double)
  var mountain: Mountain?

  var halved: MappedRoad {
    let (start, end) = half
    if mountain != nil {
      var next = self
      next.mountain!.stretch = half
      return next
    }
    return MappedRoad(
      survey: survey.cut(start, end),
      jumps: jumps.filter { $0.at > start && $0.at < end }.map { ($0.at - start, $0.height) },
      widths: widths.filter { $0.to > start && $0.from < end }.map { ($0.from - start, $0.to - start, $0.halfWidth) },
      fields: fields.map { ($0.from - start, $0.to - start) },
      crowds: crowds.map { $0 - start },
      yellowHouse: yellowHouse.map { ($0.at - start, $0.offset) },
      half: (0, end - start)
    )
  }
}

public struct RoadPlan {
  // Degrees of turn (positive is left), radius, straight after it.
  let bends: [[Double]]
  let jumps: [(afterBend: Int, run: Double, height: Double)]
  let chicanes: [(afterBend: Int, run: Double, firstTurn: Double)]
  var widths: [(fromBend: Int, toBend: Int, halfWidth: Double)]
  /// How much of the extra width in corners there is.
  var cornerWidening = 1.0
  var hasPoles = true
  let rails: (valley: Double, hillside: Double)
  var relief: Relief
  var woodland = 0.0
  var mapped: MappedRoad?
  /// Another place in the noise, for other hills along the road, and how much of the short ones there is.
  var hills = (from: 0.0, short: 1.0)
}

public struct Bend {
  public let start: Double
  public let end: Double
  public let middle: Double
  public let sign: Double
  public let radius: Double
}

public struct Jump {
  public let lip: Double
  public let height: Double
  public let ramp: Double
  public let landing: Double
}

public struct Chicane {
  public let entry: Bend
  public let exit: Bend
}

public struct Rail {
  public let start: Double
  public let end: Double
  public let side: Double
}

private let CHICANE = (degrees: 40.0, radius: 18.0, gap: 2.0)
private let LIP_ROUNDING = [-1.2, -0.6, 0, 0.6, 1.2]

func climbAt(_ arc: Double, _ hills: (from: Double, short: Double)) -> Double {
  15 * noise(arc / 270, hills.from + 21.5) + hills.short * 4 * noise(arc / 95, hills.from + 29.5) + hills.short * 1.5 * noise(arc / 41, hills.from + 37.5)
}

private func liftAt(_ arc: Double, _ jumps: [Jump]) -> Double {
  guard let jump = jumps.first(where: { arc > $0.lip - $0.ramp - 5 && arc < $0.lip + $0.landing + 50 }) else { return 0 }
  let (height, ramp, landing) = (jump.height, jump.ramp, jump.landing)
  let lift = LIP_ROUNDING.reduce(0) { sum, shift in
    let past = arc + shift - jump.lip
    let slope = max(0, 1 + min(0, past) / ramp)
    return sum + height * (slope * slope - 1.5 * smoothstep(0, landing, past) + 0.5 * smoothstep(landing, landing + 45, past))
  }
  return lift / Double(LIP_ROUNDING.count)
}

private func widthAt(_ arc: Double, turns: [Bend], widths: [(from: Double, to: Double, halfWidth: Double)], cornerWidening: Double) -> Double {
  func within(_ start: Double, _ end: Double) -> Double {
    smoothstep(start - WIDTH_FADE, start, arc) * smoothstep(end + WIDTH_FADE, end, arc)
  }
  let section = widths.reduce(0) { $0 + ($1.halfWidth - ROAD_HALF_WIDTH) * within($1.from, $1.to) }
  var corner = 0.0
  var tightness = 0.0
  for turn in turns {
    let presence = within(turn.start, turn.end)
    corner = max(corner, (0.5 + 0.6 * smoothstep(50, 20, turn.radius)) * presence * cornerWidening)
    tightness = max(tightness, smoothstep(50, 25, turn.radius) * presence)
  }
  let narrowing = min(0, section) * (1 - tightness)
  return max(NARROWEST, min(WIDEST, ROAD_HALF_WIDTH + max(0, section) + narrowing + corner * (1 + 0.8 * narrowing)))
}

private func bankAt(_ arc: Double, turns: [Bend], side: Double, cornerCut: Double) -> Double {
  let (gentlest, sharpest, run, fade, outside) = CORNER_BANKS
  func within(_ from: Double, _ to: Double) -> Double {
    smoothstep(from - fade, from, arc) * smoothstep(to + fade, to, arc)
  }
  let cut = turns.reduce(0.0) { deepest, turn in
    let sharpness = max(0, min(1, (gentlest - turn.radius) / (gentlest - sharpest)))
    if turn.sign == side { return max(deepest, sharpness * within(turn.start, turn.end)) }
    return max(deepest, sharpness * outside * max(within(turn.start - run, turn.start), within(turn.end, turn.end + run)))
  }
  return 1 - cornerCut * cut
}

private struct RoadTable {
  var x = [0.0]
  /// Empty on a road that follows z.
  var z: [Double] = []
  var heading = [0.0]
  var curvature = [0.0]
  var arc = [-LEAD]
}

private struct RoadTracer {
  var table = RoadTable()
  var x = 0.0
  var z = -LEAD
  var heading = 0.0
  var arc = -LEAD

  mutating func walk(_ length: Double, _ curvatureAt: (Double) -> Double = { _ in 0 }) {
    let steps = Int(jsRound(length / ARC_STEP))
    for step in 0..<steps {
      let curvature = curvatureAt((Double(step) + 0.5) * ARC_STEP)
      let middle = heading + curvature * ARC_STEP / 2
      let before = z
      heading += curvature * ARC_STEP
      x += sin(middle) * ARC_STEP
      z += cos(middle) * ARC_STEP
      arc += ARC_STEP
      let next = Double(table.x.count) * Z_STEP - LEAD
      if z < next { continue }
      let share = (z - next) / (z - before)
      table.x.append(x - sin(middle) * ARC_STEP * share)
      table.heading.append(heading - curvature * ARC_STEP * share)
      table.curvature.append(curvature)
      table.arc.append(arc - ARC_STEP * share)
    }
  }

  @discardableResult
  mutating func turn(_ degrees: Double, _ radius: Double) -> Bend {
    let sign = jsSign(degrees)
    let sweep = abs(degrees) * .pi * radius / 180
    let ease = min(18, sweep * 0.7)
    let length = sweep + ease
    let start = arc
    walk(length) { along in sign / radius * smoothstep(0, ease, along) * smoothstep(length, length - ease, along) }
    return Bend(start: start + ease * 0.4, end: arc - ease * 0.5, middle: start + length / 2, sign: sign, radius: radius)
  }
}

private func surveyBends(_ curvatures: [Int], from start: Double) -> [Bend] {
  var bends: [Bend] = []
  var index = 0
  while index < curvatures.count {
    let first = index
    let sign = curvatures[first].signum()
    index += 1
    if curvatures[first] * sign < SURVEY.gentlest { continue }
    while index < curvatures.count, curvatures[index] * sign >= SURVEY.gentlest { index += 1 }

    let run = curvatures[first..<index].map { Double(abs($0)) / 10000 }
    if run.reduce(0, +) * SURVEY.step < SURVEY.leastTurn { continue }
    let (from, to) = (start + Double(first) * SURVEY.step, start + Double(index - 1) * SURVEY.step)
    bends.append(Bend(start: from, end: to, middle: (from + to) / 2, sign: Double(sign), radius: 1 / run.max()!))
  }
  return bends
}

private func between(_ values: [Double], _ place: Double) -> Double {
  let held = max(0, min(Double(values.count - 1), place))
  let index = min(values.count - 2, Int(held))
  return values[index] + (values[index + 1] - values[index]) * (held - Double(index))
}

func smoothly(_ values: [Double], _ place: Double) -> Double {
  let held = max(0, min(Double(values.count - 1), place))
  let index = Int(held)
  let t = held - Double(index)
  func value(_ step: Int) -> Double { values[max(0, min(values.count - 1, index + step))] }
  let (before, after) = (value(-1) * pow(1 - t, 3), value(2) * pow(t, 3))
  let here = value(0) * (3 * t * t * t - 6 * t * t + 4)
  let next = value(1) * (3 * t * (1 + t - t * t) + 1)
  return (before + here + next + after) / 6
}

private func traceRoad(_ plan: RoadPlan) -> (table: RoadTable, bends: [Bend], chicanes: [Chicane], surveyStart: Double, finishArc: Double) {
  var pen = RoadTracer()
  pen.walk(LEAD + LEAD_IN)
  var bends: [Bend] = []
  var chicanes: [Chicane] = []
  var surveyStart = 0.0
  if let survey = plan.mapped?.survey {
    let entry = pen.turn(survey.startHeading, SURVEY.entryRadius)
    surveyStart = pen.arc
    bends = [entry] + surveyBends(survey.curvatures, from: surveyStart)
    let curvatures = survey.curvatures.map { Double($0) / 10000 }
    pen.walk(Double(curvatures.count - 1) * SURVEY.step) { between(curvatures, $0 / SURVEY.step) }
  }
  for entry in plan.bends {
    bends.append(pen.turn(entry[0], entry[1]))
    guard let chicane = plan.chicanes.first(where: { $0.afterBend == bends.count - 1 }) else {
      pen.walk(entry[2])
      continue
    }
    let from = pen.arc
    pen.walk(chicane.run)
    let first = pen.turn(chicane.firstTurn * CHICANE.degrees, CHICANE.radius)
    pen.walk(CHICANE.gap)
    chicanes.append(Chicane(entry: first, exit: pen.turn(-chicane.firstTurn * CHICANE.degrees, CHICANE.radius)))
    pen.walk(entry[2] - (pen.arc - from))
  }
  pen.walk(FINISH_STRAIGHT)
  let finishArc = pen.arc
  pen.walk(60)
  if abs(pen.heading) > 0.01 { pen.turn(-pen.heading * 180 / .pi, 90) }
  pen.walk(RUN_OFF)
  return (pen.table, bends, chicanes, surveyStart, finishArc)
}

/// Every 0.5 m of the road itself, with the real road before the start and after the finish. The survey starts LEAD before the place that has x and z 0.
private func traceMountainRoad(_ survey: Survey, _ stretch: (from: Double, to: Double)) -> (table: RoadTable, bends: [Bend], chicanes: [Chicane], surveyStart: Double, finishArc: Double) {
  let curvatures = survey.curvatures.map { Double($0) / 10000 }
  let count = Int(Double(curvatures.count - 1) * SURVEY.step / Z_STEP)
  let parts = Int(jsRound(Z_STEP / ARC_STEP))
  var (x, z, heading) = (0.0, 0.0, survey.startHeading * .pi / 180)
  var table = RoadTable(x: [], z: [], heading: [], curvature: [], arc: [])
  for index in 0...count {
    let along = Double(index) * Z_STEP
    table.x.append(x)
    table.z.append(z)
    table.heading.append(heading)
    table.curvature.append(between(curvatures, along / SURVEY.step))
    table.arc.append(along - stretch.from)
    for part in 0..<parts {
      let curvature = between(curvatures, (along + (Double(part) + 0.5) * ARC_STEP) / SURVEY.step)
      let middle = heading + curvature * ARC_STEP / 2
      heading += curvature * ARC_STEP
      x += sin(middle) * ARC_STEP
      z += cos(middle) * ARC_STEP
    }
  }
  let origin = Int(LEAD / Z_STEP)
  let (originX, originZ) = (table.x[origin], table.z[origin])
  let unused = Int((stretch.from - LEAD) / Z_STEP)
  table.x = table.x.dropFirst(unused).map { $0 - originX }
  table.z = table.z.dropFirst(unused).map { $0 - originZ }
  table.heading.removeFirst(unused)
  table.curvature.removeFirst(unused)
  table.arc.removeFirst(unused)
  let bends = surveyBends(survey.curvatures, from: -stretch.from).filter { $0.start > table.arc[0] }
  return (table, bends, [], -stretch.from, stretch.to - stretch.from)
}

/// The runs of the road, as indexes of its table, that need a wall. Short gaps are closed and short walls left out.
private func findParapets(_ isSteep: [Bool]) -> [(Int, Int)] {
  var runs: [(from: Int, to: Int)] = []
  for index in isSteep.indices where isSteep[index] {
    if let last = runs.last, Double(index - last.to) * Z_STEP < PARAPET.gap { runs[runs.count - 1].to = index } else { runs.append((index, index)) }
  }
  return runs.filter { Double($0.to - $0.from) * Z_STEP > PARAPET.shortest }
}

private struct NearestGrid {
  let lowX: Double
  let columns: Int
  let rows: Int
  private var nearest: [Float]

  init(_ xs: [Double]) {
    let lowX = xs.min()! - SIDE_ROOM
    let columns = Int(ceil((xs.max()! + SIDE_ROOM - lowX) / CELL))
    let rows = Int(ceil(Double(xs.count) * Z_STEP / CELL))
    let count = columns * rows
    var nearest = (0..<count).map { Float((Double($0 / columns) + 0.5) * CELL - LEAD) }

    nearest.withUnsafeMutableBufferPointer { cells in
      func distance(_ candidate: Double, _ x: Double, _ z: Double) -> Double {
        let index = Int(max(0, min(Double(xs.count - 1), jsRound((candidate + LEAD) / Z_STEP))))
        return hypot(xs[index] - x, candidate - z)
      }
      func visit(_ cell: Int, _ offsets: [Int]) {
        let x = (Double(cell % columns) + 0.5) * CELL + lowX
        let z = (Double(cell / columns) + 0.5) * CELL - LEAD
        var best = distance(Double(cells[cell]), x, z)
        for offset in offsets where cell + offset >= 0 && cell + offset < count {
          let candidate = Double(cells[cell + offset])
          let far = distance(candidate, x, z)
          if far >= best { continue }
          best = far
          cells[cell] = Float(candidate)
        }
      }
      let (before, after) = ([-1, -columns, -columns - 1, -columns + 1], [1, columns, columns + 1, columns - 1])
      for _ in 0..<2 {
        for cell in 0..<count { visit(cell, before) }
        for cell in (0..<count).reversed() { visit(cell, after) }
      }
    }
    (self.lowX, self.columns, self.rows, self.nearest) = (lowX, columns, rows, nearest)
  }

  func z(_ x: Double, _ z: Double) -> Double {
    let column = max(0, min(columns - 1, Int(floor((x - lowX) / CELL))))
    let row = Int(floor((z + LEAD) / CELL))
    return row < 0 || row >= rows ? z : Double(nearest[row * columns + column])
  }
}

public struct RoadRow {
  /// Where this is on the road: z on a road that follows z, the arc on a mountain road. Every z that names a place on the road is a station.
  public let station: Double
  public let z: Double
  public let x: Double
  public let heading: Double
  public let curvature: Double
  public let cos: Double
  public let sin: Double
  public let arc: Double
  public let elevation: Double
  public let halfWidth: Double
  let leftBank: Double
  let rightBank: Double
  public let camber: Double
  /// How much of the grip is lost to ice and snow on the road.
  let ice: Double
}

public struct RoadPlace {
  public let row: RoadRow
  public let offset: Double
  public let distance: Double
}

public final class Road {
  public let bends: [Bend]
  public let jumps: [Jump]
  public let chicanes: [Chicane]
  public let rails: [Rail]
  public let finishArc: Double
  let crowds: [Double]
  let hasPoles: Bool
  let yellowHouse: (arc: Double, offset: Double)?
  private let fields: [(from: Double, to: Double)]
  private let woodland: Double
  private let relief: Relief
  private let table: RoadTable
  private let nearest: NearestGrid?
  let ground: MountainGround?
  private let ice: [Double]
  private var line: DrivingLine?
  private let elevations: [Double]
  private let halfWidths: [Double]
  private let leftBanks: [Double]
  private let rightBanks: [Double]
  private let last: Int

  public init(_ plan: RoadPlan) {
    let relief = plan.relief
    let mapped = plan.mapped
    let mountain = mapped?.mountain
    let (table, bends, chicanes, surveyStart, finishArc) = mountain.map { traceMountainRoad(mapped!.survey, $0.stretch) } ?? traceRoad(plan)
    let lips = plan.jumps.map { (bends[$0.afterBend].end + $0.run, $0.height) } + (mapped?.jumps ?? []).map { (surveyStart + $0.at, $0.height) }
    let jumps = lips.map { Jump(lip: $0, height: $1, ramp: 10 + 10 * $1, landing: 16 + 14 * $1) }
    let widths = plan.widths.map { (bends[$0.fromBend].middle, bends[$0.toBend].middle, $0.halfWidth) }
      + (mapped?.widths ?? []).map { (surveyStart + $0.from, surveyStart + $0.to, $0.halfWidth) }
    let turns = bends + chicanes.flatMap { [$0.entry, $0.exit] }
    (self.table, self.bends, self.chicanes, self.finishArc) = (table, bends, chicanes, finishArc)
    (self.relief, self.jumps, woodland, hasPoles) = (relief, jumps, plan.woodland, plan.hasPoles)
    fields = (mapped?.fields ?? []).map { (surveyStart + $0.from, surveyStart + $0.to) }
    crowds = (mapped?.crowds ?? []).map { surveyStart + $0 }
    yellowHouse = mapped?.yellowHouse.map { (surveyStart + $0.at, $0.offset) }
    let halfWidths = table.arc.map { widthAt($0, turns: turns, widths: widths, cornerWidening: plan.cornerWidening) }
    leftBanks = table.arc.map { bankAt($0, turns: turns, side: 1, cornerCut: relief.cornerCut) }
    rightBanks = table.arc.map { bankAt($0, turns: turns, side: -1, cornerCut: relief.cornerCut) }
    last = table.x.count - 2
    let elevations = table.arc.map { arc in
      if let survey = mapped?.survey { return smoothly(survey.heights, (arc - surveyStart) / survey.heightStep) + liftAt(arc, jumps) }
      return relief.climb * climbAt(arc, plan.hills) + liftAt(arc, jumps)
    }
    (self.halfWidths, self.elevations) = (halfWidths, elevations)
    guard let mountain else {
      (nearest, ground, ice) = (NearestGrid(table.x), nil, table.x.map { _ in 0 })
      rails = bends
        .filter { $0.radius <= ($0.sign == -VALLEY_SIDE ? plan.rails.valley : plan.rails.hillside) }
        .map { Rail(start: $0.start - 8, end: $0.end + 8, side: -$0.sign) }
      line = DrivingLine(length: finishArc + 60) { at(zAtArc($0)) }
      return
    }
    let ground = MountainGround(mountain, stations: (-LEAD, Z_STEP), xs: table.x, zs: table.z, elevations: elevations, surveyStart: surveyStart)
    (nearest, self.ground) = (nil, ground)
    ice = table.arc.map { arc in
      mountain.ice.reduce(0) { max($0, $1.amount * smoothstep($1.from - ICE_FADE, $1.from, arc - surveyStart) * smoothstep($1.to + ICE_FADE, $1.to, arc - surveyStart)) }
    }
    rails = [-1.0, 1].flatMap { side in
      findParapets(table.x.indices.map { index in
        let (across, curvature) = (side * 14, table.curvature[index] * side)
        let drop = elevations[index] - ground.at(table.x[index] + across * cos(table.heading[index]), table.z[index] - across * sin(table.heading[index]))
        return curvature < 1 / PARAPET.inside && drop > (curvature < -1 / PARAPET.bend ? PARAPET.leastDrop : PARAPET.drop)
      }).map { Rail(start: table.arc[$0], end: table.arc[$1], side: side) }
    }
  }

  /// Metres to the side of the middle.
  func drivingLine(at arc: Double) -> Double { line?.at(arc) ?? 0 }

  public func at(_ z: Double) -> RoadRow {
    let place = (z + LEAD) / Z_STEP
    let index = Int(max(0, min(Double(last), floor(place))))
    let t = max(0, min(1, place - Double(index)))
    @inline(__always) func between(_ values: [Double]) -> Double { values[index] + (values[index + 1] - values[index]) * t }
    let heading = between(table.heading)
    let curvature = between(table.curvature)
    return RoadRow(
      station: z,
      z: table.z.isEmpty ? z : between(table.z),
      x: between(table.x),
      heading: heading,
      curvature: curvature,
      cos: Foundation.cos(heading),
      sin: Foundation.sin(heading),
      arc: between(table.arc) + (place - Double(index) - t) * Z_STEP,
      elevation: between(elevations),
      halfWidth: between(halfWidths),
      leftBank: between(leftBanks),
      rightBank: between(rightBanks),
      camber: max(-0.07, min(0.07, curvature * 2.4)),
      ice: between(ice)
    )
  }

  /// The station to ask the world for when a car is at a place.
  public func stationNear(_ x: Double, _ z: Double) -> Double { ground == nil ? z : locate(x, z).row.station }

  /// The first and last station that the road is drawn for.
  var stations: ClosedRange<Double> { table.arc[0]...table.arc[last] }

  /// How much the station grows with a metre of road.
  func advance(_ row: RoadRow) -> Double { ground == nil ? row.cos : 1 }

  public func zAtArc(_ arc: Double) -> Double {
    var (low, high) = (0, last + 1)
    while high - low > 1 {
      let middle = (low + high) >> 1
      if table.arc[middle] <= arc { low = middle } else { high = middle }
    }
    let share = (arc - table.arc[low]) / (table.arc[high] - table.arc[low])
    return (Double(low) + share) * Z_STEP - LEAD
  }

  public func locate(_ x: Double, _ z: Double) -> RoadPlace {
    var row = at(ground?.station(x, z) ?? nearest!.z(x, z))
    for _ in 0..<(ground == nil ? 4 : 8) {
      let along = (x - row.x) * row.sin + (z - row.z) * row.cos
      if abs(along) < 0.01 { break }
      let offset = (x - row.x) * row.cos - (z - row.z) * row.sin
      let move = along * advance(row) / max(0.4, 1 - row.curvature * offset)
      row = at(row.station + max(-10, min(10, move)))
    }
    let offset = (x - row.x) * row.cos - (z - row.z) * row.sin
    return RoadPlace(row: row, offset: offset, distance: hypot(x - row.x, z - row.z))
  }

  public func heightFrom(_ place: RoadPlace, _ x: Double, _ z: Double, _ bankScale: Double) -> Double {
    let (row, offset, distance) = (place.row, place.offset, place.distance)
    let spread = distance + ROAD_HALF_WIDTH - row.halfWidth
    let reach = row.halfWidth + 1.3
    let hold = ground == nil ? 1 - smoothstep(6, 16, distance) : 1 - smoothstep(row.halfWidth + 1.2, row.halfWidth + 4, distance)
    let base = hold == 1 ? row.elevation : ground?.at(x, z) ?? at(z).elevation
    let surface = base + (row.elevation - base + row.camber * max(-reach, min(reach, offset))) * hold
    if spread < 3 { return surface }

    let lumps = 0.8 + 0.35 * noise(x / 2.6, z / 2.6) + 0.18 * noise(x / 0.9, z / 0.9)
    let cornerBank = offset > 0 ? row.leftBank : row.rightBank
    let bank = relief.bank * cornerBank * lumps * smoothstep(3.5, 4.7, spread) * (1 - 0.55 * smoothstep(5.2, 9, spread))
    let drifts = 0.22 * noise(x / 5, z / 5) * smoothstep(5, 9, spread)
    let rolling = relief.rolling * (9 * noise(x / 120, z / 120) + 2.6 * noise(x / 37, z / 37)) * smoothstep(5, 48, spread)
    let hills = relief.hills * max(0, noise(x / 430, z / 430) + 0.15) * smoothstep(60, 330, distance)
    let verge = 5.4 + 1.6 * (1 - cornerBank)
    let ditch = relief.ditch * smoothstep(verge, verge + 1.1, spread) * smoothstep(verge + 3.6, verge + 1.9, spread)
    let hillside = relief.hillside * -VALLEY_SIDE * jsSign(offset) * smoothstep(4, 130, distance)
    if relief.dunes == 0 { return surface + bank * bankScale + drifts + rolling + hills + hillside - ditch }

    let warp = 14 * noise(x / 60, z / 60 + 9)
    let ridge = noise((x + warp) / 95, (z - x * 0.35) / 170 + 5)
    let crest = 1 - (ridge * ridge + 0.05 * smoothstep(40, 150, distance)).squareRoot()
    let dunes = relief.dunes * crest * crest * crest * crest * smoothstep(9, 85, distance)
    return surface + bank * bankScale + drifts + rolling + hills + dunes
  }

  public func heightAt(_ x: Double, _ z: Double, _ bankScale: Double = 1) -> Double {
    heightFrom(locate(x, z), x, z, bankScale)
  }

  public func place(_ arc: Double, _ offset: Double) -> (row: RoadRow, x: Double, z: Double) {
    let row = at(zAtArc(arc))
    return (row, row.x + offset * row.cos, row.z - offset * row.sin)
  }

  public func isRailed(_ arc: Double, _ side: Double) -> Bool {
    rails.contains { $0.side == side && arc > $0.start && arc < $0.end }
  }

  /// How much of a place is farmland, from 0 to 1.
  func farmlandAt(_ place: RoadPlace) -> Double {
    fields.reduce(0) { max($0, smoothstep($1.from - 40, $1.from, place.row.arc) * smoothstep($1.to + 40, $1.to, place.row.arc)) } * smoothstep(150, 95, place.distance)
  }

  func forestDensity(_ place: RoadPlace, _ x: Double, _ z: Double) -> Double {
    forestDensityAt(x, z) + woodland - 1.6 * farmlandAt(place)
  }

  func isOpenGround(_ place: RoadPlace) -> Bool {
    if place.distance > OPEN_GROUND { return false }
    let arc = place.row.arc
    if abs(arc - 10) < 50 || abs(arc - finishArc) < 45 { return true }
    if jumps.contains(where: { arc > $0.lip - 22 && arc < $0.lip + 34 }) { return true }
    return chicanes.contains { arc > $0.entry.start - 15 && arc < $0.exit.end + 10 }
  }
}
