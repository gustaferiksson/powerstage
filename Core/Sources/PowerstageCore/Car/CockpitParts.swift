import Foundation

/// Where the shared controls are drawn. A Cabin with another eye moves them all along.
let DRIVER_X = 0.36
let DRIVER_EYE = Vector3(DRIVER_X, 1, 0.2)

func createLimb(_ path: [Vector3], _ radii: [Double]) -> Geometry {
  let steps = (path.count - 1) * 8
  let (xs, ys, zs) = (path.map(\.x), path.map(\.y), path.map(\.z))
  let centres = (0...steps).map { step in
    let at = Double(step) / 8
    return Vector3(spline(xs, at), spline(ys, at), spline(zs, at))
  }
  let isUpright = (centres[steps] - centres[0]).normalized.y > 0.9
  let reference = isUpright ? Vector3(1, 0, 0) : Vector3(0, 1, 0)
  return createGrid((0...steps).map { step in
    let along = (centres[min(steps, step + 1)] - centres[max(0, step - 1)]).normalized
    let side = along.cross(reference).normalized
    let over = along.cross(side)
    let fromTip = 1 - min(1, (Double(step) + 0.1) / 4, (Double(steps - step) + 0.1) / 4)
    let radius = spline(radii, Double(step) / 8) * (1 - fromTip * fromTip).squareRoot()
    return range(0, .pi * 2, 18).map { centres[step] + side * (cos($0) * radius) + over * (sin($0) * radius) }
  })
}

func createPlate(_ outline: Outline, depth: Double, bevel: Double) -> Geometry {
  creaseNormals(extrude(outline, depth: depth, steps: 1, bevelSize: bevel, bevelDepth: bevel, bevelOffset: -bevel), 0.6)
}

func roundedBox(_ width: Double, _ height: Double, _ corner: Double) -> Outline {
  [(1.0, 1.0, 0.0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)].flatMap { right, up, turn in
    range(turn, turn + 1, 5).map { quarter -> SIMD2<Double> in
      let angle = quarter * .pi / 2
      return SIMD2(right * (width / 2 - corner) + cos(angle) * corner, up * (height / 2 - corner) + sin(angle) * corner)
    }
  }
}

let RIM_RADIUS = 0.165
private let RIM_FLOOR = -0.125

private func rimPoint(_ angle: Double) -> Vector3 {
  let y = sin(angle) * RIM_RADIUS
  let below = max(0, RIM_FLOOR + 0.02 - y)
  return Vector3(cos(angle) * RIM_RADIUS, y + below - 0.02 * (1 - exp(-below / 0.02)), 0)
}

func buildSteeringRim() -> Geometry {
  createFlatTube(path: range(-.pi / 2 - 0.1, .pi * 1.5 + 0.1, 80).map(rimPoint), radius: 0.0145, sides: 16)
}

func buildSteeringRimMark() -> Geometry {
  createFlatTube(path: range(.pi / 2 - 0.035, .pi / 2 + 0.035, 4).map(rimPoint), radius: 0.0149, sides: 16)
}

func buildSpokes() -> Geometry {
  let half: Outline = [[0.03, 0.05], [0.055, 0.03], [0.1, 0.02], [0.16, 0.024], [0.16, -0.012], [0.1, -0.016], [0.065, -0.03], [0.06, -0.075], [0.07, -0.122], [0.04, -0.122], [0.025, -0.07]]
  let plate = smoothOutline(half + half.reversed().map { SIMD2(-$0.x, $0.y) }, 3)
  let paddle = smoothOutline([[0.06, 0.03], [0.1, 0.045], [0.135, 0.075], [0.145, 0.045], [0.14, -0.01], [0.1, -0.025], [0.06, -0.015]], 3)
  let paddles = SIDES.map { side in createPlate(paddle.map { SIMD2(side * $0.x, $0.y) }, depth: 0.003, bevel: 0.001).translate(0, 0, 0.03) }
  return mergeGeometries([
    createPlate(plate, depth: 0.005, bevel: 0.0015).translate(0, 0, 0.004),
    createPlate(roundedBox(0.105, 0.075, 0.014), depth: 0.022, bevel: 0.005).translate(0, 0.002, -0.018),
  ] + paddles + [
    createCylinder(top: 0.024, bottom: 0.03, height: 0.2, sides: 24).rotateX(.pi / 2).translate(0, 0, 0.11),
  ])
}

func buildButtons(_ spots: Outline) -> Geometry {
  mergeGeometries(spots.map { spot in
    createCylinder(top: 0.0065, bottom: 0.0075, height: 0.01, sides: 16).rotateX(-.pi / 2).translate(spot.x, spot.y, abs(spot.x) > 0.06 ? 0 : -0.021)
  })
}

func buildLever(height: Double, grip: Double) -> Geometry {
  let heights = [0, height * 0.4, height - grip, height - grip * 0.92, height - grip * 0.5, height]
  return createLimb(heights.map { Vector3(0, $0, 0) }, [0.009, 0.009, 0.009, 0.015, 0.0165, 0.015])
}

func buildLeverMounts() -> Geometry {
  createSidePanel([[0.5, 0.06], [0.5, 0.3], [0.56, 0.4], [0.8, 0.44], [0.9, 0.44], [0.9, 0.06]], x: 0.03, width: 0.2, bevel: 0.03)
}

let WRIST = Vector3(0.05, -0.028, -0.075)
private let KNUCKLES = Vector3(0.031, 0.002, -0.006)
private let PALM = (width: [0.027, 0.033, 0.041, 0.043, 0.036], thickness: [0.023, 0.022, 0.019, 0.0145, 0.009])

private func buildPalm() -> Geometry {
  let along = KNUCKLES - WRIST
  let over = Vector3(0, 1, 0).cross(along).normalized
  let across = along.cross(over).normalized
  return createGrid(range(0, 4, 20).map { step in
    let centre = WRIST + along * (step / 3.6)
    let (width, thickness) = (spline(PALM.width, step), spline(PALM.thickness, step))
    return range(0, .pi * 2, 24).map { centre + across * (sin($0) * width) + over * (cos($0) * thickness) }
  })
}

private let CLASSIC_RIM = 0.178

func buildClassicRim() -> Geometry {
  createFlatTube(path: range(0, .pi * 2, 64).map { Vector3(cos($0) * CLASSIC_RIM, sin($0) * CLASSIC_RIM, 0) }, radius: 0.0135, sides: 14)
}

func buildClassicSpokes() -> Geometry {
  let spoke: Outline = [[0.034, -0.012], [0.172, -0.011], [0.172, 0.011], [0.034, 0.012]]
  let spokes = [0.0, .pi, -.pi / 2].map { turn -> Geometry in
    let (along, across) = (SIMD2(cos(turn), sin(turn)), SIMD2(-sin(turn), cos(turn)))
    let turned: Outline = spoke.map { along * $0.x + across * $0.y }
    return createPlate(turned, depth: 0.003, bevel: 0.001).translate(0, 0, 0.004)
  }
  return mergeGeometries(spokes + [
    createCylinder(top: 0.045, bottom: 0.045, height: 0.016, sides: 32).rotateX(.pi / 2).translate(0, 0, 0.002),
    createCylinder(top: 0.024, bottom: 0.03, height: 0.2, sides: 24).rotateX(.pi / 2).translate(0, 0, 0.11),
  ])
}

func buildClassicHub() -> Geometry {
  createCylinder(top: 0.028, bottom: 0.03, height: 0.014, sides: 32).rotateX(-.pi / 2).translate(0, 0, -0.01)
}

func buildGlove(_ side: Double) -> Geometry {
  let fingers = [(0.034, 0.0095), (0.0125, 0.0105), (-0.0095, 0.0102), (-0.031, 0.009)].map { y, radius in
    createLimb(
      [Vector3(0.043, y * 0.9, -0.022), Vector3(0.035, y, 0.004), Vector3(0.022, y, 0.022), Vector3(0.002, y, 0.027), Vector3(-0.012, y, 0.02)],
      [radius, radius * 1.15, radius, radius, radius * 0.9]
    )
  }
  let thumb = createLimb(
    [Vector3(0.045, 0.004, -0.058), Vector3(0.026, 0.026, -0.043), Vector3(0.011, 0.044, -0.026), Vector3(0.002, 0.066, -0.019)],
    [0.017, 0.016, 0.0125, 0.0105]
  )
  let glove = mergeGeometries([buildPalm(), thumb] + fingers)
  glove.mapVectors(glove.position) { Vector3($0.x * side, $0.y, $0.z) }
  glove.mapVectors(glove.attributes["normal"]) { Vector3($0.x, $0.y * side, $0.z * side) }
  return glove
}

func buildSleeve() -> Geometry {
  createLimb([0.012, -0.03, -0.14, -0.34].map { Vector3(0, 0, $0) }, [0.026, 0.029, 0.034, 0.043])
}
