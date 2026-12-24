import Foundation

private let AXIS_HEIGHT = 0.5
private let FIRST_ANGLE = -36.0
private let ANGLE_STEP = 6.0
private let ARCH: [Double] = [116, 108, 103, 99, 96, 95]
private let FIRST_Z = -1.4
private let Z_STEP = 0.125
private let SECTIONS: [[Double]] = [
  ARCH + [95, 94, 83, 79, 76, 72, 67, 62, 57, 53, 50, 47, 46, 45, 44, 44],
  ARCH + [94, 93, 82, 79, 78, 78, 77, 75, 70, 65, 61, 57, 54, 53, 52, 52],
  ARCH + [94, 93, 81, 78, 79, 78, 77, 78, 72, 68, 64, 62, 60, 59, 58, 58],
  ARCH + [94, 93, 81, 79, 80, 79, 80, 79, 78, 75, 72, 69, 67, 65, 64, 64],
  [114, 106, 101, 97, 94, 92, 90, 86, 81, 80, 80, 81, 82, 83, 82, 80, 76, 73, 70, 69, 68, 67],
  [108, 101, 98, 94, 90, 87, 84, 83, 81, 81, 81, 82, 83, 84, 85, 83, 78, 74, 72, 70, 69, 69],
  [100, 97, 96, 92, 88, 85, 83, 83, 82, 82, 82, 83, 83, 86, 87, 84, 80, 76, 74, 72, 71, 71],
  [96, 96, 96, 90, 84, 83, 83, 83, 83, 83, 83, 83, 83, 85, 89, 86, 82, 78, 75, 73, 72, 72],
  [97, 97, 95, 86, 84, 83, 82, 83, 83, 83, 83, 82, 84, 86, 90, 87, 83, 79, 77, 75, 74, 73],
  [98, 98, 92, 86, 85, 84, 84, 84, 84, 84, 83, 82, 84, 86, 91, 88, 84, 80, 78, 76, 75, 74],
  [99, 99, 89, 86, 85, 85, 85, 85, 84, 84, 83, 82, 84, 87, 91, 88, 85, 81, 78, 76, 75, 75],
  [100, 100, 88, 86, 85, 85, 85, 85, 85, 84, 83, 83, 86, 88, 92, 89, 85, 81, 79, 77, 75, 75],
  [101, 101, 88, 87, 86, 86, 86, 86, 86, 84, 82, 83, 85, 88, 92, 89, 85, 81, 79, 77, 75, 75],
  [102, 102, 89, 87, 86, 86, 86, 86, 85, 84, 82, 83, 85, 88, 91, 89, 85, 81, 78, 76, 75, 75],
  [103, 103, 89, 87, 87, 86, 86, 86, 85, 83, 82, 83, 85, 87, 91, 88, 84, 80, 78, 75, 74, 74],
  [104, 104, 89, 88, 87, 86, 86, 86, 85, 83, 82, 83, 85, 87, 90, 86, 82, 78, 76, 74, 73, 73],
  [105, 105, 89, 88, 87, 86, 86, 86, 85, 82, 81, 83, 85, 87, 88, 83, 79, 75, 73, 72, 71, 71],
  [106, 106, 89, 88, 87, 86, 86, 86, 84, 81, 81, 83, 84, 87, 83, 77, 73, 70, 68, 67, 66, 66],
  [107, 107, 90, 89, 87, 86, 86, 85, 84, 81, 81, 82, 85, 82, 76, 71, 68, 65, 63, 62, 61, 61],
  [108, 108, 92, 89, 88, 87, 86, 85, 83, 80, 81, 82, 82, 74, 69, 65, 61, 59, 57, 56, 55, 55],
  [112, 108, 97, 93, 90, 89, 88, 86, 84, 82, 81, 80, 71, 65, 61, 57, 54, 52, 50, 49, 49, 48],
  ARCH + [94, 95, 84, 80, 78, 68, 61, 56, 52, 49, 46, 44, 43, 42, 41, 41],
  ARCH + [94, 95, 82, 78, 66, 57, 51, 46, 43, 40, 38, 36, 35, 34, 34, 34],
  ARCH + [94, 95, 80, 73, 58, 48, 41, 37, 34, 31, 30, 28, 28, 27, 27, 27],
  ARCH + [94, 92, 78, 69, 59, 49, 42, 36, 32, 30, 28, 27, 26, 25, 25, 25],
  ARCH + [94, 88, 75, 64, 54, 46, 40, 36, 32, 30, 28, 27, 26, 25, 25, 25],
  ARCH + [92, 81, 70, 57, 46, 41, 36, 32, 29, 26, 25, 24, 23, 22, 22, 22],
  [112, 105, 100, 97, 92, 84, 76, 72, 58, 46, 40, 35, 30, 27, 24, 22, 21, 20, 19, 19, 18, 18],
]
private let EASING = [0.0625, 0.25, 0.375, 0.25, 0.0625]

private func easeAt(_ values: [Double], _ index: Int) -> Double {
  let last = values.count - 1
  if index == 0 || index == last { return values[index] }
  return EASING.enumerated().reduce(0) { sum, entry in
    let (step, weight) = entry
    let at = index + step - 2
    if at < 0 { return sum + weight * (2 * values[0] - values[-at]) }
    return sum + weight * (at > last ? 2 * values[last] - values[2 * last - at] : values[at])
  }
}

private let ROOF_COLUMN = 12

private func smoothAlong(_ sections: [[Double]]) -> [[Double]] {
  sections.indices.map { row in sections[row].indices.map { column in easeAt(sections.map { $0[column] }, row) } }
}

private let SURFACE = smoothAlong(smoothAlong(smoothAlong(SECTIONS))).map { section in
  let mirrored = section + section.dropLast().reversed()
  return section.indices.map { $0 < ROOF_COLUMN + 3 ? section[$0] : easeAt(mirrored, $0) }
}
private let LAST_Z = FIRST_Z + Double(SECTIONS.count - 1) * Z_STEP
private let NOSE_CENTRE = 0.3

private struct Face {
  let heights: [Double]
  let depths: [[Double]]
}

private let FACE_COLUMNS = [0, 0.2, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 0.98]
private let NOSE = Face(
  heights: [0, 0.1, 0.2, 0.3, 0.35, 0.4, 0.45, 0.5, 0.55, 0.6, 0.65, 0.7],
  depths: [
    [242, 242, 242, 241, 236, 228, 214, 203, 194],
    [242, 242, 242, 241, 237, 228, 214, 203, 194],
    [243, 243, 243, 242, 238, 230, 213, 202, 194],
    [248, 247, 246, 244, 239, 230, 211, 201, 194],
    [244, 243, 241, 238, 233, 223, 208, 198, 192],
    [239, 238, 234, 228, 221, 215, 202, 195, 190],
    [236, 235, 229, 225, 217, 206, 195, 191, 188],
    [232, 231, 225, 222, 215, 205, 194, 190, 186],
    [225, 224, 219, 215, 208, 202, 193, 188, 184],
    [218, 216, 209, 205, 201, 196, 190, 184, 180],
    [207, 206, 200, 197, 193, 188, 184, 180, 176],
    [193, 192, 188, 186, 184, 182, 180, 178, 174],
  ]
)
private let TAIL = Face(
  heights: [0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.55, 0.6, 0.7, 0.8, 0.85, 0.9, 0.96],
  depths: [
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -138],
    [-142, -142, -142, -142, -141, -140, -139, -138, -138],
    [-147, -146, -144, -142, -141, -140, -139, -138, -138],
    [-147, -146, -144, -142, -141, -140, -139, -138, -138],
    [-145, -144, -142, -141, -140, -139, -138, -138, -138],
    [-139, -139, -139, -139, -138, -138, -138, -138, -138],
  ]
)

private func locate(_ stops: [Double], _ value: Double) -> Double {
  let index = max(0, stops.lastIndex { $0 <= value } ?? -1)
  if index == stops.count - 1 { return Double(index) }
  return Double(index) + max(0, value - stops[index]) / (stops[index + 1] - stops[index])
}

private func faceDepth(_ face: Face, _ x: Double, _ y: Double) -> Double {
  let across = locate(FACE_COLUMNS, abs(x))
  return spline(face.depths.map { spline($0, across) }, locate(face.heights, y)) / 100
}

private func shellPoint(_ degrees: Double, _ z: Double, _ inset: Double) -> Vector3 {
  let folded = min(degrees, 180 - degrees)
  let angle = folded * .pi / 180
  let column = (folded - FIRST_ANGLE) / ANGLE_STEP
  let radius = spline(SURFACE.map { spline($0, column) }, (z - FIRST_Z) / Z_STEP) / 100 - inset
  let reach = angle < 0 ? min(radius, AXIS_HEIGHT / -sin(angle)) : radius
  let side = degrees > 90 ? -1.0 : 1.0
  return Vector3(side * cos(angle) * reach, AXIS_HEIGHT + sin(angle) * reach, z)
}

func range(_ from: Double, _ to: Double, _ steps: Int) -> [Double] {
  (0...steps).map { from + (to - from) * Double($0) / Double(steps) }
}

private func bisect(_ from: Double, _ to: Double, _ isBefore: (Double) -> Bool) -> Double {
  var (low, high) = (from, to)
  for _ in 0..<16 {
    let middle = (low + high) / 2
    if isBefore(middle) { low = middle } else { high = middle }
  }
  return low
}

func flankPoint(_ y: Double, _ z: Double) -> Vector3 {
  shellPoint(bisect(0, 60) { shellPoint($0, z, 0).y < y }, z, 0)
}

func nosePoint(_ x: Double, _ y: Double) -> Vector3 {
  let degrees = atan2(y - AXIS_HEIGHT, x) * 180 / .pi
  let z = bisect(1.2, LAST_Z) { shellPoint(degrees, $0, 0).x > x }
  if z < LAST_Z - 0.001 { return Vector3(x, y, z) }

  let share = bisect(0.9, 1) { candidate in
    let edgeX = x / candidate
    let edgeY = NOSE_CENTRE + (y - NOSE_CENTRE) / candidate
    return shellPoint(atan2(edgeY - AXIS_HEIGHT, edgeX) * 180 / .pi, LAST_Z, 0).x < edgeX
  }
  let seam = max(0, (share - 0.94) / 0.06)
  let depth = faceDepth(NOSE, x, y)
  return Vector3(x, y, depth + (LAST_Z - depth) * seam)
}

func hatchPoint(_ x: Double, _ y: Double) -> Vector3 { Vector3(x, y, faceDepth(TAIL, x, y)) }

private let FLANK_STEPS = 48
private let TOP_STEPS = 56
private let ROWS = 110
private let FLANK_EDGE = (
  z: [-1.4, -0.9, -0.6, 0.4, 0.55, 0.7, 0.86, 1.08, 1.25, 1.98],
  degrees: [36, 45, 48, 49, 47, 41.5, 33, 21, 18, 16]
)

private func anglesAcross(_ z: Double) -> [Double] {
  let edge = spline(FLANK_EDGE.degrees, locate(FLANK_EDGE.z, z))
  let flank = range(FIRST_ANGLE, edge, FLANK_STEPS)
  return flank + range(edge, 180 - edge, TOP_STEPS).dropFirst().dropLast() + flank.reversed().map { 180 - $0 }
}

private func createFace(_ face: Face, z: Double, centre: Double) -> Geometry {
  let over = range(FIRST_ANGLE, 180 - FIRST_ANGLE, 144).map { shellPoint($0, z, 0) }
  let (first, last) = (over[0], over[over.count - 1])
  let outline = over + range(0, 1, 24).dropFirst().map { last.lerp(first, $0) }
  let rings = range(1, 0, 48).map { share in
    outline.map { edge -> Vector3 in
      let x = edge.x * share
      let y = centre + (edge.y - centre) * share
      let seam = min(1, max(0, (share - 0.94) / 0.06))
      let depth = faceDepth(face, x, y)
      return Vector3(x, y, depth + (edge.y > 0.01 ? (z - depth) * seam : 0))
    }
  }
  return createGrid(z > 0 ? rings : rings.reversed())
}

private func flankOrTop(_ quad: Int) -> LiveryView {
  let column = quad % (FLANK_STEPS * 2 + TOP_STEPS)
  if column < FLANK_STEPS { return .left }
  return column < FLANK_STEPS + TOP_STEPS ? .top : .right
}

private let BUMPER_PLAN: Outline = [
  [0.962, -1.3],
  [0.96, -1.42],
  [0.935, -1.53],
  [0.84, -1.615],
  [0.6, -1.655],
  [0.3, -1.67],
  [0, -1.675],
]
private let BUMPER_STEPS = 10

private func createBumper() -> Geometry {
  let plan = BUMPER_PLAN + BUMPER_PLAN.dropLast().reversed().map { SIMD2(-$0.x, $0.y) }
  let steps = (plan.count - 1) * BUMPER_STEPS
  let path = (0...steps).map { step in
    let at = Double(step) / Double(BUMPER_STEPS)
    return Vector3(spline(plan.map(\.x), at), 0, spline(plan.map(\.y), at))
  }
  let inward = path.indices.map { step -> Vector3 in
    let along = (path[min(steps, step + 1)] - path[max(0, step - 1)]).normalized
    return Vector3(along.z, 0, -along.x)
  }
  let rows = path.enumerated().map { step, point -> [Vector3] in
    let crease = 0.45 + 0.1 * pow(min(1, max(0, (abs(point.x) - 0.45) / 0.45)), 1.5)
    let profile: Outline = [[0.012, crease], [0, crease - 0.012], [0.004, 0.32], [0.026, 0.2]]
    let face = profile.map { Vector3(0, $0.y, 0) + point + inward[step] * $0.x }
    return [Vector3(point.x * 0.8, crease + 0.035, point.z + 0.24)] + face
  }
  return projectLivery(creaseNormals(createGrid(rows), 0.6)) { quad in
    let step = quad / 4
    if abs(inward[step].x) < 0.75 { return .rear }
    return Double(step) < Double(steps) / 2 ? .left : .right
  }
}

func createShell() -> Geometry {
  let body = projectLivery(createGrid(range(FIRST_Z, LAST_Z, ROWS).map { z in anglesAcross(z).map { shellPoint($0, z, 0) } }), flankOrTop)
  let nose = projectLivery(createFace(NOSE, z: LAST_Z, centre: NOSE_CENTRE)) { _ in .front }
  let tail = projectLivery(createFace(TAIL, z: FIRST_Z, centre: 0.5)) { _ in .rear }
  return mergeGeometries([body, nose, tail, createBumper()])
}

func createGlass() -> Geometry {
  createGrid(range(-1.35, 1.53, 60).map { z in range(20, 160, 96).map { shellPoint($0, z, 0.008) } })
}
