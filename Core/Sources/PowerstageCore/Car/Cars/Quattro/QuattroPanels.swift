import Foundation

/// How far the box arches reach from the middle of the car as [z, x], and the height of their flat tops as [z, y].
private let FRONT_SIDE: Outline = [[0.6, 0.812], [0.7, 0.905], [0.76, 0.924], [1.5, 0.93], [1.7, 0.918], [1.862, 0.865]]
private let FRONT_SHELF: Outline = [[0.6, 0.75], [1.1, 0.745], [1.6, 0.715], [1.862, 0.69]]
private let REAR_SIDE: Outline = [[-1.8, 0.885], [-1.6, 0.925], [-0.77, 0.926], [-0.62, 0.812]]
private let REAR_SHELF: Outline = [[-1.8, 0.795], [-0.95, 0.815], [-0.62, 0.795]]

private let FRONT_SPOILER: Outline = [[0, 2.11], [0.4, 2.1], [0.7, 2.06], [0.82, 2], [0.9, 1.88], [0.935, 1.72], [0.938, 1.5], [0.938, 1.465]]
private let REAR_BUMPER: Outline = [[0, -1.93], [0.5, -1.925], [0.78, -1.9], [0.88, -1.86], [0.925, -1.76], [0.934, -1.55], [0.934, -1.465]]
/// [y, inwards at the sides, inwards at the ends]
private let SPOILER_LEVELS = [[0.582, 0.07, 0.19], [0.57, 0.014, 0.112], [0.556, 0.006, 0.1], [0.5, 0.002, 0.092], [0.46, 0, 0.08], [0.26, 0, 0.01], [0.235, 0, 0], [0.2, 0, 0], [0.195, 0.05, 0.12]]
private let BUMPER_LEVELS = [[0.602, 0.06, 0.1], [0.59, 0.006, 0.01], [0.575, 0, 0], [0.42, 0, 0], [0.36, 0.01, 0.03], [0.3, 0.03, 0.08], [0.29, 0.06, 0.12]]
/// The blades of the wing are painted this far behind the car on the sheet, clear of the boot.
private let WING_SHIFT = 0.55

private func projectEnd(_ geometry: Geometry) -> Geometry {
  let flat = creaseNormals(geometry, 0.35)
  let views = stride(from: 0, to: flat.position.count, by: 6).map { corner -> LiveryView in
    let (a, b, c) = (flat.position.vector(corner), flat.position.vector(corner + 1), flat.position.vector(corner + 2))
    let normal = (b - a).cross(c - a).normalized
    if abs(normal.x) > abs(normal.z) { return a.x > 0 ? .left : .right }
    return a.z > 0 ? .front : .rear
  }
  return QUATTRO_SHEET.project(flat) { views[$0] }
}

private func paintSides(_ left: [[Vector3]]) -> [Geometry] {
  [(left, LiveryView.left), (mirrorRows(left), .right)].map { rows, view in
    QUATTRO_SHEET.project(creaseNormals(createGrid(rows), 0.35)) { _ in view }
  }
}

private func buildArch(_ side: Outline, _ shelf: Outline) -> [Geometry] {
  let (rear, front) = (side[0].x, side[side.count - 1].x)
  let bends = Set((side + shelf).map(\.x))
  let stations = (range(rear, front, 20).filter { z in !bends.contains { abs($0 - z) < 0.02 } } + bends).sorted()
  func section(_ z: Double, isEnd: Bool) -> [Vector3] {
    let (out, top) = (follow(side, z), follow(shelf, z))
    let skin = QUATTRO_BODY.flank(top + 0.026, z).x - 0.006
    let low = abs(z) > 1.465 ? 0.5 : 0.3
    let levels: Outline = [[skin, top + 0.026], [out - 0.016, top + 0.004], [out - 0.004, top - 0.002], [out, top - 0.014]] + range(top - 0.014, low, 5).dropFirst().map { [out, $0] } + [[skin, low - 0.01]]
    return levels.map { Vector3(isEnd ? 0.755 : $0.x, $0.y, z) }
  }
  return paintSides([section(front, isEnd: true)] + stations.reversed().map { section($0, isEnd: false) } + [section(rear, isEnd: true)])
}

private func buildArchEdge(z: Double, y: Double, radius: Double) -> [Geometry] {
  let side = z > 0 ? FRONT_SIDE : REAR_SIDE
  return paintSides(range(-0.2, .pi + 0.2, 64).map { angle in
    let (across, up) = (z + cos(angle) * radius, y + sin(angle) * radius)
    let skin = max(follow(side, across), abs(across) > 1.4 ? 0.936 : 0)
    return [Vector3(skin + 0.004, up, across), Vector3(skin - 0.15, up, across)]
  })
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

func quattroSpoilerFront(_ x: Double, _ y: Double) -> Vector3 {
  let inwards = follow(SPOILER_LEVELS.reversed().map { [$0[0], $0[2]] }, y)
  return Vector3(x, y, follow(FRONT_SPOILER, abs(x)) - inwards)
}

/// The flat lip under the front spoiler.
func createQuattroSplitter() -> Geometry {
  let left = FRONT_SPOILER.map { SIMD2($0.x + ($0.x > 0.8 ? 0.02 : 0), $0.y + ($0.y > 1.7 ? 0.035 : 0)) }
  return createFloorPanel(left.reversed() + mirror(Array(left.dropFirst())), y: 0.186, height: 0.016, bevel: 0.004)
}

private func buildSkirts() -> [Geometry] {
  let levels: Outline = [[0.79, 0.375], [0.845, 0.355], [0.868, 0.33], [0.872, 0.215], [0.86, 0.2], [0.76, 0.2]]
  return paintSides([(0.75, true), (0.75, false), (0, false), (-0.75, false), (-0.75, true)].map { z, isEnd in levels.map { Vector3(isEnd ? 0.76 : $0.x, $0.y, z) } })
}

private func buildWing() -> [Geometry] {
  let upper: Outline = [[-1.62, 1.268], [-1.64, 1.284], [-1.75, 1.297], [-1.9, 1.311], [-2.08, 1.338]]
  let lower: Outline = [[-2.08, 1.338], [-2.08, 1.326], [-1.9, 1.286], [-1.75, 1.267], [-1.64, 1.26], [-1.62, 1.268]]
  let plate: Outline = [[-1.36, 0.975], [-1.56, 1.2], [-1.63, 1.278], [-1.9, 1.318], [-2.09, 1.35], [-2.09, 1.02], [-1.99, 0.965], [-1.8, 0.94]]
  let surfaces = [upper, lower].map { section in creaseNormals(createGrid(section.map { point in [-0.725, 0.725].map { Vector3($0, point.y, point.x) } }), 0.35) }
  let (top, under) = (surfaces[0], surfaces[1])
  // Turned over to be painted, so that the name also reads the right way up from below.
  let turned = under.rotateX(.pi).translate(0, 0, upper[0].x + upper[4].x - WING_SHIFT)
  let blades = [
    QUATTRO_SHEET.project(top.translate(0, 0, -WING_SHIFT)) { _ in .top }.translate(0, 0, WING_SHIFT),
    QUATTRO_SHEET.project(turned) { _ in .top }.translate(0, 0, WING_SHIFT - upper[0].x - upper[4].x).rotateX(-.pi),
  ]
  return blades + SIDES.map { side in QUATTRO_SHEET.project(createSidePanel(plate, x: side * 0.738, width: 0.03, bevel: 0.005)) { _ in side > 0 ? .left : .right } }
}

func createQuattroPanels() -> [Geometry] {
  buildArch(FRONT_SIDE, FRONT_SHELF) + buildArch(REAR_SIDE, REAR_SHELF)
    + QUATTRO_ARCHES.flatMap { buildArchEdge(z: $0.z, y: $0.y, radius: $0.radius) }
    + [buildBumper(FRONT_SPOILER, SPOILER_LEVELS), buildBumper(REAR_BUMPER, BUMPER_LEVELS)].map(projectEnd) + buildSkirts() + buildWing()
}
