import Foundation

/// Height of the fold along the top of each wheel blister as [z, y], and how far the blister stands out below it as [z, x].
private let FRONT_FOLD: Outline = [[0.8, 0.69], [1, 0.712], [1.2, 0.735], [1.42, 0.722], [1.76, 0.672]]
private let FRONT_DEPTH: Outline = [[0.8, 0], [0.9, 0.044], [1.5, 0.048], [1.76, 0.014]]
private let REAR_FOLD: Outline = [[-1.745, 0.755], [-1.03, 0.78], [-0.71, 0.74]]
private let REAR_DEPTH: Outline = [[-1.745, 0.008], [-1.5, 0.05], [-0.82, 0.048], [-0.71, 0]]

private let FRONT_BUMPER: Outline = [[0, 1.965], [0.35, 1.955], [0.68, 1.925], [0.76, 1.9], [0.805, 1.85], [0.84, 1.7], [0.848, 1.5], [0.848, 1.475]]
private let REAR_BUMPER: Outline = [[0, -1.93], [0.4, -1.922], [0.7, -1.9], [0.775, -1.875], [0.82, -1.82], [0.845, -1.7], [0.848, -1.5], [0.848, -1.42]]
/// [y, inwards at the sides, inwards at the ends]
private let FRONT_LEVELS = [[0.577, 0.05, 0.12], [0.568, 0.006, 0.008], [0.558, 0, 0], [0.534, 0, 0], [0.53, 0.004, 0.004], [0.434, 0.004, 0.004], [0.43, 0, 0], [0.415, 0, 0], [0.262, 0.018, 0.085], [0.25, 0.05, 0.12]]
private let REAR_LEVELS = [[0.652, 0.05, 0.11], [0.64, 0.006, 0.008], [0.628, 0, 0], [0.604, 0, 0], [0.6, 0.004, 0.004], [0.488, 0.004, 0.004], [0.484, 0, 0], [0.47, 0, 0], [0.33, 0.02, 0.05], [0.315, 0.05, 0.1]]

private func projectDelta(_ geometry: Geometry) -> Geometry {
  let flat = creaseNormals(geometry, 0.35)
  let views = stride(from: 0, to: flat.position.count, by: 6).map { corner -> LiveryView in
    let (a, b, c) = (flat.position.vector(corner), flat.position.vector(corner + 1), flat.position.vector(corner + 2))
    let normal = (b - a).cross(c - a).normalized
    if normal.y > 0.85 { return .top }
    if abs(normal.x) > abs(normal.z) { return a.x > 0 ? .left : .right }
    return a.z > 0 ? .front : .rear
  }
  return DELTA_SHEET.project(flat) { views[$0] }
}

private func paintSides(_ left: [[Vector3]]) -> [Geometry] {
  [(left, LiveryView.left), (mirrorRows(left), .right)].map { rows, view in
    let panel = creaseNormals(createGrid(rows), 0.35)
    return DELTA_SHEET.project(panel) { _ in view }
  }
}

private func depth(_ y: Double, _ z: Double) -> Double {
  if z > 0 { return follow(FRONT_DEPTH, z) }
  let lean = max(0, follow(REAR_FOLD, z) - y) * 0.487
  let share = min(1, max(0, (z + 1.1) / 0.39))
  return follow(REAR_DEPTH, z + lean * share)
}

private func buildBlister(_ fold: Outline, flange: Double) -> [Geometry] {
  let (rear, front) = (fold[0].x, fold[fold.count - 1].x)
  let stations = [rear - 0.004] + (range(rear, front, 26) + fold.dropFirst().dropLast().map(\.x) + (rear < 0 ? [-0.82, -1.5] : [0.9, 1.5])).sorted() + [front + 0.004]
  let isRear = rear < 0
  let rows = stations.enumerated().map { index, z -> [Vector3] in
    let isEnd = index == 0 || index == stations.count - 1
    let crease = follow(fold, z)
    let levels = [crease + flange] + range(crease, 0.29, 9)
    return levels.enumerated().map { level, y in
      let share = isRear ? min(1, max(0, (z + 1.1) / 0.39)) : 0
      let place = z - max(0, crease - y) * 0.487 * share
      let out = isEnd || level == 0 ? -0.004 : (isRear ? follow(REAR_DEPTH, z) : follow(FRONT_DEPTH, z))
      return Vector3(DELTA_BODY.flank(y, place).x + out, y, place)
    }
  }
  return paintSides(rows.reversed())
}

private func buildArchEdge(z: Double, y: Double, radius: Double) -> [Geometry] {
  let rows = range(-0.12, .pi + 0.12, 64).map { angle -> [Vector3] in
    let (across, up) = (z + cos(angle) * radius, y + sin(angle) * radius)
    let shelf = z > 0 ? 0.577 : 0.652
    let isBumper = up < shelf && abs(across) > 1.4
    let skin = isBumper ? (up > shelf - 0.02 ? 0.8 : 0.842) : DELTA_BODY.flank(up, across).x + depth(up, across)
    return [Vector3(skin + 0.004, up, across), Vector3(skin - 0.09, up, across)]
  }
  return paintSides(rows)
}

private func buildBumper(_ path: Outline, _ levels: [[Double]]) -> Geometry {
  let half = path.indices.map { index -> (point: SIMD2<Double>, normal: SIMD2<Double>) in
    let along = path[min(path.count - 1, index + 1)] - path[max(0, index - 1)]
    let normal = SIMD2(abs(along.y), abs(along.x)) / (along.x * along.x + along.y * along.y).squareRoot()
    return (path[index], index == 0 ? [0, 1] : normal)
  }
  let facing = jsSign(path[0].y)
  return createGrid((facing > 0 ? levels : levels.reversed()).map { level in
    let left = half.map { point, normal in Vector3(point.x - normal.x * level[1], level[0], point.y - facing * normal.y * level[2]) }
    return left.reversed() + left.dropFirst().map { Vector3(-$0.x, $0.y, $0.z) }
  })
}

func deltaBumperFront(_ x: Double, _ y: Double) -> Vector3 {
  let inwards = follow(FRONT_LEVELS.reversed().map { [$0[0], $0[2]] }, y)
  return Vector3(x, y, follow(FRONT_BUMPER, abs(x)) - inwards)
}

private func buildBonnetBulge() -> Geometry {
  let rise: Outline = [[0.88, 0.028], [1.05, 0.04], [1.25, 0.042], [1.62, 0.03], [1.825, 0]]
  let rows = [0.872, 0.88, 1, 1.12, 1.25, 1.37, 1.5, 1.62, 1.7, 1.77, 1.825].map { z -> [Vector3] in
    let wide = follow([[0.88, 0.57], [1.825, 0.5]], z)
    let height = z < 0.88 ? -0.01 : follow(rise, z)
    let across = [(wide + 0.055, -0.003), (wide, height), (0, height), (-wide, height), (-wide - 0.055, -0.003)]
    return across.map { x, up in
      let base = follow(DELTA_BODY.top, z) + follow(DELTA_BODY.crown, z) * (1 - pow(x / 0.79, 2))
      return Vector3(x, base + up, z)
    }
  }
  return DELTA_SHEET.project(creaseNormals(createGrid(rows), 0.2)) { _ in .top }
}

private func buildSpoiler() -> [Geometry] {
  let sections: [Outline] = [[[-1.04, 1.35], [-1.16, 1.376], [-1.37, 1.406], [-1.38, 1.4]], [[-1.38, 1.4], [-1.37, 1.39], [-1.18, 1.356], [-1.04, 1.35]]]
  let blades = sections.map { section in
    creaseNormals(createGrid(range(0.575, -0.575, 14).map { x in section.map { Vector3(x, $0.y - 0.012 * pow(x / 0.575, 2), $0.x) } }), 0.35)
  }
  let painted = [
    DELTA_SHEET.project(blades[0]) { _ in .top },
    DELTA_SHEET.project(blades[1].translate(0, 0, -0.37)) { _ in .top }.translate(0, 0, 0.37),
  ]
  let leg: Outline = [[-1.1, 1.352], [-1.18, 1.369], [-1.37, 1.394], [-1.376, 1.38], [-1.3, 1.31], [-1.26, 1.235], [-1.17, 1.28]]
  return painted + SIDES.map { side in DELTA_SHEET.project(createSidePanel(leg, x: side * 0.577, width: 0.022, bevel: 0.004)) { _ in .top } }
}

func createDeltaPanels() -> [Geometry] {
  let blisters = buildBlister(FRONT_FOLD, flange: 0.05) + buildBlister(REAR_FOLD, flange: 0.032)
  let edges = DELTA_ARCHES.flatMap { buildArchEdge(z: $0.z, y: $0.y, radius: $0.radius) }
  let bumpers = [buildBumper(FRONT_BUMPER, FRONT_LEVELS), buildBumper(REAR_BUMPER, REAR_LEVELS)]
  return blisters + edges + [buildBonnetBulge()] + bumpers.map(projectDelta) + buildSpoiler() + buildDeltaMirrors()
}
