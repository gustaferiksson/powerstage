import Foundation

let IMPREZA_SHEET = LiverySheet(front: 2.2, rear: -2.3, halfWidth: 0.95, bottom: 0.1, top: 1.46)
let IMPREZA_ARCHES = [(z: 1.26, y: 0.335, radius: 0.362), (z: -1.26, y: 0.335, radius: 0.362)]

let IMPREZA_BODY = Hull(
  bottom: [[-2.2, 0.33], [-1.75, 0.28], [-1.6, 0.235], [1.6, 0.225], [2.12, 0.235]],
  top: [[-2.2, 0.935], [-2.05, 0.955], [-1.6, 0.96], [-0.9, 0.94], [0.3, 0.9], [0.95, 0.875], [1.26, 0.842], [1.6, 0.79], [1.85, 0.745], [2.12, 0.702]],
  crown: [[-2.2, 0.005], [-1.7, 0.02], [0.7, 0.03], [1, 0.045], [1.5, 0.05], [1.9, 0.03], [2.12, 0.012]],
  width: [[-2.1, 0.795], [-1.6, 0.83], [-0.9, 0.845], [0.9, 0.845], [1.4, 0.838], [1.9, 0.805]],
  section: [[0, 0.05], [0.08, 0.025], [0.25, 0.008], [0.457, 0.001], [0.49, 0], [0.55, 0], [0.6, 0.007], [0.72, 0.011], [0.76, 0.013], [0.9, 0.022], [1, 0.035]],
  nose: [[0.22, 2.07], [0.3, 2.11], [0.42, 2.125], [0.52, 2.12], [0.55, 2.1], [0.565, 2.05], [0.7, 1.99]],
  tail: [[0.28, -2.14], [0.36, -2.19], [0.48, -2.215], [0.585, -2.205], [0.605, -2.15], [0.8, -2.13], [0.93, -2.1]],
  bow: (0.13, 0.07), corner: (0.22, 0.16), edge: 0.03, opening: (-1.5...0.72, 0.9))

let IMPREZA_GLASSHOUSE = Hull(
  bottom: [[-1.75, 0.93], [-0.9, 0.92], [0.3, 0.87], [1, 0.855]],
  top: [[-1.72, 1.286], [-0.88, 1.31], [-0.5, 1.342], [-0.2, 1.352], [0.05, 1.343], [0.4, 1.328], [1, 1.298]],
  crown: [[-1.72, 0], [-0.88, 0.014], [-0.4, 0.045], [-0.15, 0.045], [0.08, 0.024], [1, 0.002]],
  width: [[-1.75, 0.68], [-1.2, 0.745], [-0.5, 0.768], [0.3, 0.77], [0.8, 0.755]],
  section: [[0, 0], [0.5, 0.075], [1, 0.19]],
  nose: [[0.86, 1], [1.1, 0.62], [1.25, 0.39], [1.35, 0.21]],
  tail: [[0.93, -1.72], [1.04, -1.57], [1.15, -1.38], [1.23, -1.2], [1.285, -1]],
  bow: (0.17, 0.12), corner: (0.07, 0.1), edge: 0.026)

/// The glasshouse with its sloping screens moved inwards, so that the roll cage stays behind the glass.
let IMPREZA_CAGE_SPACE = Hull(
  bottom: IMPREZA_GLASSHOUSE.bottom, top: IMPREZA_GLASSHOUSE.top, crown: IMPREZA_GLASSHOUSE.crown, width: IMPREZA_GLASSHOUSE.width, section: IMPREZA_GLASSHOUSE.section,
  nose: IMPREZA_GLASSHOUSE.nose.map { [$0.x, $0.y - 0.07] }, tail: IMPREZA_GLASSHOUSE.tail.map { [$0.x, $0.y + 0.13] },
  bow: IMPREZA_GLASSHOUSE.bow, corner: IMPREZA_GLASSHOUSE.corner, edge: IMPREZA_GLASSHOUSE.edge)

/// A point on the nose or tail, which follows the corner onto the side. `along` is the distance from the middle of the car around the body.
func imprezaSkin(_ along: Double, _ y: Double, isFront: Bool, out: Double = 0) -> Vector3 {
  let hull = IMPREZA_BODY
  let (line, bow, radius, facing) = isFront ? (hull.nose, hull.bow.front, hull.corner.front, 1.0) : (hull.tail, hull.bow.rear, hull.corner.rear, -1.0)
  let tip = isFront ? line.map(\.y).max()! : line.map(\.y).min()!
  let hold = isFront ? line.map(\.y).min()! - 0.12 : line.map(\.y).max()! + 0.12
  let end = follow(hull.width, tip - facing * (bow + radius))
  let flat = end - radius
  let turn = tip - facing * (bow * pow(flat / end, 2) + radius)
  let distance = abs(along)
  let angle = min(.pi / 2, max(0, distance - flat) / radius)
  let beyond = max(0, distance - flat - radius * .pi / 2)
  let z = distance <= flat ? tip - facing * bow * pow(distance / end, 2) : turn + facing * (cos(angle) * radius - beyond)
  let width = beyond > 0 ? follow(hull.width, z) : end
  let across = distance <= flat ? distance : beyond > 0 ? width : flat + sin(angle) * radius

  let (low, high) = (follow(hull.bottom, z), follow(hull.top, z))
  let share = min(1, max(0, (y - low) / (high - hull.edge - low)))
  let lift = min(hull.edge, max(0, y - high + hull.edge))
  let into = hull.edge - (hull.edge * hull.edge - lift * lift).squareRoot() - out
  let x = across * (width - follow(hull.section, share)) / width - sin(angle) * into
  let leaned = facing * (z - hold) > 0 ? hold + (z - hold) * (follow(line, y) - hold) / (tip - hold) : z
  return Vector3(along < 0 ? -x : x, y, leaned - facing * cos(angle) * into)
}

/// A lamp, grille or opening that follows the body. Ends are measured along the skin, edges are [along, y].
struct ImprezaPanel {
  let inner: (bottom: Double, top: Double)
  let outer: (bottom: Double, top: Double)
  let lower: Outline
  let upper: Outline
  let isFront: Bool

  func point(_ u: Double, _ v: Double, out: Double) -> Vector3 {
    let from = inner.bottom + (inner.top - inner.bottom) * v
    let along = from + (outer.bottom + (outer.top - outer.bottom) * v - from) * u
    let low = follow(lower, along)
    return imprezaSkin(along, low + (follow(upper, along) - low) * v, isFront: isFront, out: out)
  }

  func outline(margin: Double = 0) -> [Vector3] {
    let (low, high) = (-margin, 1 + margin)
    return range(low, high, 30).map { point($0, low, out: 0) } + range(low, high, 8).map { point(high, $0, out: 0) }
      + range(high, low, 30).map { point($0, high, out: 0) } + range(high, low, 8).map { point(low, $0, out: 0) }
  }

  /// Both sides of the car, with the texture mirrored.
  func surface(out: Double, columns: Int = 28, rows: Int = 6, bulge: Double = 0) -> Geometry {
    let (across, up) = (isFront ? range(0, 1, columns) : range(1, 0, columns), range(0, 1, rows))
    let points = up.map { v in across.map { u in point(u, v, out: out + bulge * (1 - pow(2 * v - 1, 4)) * (1 - pow(2 * u - 1, 8))) } }
    let uv = up.map { v in across.map { [Float($0), Float(v)] } }
    let parts = [(points, uv), (mirrorRows(points), uv.map { $0.reversed() })].map { side, coordinates in
      createGrid(side).setAttribute("uv", VertexAttribute(coordinates.joined().flatMap { $0 }, itemSize: 2))
    }
    return mergeGeometries(parts)
  }

  func walls(depth: Double) -> Geometry {
    let innerEnd = inner.bottom == 0 ? [] : range(1, 0, 6).map { [0, $0] }
    let edge = range(0, 1, 28).map { [$0, 0] } + range(0, 1, 6).map { [1, $0] } + range(1, 0, 28).map { [$0, 1] } + innerEnd
    let rows = [0.002, -depth].map { out in edge.map { point($0[0], $0[1], out: out) } }
    return creaseNormals(mergeGeometries([createGrid(rows), createGrid(mirrorRows(rows))]), 0.6)
  }
}

let IMPREZA_HEADLAMP = ImprezaPanel(
  inner: (0.36, 0.385), outer: (1, 0.975), lower: [[0.32, 0.571], [1, 0.571]],
  upper: [[0.36, 0.648], [0.385, 0.666], [0.43, 0.678], [0.55, 0.688], [0.75, 0.704], [0.9, 0.712], [1, 0.71]], isFront: true)
let IMPREZA_GRILLE = ImprezaPanel(inner: (0, 0), outer: (0.345, 0.365), lower: [[0, 0.571]], upper: [[0, 0.668], [0.3, 0.662], [0.35, 0.65]], isFront: true)
let IMPREZA_MOUTH = ImprezaPanel(inner: (0, 0), outer: (0.31, 0.335), lower: [[0, 0.285]], upper: [[0, 0.46]], isFront: true)
let IMPREZA_INDICATOR = ImprezaPanel(inner: (0.63, 0.63), outer: (0.9, 0.9), lower: [[0, 0.445]], upper: [[0, 0.495]], isFront: true)
let IMPREZA_SLOTS = [0.345, 0.395].map { ImprezaPanel(inner: (0.625, 0.625), outer: (0.86, 0.88), lower: [[0, $0]], upper: [[0, $0 + 0.03]], isFront: true) }
let IMPREZA_TAILLAMP = ImprezaPanel(
  inner: (0.41, 0.43), outer: (1.03, 1), lower: [[0.4, 0.628], [0.9, 0.636], [1.03, 0.65]],
  upper: [[0.4, 0.805], [0.75, 0.805], [0.92, 0.785], [1.03, 0.735]], isFront: false)
let IMPREZA_CORE_DROP = 0.17
let IMPREZA_FOG = (along: 0.485, y: 0.383, radius: 0.092)

func imprezaDeck(_ hull: Hull, _ x: Double, _ z: Double) -> Double {
  let half = follow(hull.width, z) - follow(hull.section, 1) - hull.edge
  return follow(hull.top, z) + follow(hull.crown, z) * (1 - pow(min(1, abs(x) / half), 2))
}

/// A forward facing scoop on the bonnet or roof, with the dark mouth as a second part.
private func createScoop(on hull: Hull, back: Double, front: Double, half: Double, height: Double) -> (skin: Geometry, mouth: Geometry) {
  let across = range(half, -half, 32)
  func lip(_ x: Double, _ z: Double, _ drop: Double) -> Vector3 {
    let slope = min(1, max(0, (half - abs(x)) / 0.06))
    let rise = sin(min(1, max(0, (z - back) / (front - back))) * .pi / 2)
    return Vector3(x, imprezaDeck(hull, x, z) - 0.002 + max(0, height * rise * slope * slope * (3 - 2 * slope) - drop), z)
  }
  let top = range(back, front, 12).map { z in across.map { lip($0, z, 0) } }
  let under = [(front + 0.004, 0.005), (front, 0.011), (front - 0.05, 0.013)].map { z, drop in across.map { lip($0, z, drop) } }
  let mouth = [0.012, height].map { drop in across.map { lip($0, front - 0.03, drop) } }
  return (creaseNormals(createGrid(top + under), 0.6), createGrid(mouth))
}

/// Half a spoke from the middle outwards. Five of them make a pentagon around the hub.
let IMPREZA_SPOKE: Outline = [[0.0125, 0.012], [0.062, 0.08], [0.045, 0.094], [0.035, 0.112], [0.03, 0.135], [0.031, 0.158], [0.038, 0.178], [0.052, 0.193], [0.026, 0.2]]

func createImprezaScoops() -> (skin: Geometry, mouths: Geometry) {
  let bonnet = createScoop(on: IMPREZA_BODY, back: 0.95, front: 1.25, half: 0.3, height: 0.058)
  let roof = createScoop(on: IMPREZA_GLASSHOUSE, back: -0.36, front: -0.08, half: 0.2, height: 0.034)
  return (IMPREZA_SHEET.project(mergeGeometries([bonnet.skin, roof.skin])) { _ in .top }, mergeGeometries([bonnet.mouth, roof.mouth]))
}

/// The boot wing: one blade that bends down into its two feet.
func createImprezaWing() -> Geometry {
  let (half, foot, top, bend) = (0.655, 0.93, 1.145, 0.1)
  let left = [SIMD2(half + 0.015, foot), SIMD2(half + 0.008, (foot + top - bend) / 2)]
    + range(0, .pi / 2, 8).map { SIMD2(half - bend + cos($0) * bend, top - bend + sin($0) * bend) } + range(half - bend, 0, 8).dropFirst().dropLast().map { SIMD2($0, top) }
  let path = left + [SIMD2(0, top)] + left.reversed().map { SIMD2(-$0.x, $0.y) }
  let section: Outline = [[0, 0], [0.05, 0.011], [0.3, 0.017], [0.75, 0.012], [1, 0.004], [1, -0.005], [0.7, -0.008], [0.25, -0.013], [0.05, -0.009], [0, 0]]
  let rows = path.indices.map { step -> [Vector3] in
    let along = path[min(path.count - 1, step + 1)] - path[max(0, step - 1)]
    let normal = SIMD2(along.y, -along.x) / hypot(along.x, along.y)
    let height = (path[step].y - foot) / (top - foot)
    let (front, rear) = (-1.8 - 0.12 * height, -2.08 - 0.045 * height)
    return section.map { point in
      let place = path[step] + normal * point.y
      return Vector3(place.x, place.y + point.x * 0.03 * height, front + (rear - front) * point.x)
    }
  }
  let blade = 9..<(rows.count - 10)
  return IMPREZA_SHEET.project(creaseNormals(createGrid(rows), 0.7)) { quad in
    let row = quad / (section.count - 1)
    return blade.contains(row) ? .top : row < 9 ? .left : .right
  }
}

/// The core behind the bumper opening, painted in the part of the rear view that lies below the body.
func createImprezaIntercooler() -> Geometry {
  let lowered = IMPREZA_MOUTH.surface(out: -0.05, rows: 2).translate(0, -IMPREZA_CORE_DROP, 0)
  return IMPREZA_SHEET.project(lowered) { _ in .rear }.translate(0, IMPREZA_CORE_DROP, 0)
}

func createImprezaFogCovers() -> Geometry {
  let rings = [(0, 0.02), (0.5, 0.019), (0.86, 0.016), (0.96, 0.011), (1, -0.002)]
  let covers = SIDES.map { side in
    createGrid(rings.map { share, out in
      range(.pi * 2, 0, 36).map { angle in
        imprezaSkin(side * IMPREZA_FOG.along + cos(angle) * share * IMPREZA_FOG.radius, IMPREZA_FOG.y + sin(angle) * share * IMPREZA_FOG.radius, isFront: true, out: out)
      }
    })
  }
  return IMPREZA_SHEET.project(creaseNormals(mergeGeometries(covers), 0.5)) { _ in .front }
}

/// A blistered wheel arch, which swells out of the side without an edge until its lip.
func createImprezaArch(z: Double, y: Double, radius: Double) -> Geometry {
  let (out, spread) = (0.024, 0.2)
  let swell = range(1, 0, 9).map { SIMD2($0, 0.0015 + out * (1 - $0 * $0 * (3 - 2 * $0))) }
  let lip: Outline = [[radius + 0.003, out - 0.001], [radius, out - 0.006], [radius, -0.07]]
  let start = asin((follow(IMPREZA_BODY.bottom, z) - y) / radius)
  let rows = range(start, .pi - start, 44).map { angle in
    let shoulder = follow(IMPREZA_BODY.top, z + cos(angle) * (radius + spread)) - IMPREZA_BODY.edge - 0.004
    let room = min(spread, (shoulder - y) / max(0.01, sin(angle)) - radius - 0.012)
    return (swell.map { SIMD2(radius + 0.012 + $0.x * room, $0.y) } + lip).map { point -> Vector3 in
      let across = z + cos(angle) * point.x
      let up = max(follow(IMPREZA_BODY.bottom, across) + 0.002, y + sin(angle) * point.x)
      return Vector3(IMPREZA_BODY.flank(up, across).x + point.y, up, across)
    }
  }
  let quads = (rows.count - 1) * (rows[0].count - 1)
  return IMPREZA_SHEET.project(creaseNormals(mergeGeometries([createGrid(rows), createGrid(mirrorRows(rows))]), 0.6)) { $0 < quads ? .left : .right }
}
