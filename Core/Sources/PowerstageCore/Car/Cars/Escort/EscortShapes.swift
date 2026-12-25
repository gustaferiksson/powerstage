import Foundation

let ESCORT_ART = (plate: SIMD2(0.0, 0.08), badge: SIMD2(0.5, 0.08))
let ESCORT_MIRROR = Vector3(0.845, 0.985, 0.36)

/// Half a spoke of the four-spoke rim from the hub outwards, and the raised edge along it.
private let SPOKE_EDGE: Outline = range(0.04, 0.186, 9).map { y in
  let bend = (y - 0.112) / 0.08
  return [0.036 + (bend > 0 ? 0.045 * pow(bend, 2.4) : 0.014 * bend * bend), y]
}
let ESCORT_SPOKE: Outline = SPOKE_EDGE + [[0.05, 0.195], [0.025, 0.2]]
let ESCORT_RIB: Outline = SPOKE_EDGE.dropFirst(2).map { $0 - SIMD2(0.003, 0) } + SPOKE_EDGE.dropFirst(2).reversed().map { $0 - SIMD2(0.012, 0) }

func escortRounded(_ outline: Outline, _ radius: Double) -> Outline {
  outline.indices.flatMap { index -> Outline in
    let (before, corner, after) = (outline[(index + outline.count - 1) % outline.count], outline[index], outline[(index + 1) % outline.count])
    let (back, ahead) = (before - corner, after - corner)
    let (backLength, aheadLength) = ((back * back).sum().squareRoot(), (ahead * ahead).sum().squareRoot())
    let from = corner + back / backLength * min(radius, backLength * 0.45)
    let to = corner + ahead / aheadLength * min(radius, aheadLength * 0.45)
    return range(0, 1, 5).map { t in from * ((1 - t) * (1 - t)) + corner * (2 * t * (1 - t)) + to * (t * t) }
  }
}

/// The edge of a wheel arch as [z, y], squarer than a circle.
func escortArchEdge(_ axle: Double, _ radius: Double, from start: Double = -0.04) -> Outline {
  range(start, .pi - start, 48).map { angle in
    let stretch = pow(pow(abs(cos(angle)), 2.5) + pow(abs(sin(angle)), 2.5), -0.4)
    return [axle + cos(angle) * radius * stretch, ESCORT_ARCH.y + sin(angle) * radius * stretch]
  }
}

/// A bolt-on wheel arch: a flange on the wing, a steep wall and a flat outer face.
func createEscortArch(_ axle: Double) -> Geometry {
  let profile: Outline = [[0.1, 0.003], [0.082, 0.005], [0.058, 0.7], [0.046, 0.93], [0.02, 1], [0.004, 0.99], [0, 0.95], [0, -0.6]]
  let edges = profile.map { escortArchEdge(axle, ESCORT_ARCH.radius + $0.x) }
  let last = edges[0].count - 1
  let floor = edges[0][0].y
  let rows = edges[0].indices.map { step -> [Vector3] in
    zip(profile, edges).map { point, edge in
      let place = edge[step]
      let skin = ESCORT_BODY.flank(max(place.y, follow(ESCORT_BODY.bottom, place.x)), place.x).x
      let out = ESCORT_ARCH.out - 0.045 * pow(max(0, 1 - (place.y - floor) / 0.3), 1.5)
      return Vector3(point.y < 0.1 && point.y > 0 ? skin + point.y : skin + (out - skin) * point.y, place.y, place.x)
    }
  }
  func close(_ row: [Vector3]) -> [Vector3] { row.map { Vector3(row[0].x - 0.02, $0.y, $0.z) } }
  let closed = [close(rows[0])] + rows + [close(rows[last])]
  let quads = (closed.count - 1) * (profile.count - 1)
  return ESCORT_SHEET.project(creaseNormals(mergeGeometries([createGrid(closed), createGrid(mirrorRows(closed))]), 0.5)) { $0 < quads ? .left : .right }
}

func createEscortArchLiner(_ axle: Double) -> Geometry {
  let rows = escortArchEdge(axle, ESCORT_ARCH.radius + 0.004, from: -0.3).map { [Vector3(0.48, $0.y, $0.x), Vector3(ESCORT_BODY.flank(0.6, axle).x + 0.02, $0.y, $0.x)] }
  let wall = ([[axle - 0.38, 0.27], [axle + 0.38, 0.27]] as Outline).map { place in [0.27, 0.72].map { Vector3(0.48, $0, place.x) } }
  return mergeGeometries([rows, mirrorRows(rows), wall, mirrorRows(wall)].map(createGrid))
}

/// The left half of the skin at one height, from `inner` out over the corner and along the side to `end`.
private func skinPath(_ y: Double, isFront: Bool, inner: Double, end: Double) -> [Vector3] {
  let sign = isFront ? 1.0 : -1.0
  let wide = ESCORT_BODY.flank(y, isFront ? 1.66 : -2.03).x
  let corner = isFront ? ESCORT_BODY.corner.front : ESCORT_BODY.corner.rear
  let xs = range(inner, wide - corner, 6) + range(0, .pi / 2, 6).dropFirst().dropLast().map { wide - corner + sin($0) * corner }
  let face = xs.map { isFront ? ESCORT_BODY.front($0, y) : ESCORT_BODY.rear($0, y) }
  let turn = face[face.count - 1].z - sign * corner * 0.4
  return face + range(turn, end, 4).map { ESCORT_BODY.flank(y, $0) }
}

/// A closed moulding on both sides of the car that ends in caps. The profile is [out from the body, y] from the top down.
func createEscortMoulding(_ profile: Outline, isFront: Bool, inner: Double, end: Double) -> Geometry {
  let middle = profile.map(\.y).reduce(0, +) / Double(profile.count)
  let path = skinPath(middle, isFront: isFront, inner: inner, end: end)
  let rows = path.indices.map { index -> [Vector3] in
    let along = path[min(path.count - 1, index + 1)] - path[max(0, index - 1)]
    let side = Vector3(abs(along.z), 0, (isFront ? 1 : -1) * abs(along.x)).normalized
    return profile.map { Vector3(path[index].x + side.x * $0.x, $0.y, path[index].z + side.z * $0.x) }
  }
  func close(_ row: [Vector3]) -> [Vector3] {
    let core = (row[0] + row[row.count - 1]) * 0.5
    return row.map { Vector3(core.x, $0.y, core.z) }
  }
  let closed = [close(rows[0])] + rows + [close(rows[rows.count - 1])]
  return creaseNormals(mergeGeometries([createGrid(closed), createGrid(mirrorRows(closed))]), 0.5)
}

/// Plates and badge, whose pictures lie in the empty strip of the livery below the front and rear views, and the crease along the side.
func createEscortPaintedParts() -> Geometry {
  let oval = range(0, .pi * 2, 32).dropLast().map { SIMD2(ESCORT_ART.badge.x + cos($0) * 0.066, ESCORT_ART.badge.y + sin($0) * 0.028) }
  let art = ESCORT_ART.plate
  let plate = box(art.x - 0.262, art.y - 0.057, art.x + 0.262, art.y + 0.057)
  let badge = ESCORT_SHEET.project(createPlate(oval, depth: 0.012, bevel: 0.003)) { _ in .front }.translate(-ESCORT_ART.badge.x, 0.664 - ESCORT_ART.badge.y, 1.741)
  let front = ESCORT_SHEET.project(createPlate(plate, depth: 0.008, bevel: 0.002)) { _ in .front }.translate(-art.x, 0.52 - art.y, 1.768)
  let rear = ESCORT_SHEET.project(createPlate(plate, depth: 0.008, bevel: 0.002)) { _ in .rear }.translate(-art.x, 0.626 - art.y, -2.133)

  let stations = range(-2.03, 1.69, 40)
  let crease = [(0.756, 0.0), (0.749, 0.0055), (0.742, 0.0055), (0.728, 0.0)].map { y, out in stations.map { z in Vector3(ESCORT_BODY.flank(y, z).x + out, y, z) } }
  let (left, right) = (createGrid(crease), createGrid(mirrorRows(crease)))
  return mergeGeometries([
    badge, front, rear,
    ESCORT_SHEET.project(left) { _ in .left },
    ESCORT_SHEET.project(right) { _ in .right },
  ])
}
