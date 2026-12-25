import Foundation

private let CELL = 4.0
private let REACH = 60.0
private let SAMPLE = 2.0
private let BLEND = 240.0

struct HeightGrid {
  let lowX: Double
  let lowZ: Double
  let step: Double
  let columns: Int
  let heights: [Float]

  var rows: Int { heights.count / columns }
  var highX: Double { lowX + Double(columns - 1) * step }
  var highZ: Double { lowZ + Double(rows - 1) * step }

  init(lowX: Double, lowZ: Double, step: Double, columns: Int, heights: [Float]) {
    (self.lowX, self.lowZ, self.step, self.columns, self.heights) = (lowX, lowZ, step, columns, heights)
  }

  /// A smooth surface near the heights, not through them.
  func at(_ x: Double, _ z: Double) -> Double {
    let across = max(0, min(Double(columns - 1), (x - lowX) / step))
    let along = max(0, min(Double(rows - 1), (z - lowZ) / step))
    let (column, row) = (Int(across), Int(along))
    let (u, v) = (spline(across - Double(column)), spline(along - Double(row)))
    return heights.withUnsafeBufferPointer { heights in
      var sum = 0.0
      for down in 0..<4 {
        let line = max(0, min(rows - 1, row + down - 1)) * columns
        var part = 0.0
        for right in 0..<4 { part += Double(heights[line + max(0, min(columns - 1, column + right - 1))]) * u[right] }
        sum += part * v[down]
      }
      return sum
    }
  }
}

@inline(__always) private func spline(_ t: Double) -> SIMD4<Double> {
  let (squared, cubed, rest) = (t * t, t * t * t, 1 - t)
  return SIMD4(rest * rest * rest, 3 * cubed - 6 * squared + 4, -3 * cubed + 3 * squared + 3 * t + 1, cubed) / 6
}

/// The measured land around a road: close by, and coarser out to the horizon.
struct Landscape {
  let near: HeightGrid
  let far: HeightGrid

  func at(_ x: Double, _ z: Double) -> Double {
    let inside = min(x - near.lowX, near.highX - x, z - near.lowZ, near.highZ - z)
    if inside >= BLEND { return near.at(x, z) }
    let share = smoothstep(0, BLEND, inside)
    return share == 0 ? far.at(x, z) : far.at(x, z) * (1 - share) + near.at(x, z) * share
  }
}

/// What makes a mapped road a mountain road, which may turn in any direction and pass close to itself. All distances are metres from the start of the survey.
struct Mountain {
  let landscape: Landscape
  /// From the start line to the finish straight. The survey is longer at both ends.
  var stretch: (from: Double, to: Double)
  let ice: [(from: Double, to: Double, amount: Double)]
  /// Level ground beside the road, for the tents and the crowds.
  let clearings: [(at: Double, reach: Double)]
}

/// The land with the road cut into it, and which part of the road is nearest to every place.
struct MountainGround {
  let landscape: Landscape
  /// Metres from each point of the grid to the nearest road, up to REACH.
  let away: [Float]
  let columns: Int
  let rows: Int
  private let heights: HeightGrid
  private let nearest: [Float]

  var lowX: Double { landscape.near.lowX }
  var lowZ: Double { landscape.near.lowZ }

  init(_ mountain: Mountain, stations: (first: Double, step: Double), xs: [Double], zs: [Double], elevations: [Double], surveyStart: Double) {
    let landscape = mountain.landscape
    let (lowX, lowZ) = (landscape.near.lowX, landscape.near.lowZ)
    let columns = Int((landscape.near.highX - lowX) / CELL) + 1
    let rows = Int((landscape.near.highZ - lowZ) / CELL) + 1
    let count = columns * rows
    var away = [Float](repeating: .infinity, count: count)
    var nearest = [Int32](repeating: -1, count: count)
    var weights = [Double](repeating: 0, count: count)
    var levels = weights
    var shifts = weights
    let span = Int(REACH / CELL)

    for index in stride(from: 0, to: xs.count, by: Int(SAMPLE / stations.step)) {
      let (x, z, level) = (xs[index], zs[index], elevations[index])
      let shift = level - landscape.at(x, z)
      let (middleColumn, middleRow) = (Int((x - lowX) / CELL), Int((z - lowZ) / CELL))
      for row in max(0, middleRow - span)...min(rows - 1, middleRow + span) {
        for column in max(0, middleColumn - span)...min(columns - 1, middleColumn + span) {
          let (deltaX, deltaZ) = (lowX + Double(column) * CELL - x, lowZ + Double(row) * CELL - z)
          let squared = deltaX * deltaX + deltaZ * deltaZ
          if squared > REACH * REACH { continue }
          let node = row * columns + column
          let weight = 1 / ((squared + 9) * (squared + 9))
          weights[node] += weight
          levels[node] += weight * level
          shifts[node] += weight * shift
          if Float(squared) < away[node] { (away[node], nearest[node]) = (Float(squared), Int32(index)) }
        }
      }
    }

    // Beyond its reach the nearest road is passed on from point to point.
    func offer(_ node: Int, _ neighbour: Int) {
      let candidate = nearest[neighbour]
      if candidate < 0 { return }
      let (x, z) = (lowX + Double(node % columns) * CELL, lowZ + Double(node / columns) * CELL)
      let (deltaX, deltaZ) = (xs[Int(candidate)] - x, zs[Int(candidate)] - z)
      let squared = Float(deltaX * deltaX + deltaZ * deltaZ)
      if squared < away[node] { (away[node], nearest[node]) = (squared, candidate) }
    }
    for node in 0..<count where away[node] > Float(REACH * REACH) {
      for step in [1, columns, columns + 1, columns - 1] where node >= step { offer(node, node - step) }
    }
    for node in (0..<count).reversed() where away[node] > Float(REACH * REACH) {
      for step in [1, columns, columns + 1, columns - 1] where node + step < count { offer(node, node + step) }
    }

    let (nearestRoad, squares) = (nearest, away)
    let lines = concurrentMap(rows) { row in
      (0..<columns).map { column -> Float in
        let node = row * columns + column
        let land = landscape.at(lowX + Double(column) * CELL, lowZ + Double(row) * CELL)
        let distance = Double(squares[node]).squareRoot()
        if distance >= REACH { return Float(land) }
        let at = stations.first + Double(nearestRoad[node]) * stations.step - surveyStart
        let extra = mountain.clearings.reduce(0) { max($0, $1.reach * smoothstep(75, 35, abs(at - $1.at))) }
        let level = levels[node] / weights[node]
        let shifted = land + shifts[node] / weights[node] * smoothstep(REACH, 20, distance)
        let hold = 1 - smoothstep(6 + extra, 13 + extra * 1.8, distance)
        return Float(shifted + (level - shifted) * hold)
      }
    }
    (self.landscape, self.columns, self.rows) = (landscape, columns, rows)
    self.away = away.map { $0.squareRoot() }
    self.nearest = nearest.map { Float(stations.first + Double($0) * stations.step) }
    heights = HeightGrid(lowX: lowX, lowZ: lowZ, step: CELL, columns: columns, heights: Array(lines.joined()))
  }

  func station(_ x: Double, _ z: Double) -> Double {
    let column = max(0, min(columns - 1, Int(((x - lowX) / CELL).rounded())))
    let row = max(0, min(rows - 1, Int(((z - lowZ) / CELL).rounded())))
    return Double(nearest[row * columns + column])
  }

  func at(_ x: Double, _ z: Double) -> Double {
    let isInside = x > lowX && z > lowZ && x < heights.highX && z < heights.highZ
    return isInside ? heights.at(x, z) : landscape.at(x, z)
  }
}
