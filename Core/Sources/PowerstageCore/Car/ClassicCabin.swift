import Foundation

/// The inside of a boxy car as the driver sees it. Everything follows the two hulls, so it fits each body.
struct ClassicCabin {
  let body: Hull
  let glasshouse: Hull
  let eye: Vector3
  let floor: Double
  /// Height of the dash top and how far it reaches back from the windscreen base.
  let dash: (top: Double, depth: Double)

  private var screenBase: Double { glasshouse.nose.map(\.y).max()! }

  private func pillarPath(_ glass: Hull, isFront: Bool, _ side: Double) -> [Vector3] {
    let z = isFront ? glass.nose.map(\.y).min()! : glass.tail.map(\.y).max()!
    let (low, high) = (follow(glass.bottom, z), follow(glass.top, z))
    return range(low - 0.02, high - 0.03, 6).map { y in
      let point = glass.pillar(y, isFront: isFront)
      return Vector3(point.x * side, y, point.z)
    }
  }

  func buildTrim() -> Geometry {
    let (front, back) = (screenBase - 0.03, screenBase - dash.depth)
    let half = body.flank(dash.top - 0.05, back).x - 0.06
    let board = createSidePanel([[front, dash.top - 0.02], [back + 0.02, dash.top], [back, dash.top - 0.03], [back + 0.03, dash.top - 0.2], [back + 0.12, dash.top - 0.32], [front, dash.top - 0.32]], x: 0, width: half * 2, bevel: 0.008)
    let shift = eye - DRIVER_EYE
    let dials = Vector3(DRIVER_X, 0.7305, 0.8145) + shift
    let hood = createSidePanel([[0, 0.09], [0.015, 0.105], [0.2, 0.09], [0.2, -0.1], [0.05, -0.1], [0.075, 0.075]], x: 0, width: 0.31, bevel: 0.006).translate(dials.x, dials.y, dials.z - 0.02)
    let cheeks = SIDES.map { createSidePanel([[0, 0.095], [0.2, 0.09], [0.2, -0.1], [0.05, -0.1]], x: $0 * 0.15, width: 0.02, bevel: 0.004).translate(dials.x, dials.y, dials.z - 0.02) }

    let stations = range(back - 1.1, front, 8)
    let doors = SIDES.map { side -> Geometry in
      let rows = stations.map { z -> [Vector3] in
        let belt = follow(body.top, z)
        return [(belt + 0.012, 0.02), (belt + 0.026, 0.06), (belt + 0.022, 0.135), (belt - 0.04, 0.15), (floor, 0.13)].map { Vector3(side * (body.flank(min($0.0, belt - 0.03), z).x - $0.1), $0.0, z) }
      }
      return creaseNormals(createGrid(rows), 0.5)
    }
    let roof = glasshouse.shrunk(by: 0.03)
    let ceiling = createGrid(range(roof.nose.map(\.y).min()! + 0.03, roof.nose.map(\.y).min()! - 1.2, 10).map { z in
      let y = follow(glasshouse.top, z) - 0.035
      return range(-1, 1, 16).map { Vector3($0 * roof.flank(y, z).x, y + follow(glasshouse.crown, z) * (1 - $0 * $0), z) }
    })
    let pillars = SIDES.map { createTube(pillarPath(glasshouse.shrunk(by: 0.03), isFront: true, $0), 0.024) }
    let corners = SIDES.map { pillarPath(glasshouse.shrunk(by: 0.03), isFront: true, $0).last! }
    return mergeGeometries([board, hood, ceiling, createTube([corners[0], corners[0].lerp(corners[1], 0.5), corners[1]], 0.024)] + cheeks + doors + pillars + [
      createBox(half * 2, 0.02, 1.9).translate(0, floor, back - 0.3),
      createBox(half * 2, dash.top - floor, 0.02).translate(0, (dash.top + floor) / 2, front),
    ])
  }

  func buildCage() -> Geometry {
    let inside = glasshouse.shrunk(by: 0.085)
    let paths = SIDES.map { pillarPath(inside, isFront: true, $0) }
    let (left, right) = (paths[0].last!, paths[1].last!)
    return mergeGeometries(paths.map { createTube($0, 0.018) } + [createTube([left, left.lerp(right, 0.5), right], 0.018)])
  }
}
