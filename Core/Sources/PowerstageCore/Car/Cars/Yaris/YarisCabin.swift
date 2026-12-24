import Foundation

private let PILLAR: Outline = [[1.24, 0.745], [1.08, 0.825], [0.91, 0.925], [0.77, 1.012], [0.65, 1.076], [0.52, 1.1], [0.3, 1.112], [0, 1.118], [-0.4, 1.1]]
private let COWL = (
  z: [1.5, 1.49, 1.46, 1.42, 1.34, 1.2],
  y: [0.799, 0.796, 0.791, 0.788, 0.785, 0.745]
)
private let CEILING = (crown: [1.215, 1.243, 1.247, 1.216, 1.127], sag: [0, 0.005, 0.017, 0.04, 0.125])

private let DASH_PROFILE: Outline = [
  [0, 0], [0.04, -0.014], [0.25, -0.028], [0.6, -0.03], [0.86, -0.03], [0.96, -0.042], [1, -0.07], [0.995, -0.12], [0.94, -0.22], [0.8, -0.3], [0.45, -0.34],
]
private let DASH_REAR = 0.87

private func buildDash() -> Geometry {
  let last = Double(DASH_PROFILE.count - 1)
  let profile = range(0, last, (DASH_PROFILE.count - 1) * 5).map { row in
    (depth: spline(DASH_PROFILE.map(\.x), row), drop: spline(DASH_PROFILE.map(\.y), row))
  }
  return createGrid(range(-0.76, 0.76, 76).map { x in
    let across = abs(x) / 0.15
    let front = spline(COWL.z, across)
    let top = spline(COWL.y, across)
    let hood = exp(-pow((x - DRIVER_X) / 0.15, 4))
    return profile.map { depth, drop in
      let swell = hood * max(0, 1 - abs(depth - 0.92) / 0.5) * (drop > -0.1 ? 0.022 : 0)
      let level = top + (0.79 - top) * min(1, depth * 3)
      return Vector3(x, level + drop + swell, front + (DASH_REAR - front) * depth)
    }
  })
}

private func buildDoor(_ side: Double) -> Geometry {
  let profile: Outline = [[0.765, 0.79], [0.755, 0.806], [0.737, 0.808], [0.724, 0.79], [0.718, 0.72], [0.7, 0.66], [0.7, 0.5], [0.72, 0.42], [0.72, 0.05]]
  let section = range(0, Double(profile.count - 1), (profile.count - 1) * 4).map { SIMD2(spline(profile.map(\.x), $0), spline(profile.map(\.y), $0)) }
  return createGrid(range(-0.4, 1.3, 12).map { z in section.map { Vector3(side * $0.x, $0.y, z) } })
}

private let pillarPaths = SIDES.map { side in
  PILLAR.map { Vector3(side * (yarisFlankPoint($0.y, $0.x).x - 0.014), $0.y - 0.004, $0.x) }
}

private func ceilingPoint(_ x: Double, behindHeader: Double, inset: Double) -> Vector3 {
  let z = 0.7 - 0.17 * pow(x / 0.6, 2) - behindHeader
  let y = spline(CEILING.crown, (z + 0.5) / 0.32) - spline(CEILING.sag, abs(x) / 0.16)
  return Vector3(x, y - inset, z)
}

private let headerPath = range(-0.595, 0.595, 12).map { ceilingPoint($0, behindHeader: 0, inset: 0.014) }

private func shiftToEye(_ path: [Vector3], _ distance: Double) -> [Vector3] {
  path.map { $0 + (DRIVER_EYE - $0).normalized * distance }
}

func buildYarisTrim() -> Geometry {
  let ceiling = range(1.15, -0.065, 16).map { behind in range(-0.595, 0.595, 40).map { ceilingPoint($0, behindHeader: behind, inset: 0.008) } }
  return mergeGeometries([buildDash()] + SIDES.map(buildDoor) + pillarPaths.map { createTube($0, 0.019) } + [
    createTube(headerPath, 0.018),
    createGrid(ceiling),
    createBox(1.5, 0.02, 1.7).translate(0, 0.05, 0.45),
    createBox(1.5, 0.7, 0.02).translate(0, 0.38, 1.24),
    createPlate(roundedBox(0.2, 0.112, 0.018), depth: 0.03, bevel: 0.006).rotateX(0.42).translate(DRIVER_X, 0.727, 0.822),
    createPlate(roundedBox(0.22, 0.12, 0.016), depth: 0.03, bevel: 0.006).rotateX(0.3).translate(0, 0.665, 0.85),
  ])
}

func buildYarisCockpitCage() -> Geometry {
  mergeGeometries(pillarPaths.map { createTube(shiftToEye($0, 0.055), 0.0145) } + [createTube(shiftToEye(headerPath, 0.028), 0.0135)])
}
