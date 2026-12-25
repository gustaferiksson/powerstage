import Foundation

let GOLF_MIRROR = Vector3(0.905, 0.988, 0.535)

private func buildBlack() -> [Geometry] {
  let bumper: Outline = [[-0.01, 0.55], [0.055, 0.545], [0.072, 0.53], [0.074, 0.44], [0.055, 0.405], [-0.01, 0.4]]
  let lip: Outline = [[0, 0.25], [0.035, 0.24], [0.05, 0.165], [0.035, 0.16], [-0.01, 0.22]]
  let bezels = [(0.592, 0.088), (0.4, 0.066)].flatMap { x, radius in
    SIDES.map { side in
      let middle = GOLF_BODY.front(side * x, 0.667)
      return createRoundBezel(radius: radius, width: 0.01, depth: 0.04).translate(middle.x, middle.y, middle.z + 0.021)
    }
  }
  let slats = stride(from: 0.592, to: 0.75, by: 0.0245).map { y in
    creaseNormals(createGrid([(-0.007, 0.0), (-0.002, 0.012), (0.003, 0.012), (0.007, 0.0)].map { rise, out in
      range(-0.725, 0.725, 14).map { GOLF_BODY.front($0, y + rise) + Vector3(0, 0, out) }
    }), 0.5)
  }
  let door = GOLF_BODY.flank(0.9, 0.57).x
  let foot: Outline = [[door - 0.05, 0.89], [door + 0.006, 0.89], [0.855, 0.955], [0.855, 0.998], [0.8, 0.985], [door - 0.05, 0.94]]
  let mirrors = createRoundedMirrors(at: GOLF_MIRROR, size: [0.15, 0.096], corner: 0.022, foot: foot)
  let wipers = [0.42, -0.12].map { x -> Geometry in
    let (foot, tip) = (GOLF_GLASSHOUSE.front(x, 0.945), GOLF_GLASSHOUSE.front(x - 0.44, 1.0))
    return createTube([foot, foot.lerp(tip, 0.5) + Vector3(0, 0, 0.02), tip].map { $0 + Vector3(0, 0.008, 0.012) }, 0.006)
  }
  return bezels + slats + mirrors + wipers + [
    GOLF_BODY.wrap(bumper, isFront: true, to: 1.64),
    GOLF_BODY.wrap(bumper, isFront: false, to: -1.64),
    GOLF_BODY.wrap(lip, isFront: true, to: 1.64),
    createBlade(front: -1.4, rear: -1.63, y: 1.38, rise: 0.012, span: 0.6, drop: 0.03),
    createTube([Vector3(0.2, 1.4, -1.15), Vector3(0.2, 1.52, -1.2), Vector3(0.2, 1.66, -1.27)], 0.004),
    createBox(1.44, 0.03, 3.1).translate(0, 0.235, 0),
  ]
}

private func buildBadge(_ middle: Vector3, facing: Double) -> Geometry {
  let radius = 0.05
  let ring = createTube(range(0, .pi * 2, 16).map { Vector3(cos($0) * radius, sin($0) * radius, 0) }, 0.0045)
  let strokes: [Outline] = [[[-0.021, 0.041], [0, 0.004], [0.021, 0.041]], [[-0.041, 0.018], [-0.02, -0.038], [0, -0.004], [0.02, -0.038], [0.041, 0.018]]]
  let letters = strokes.map { points in
    mergeGeometries(zip(points, points.dropFirst()).map { createTube([Vector3($0.x, $0.y, 0), Vector3($1.x, $1.y, 0)], 0.0042) })
  }
  return mergeGeometries([ring] + letters).rotateY(facing > 0 ? 0 : .pi).translate(middle.x, middle.y, middle.z + facing * 0.012)
}

func createGolfFittings(trim: Int) -> [Mesh] {
  let plastic = StandardMaterial {
    $0.color = Color(hex: 0x1b1c20)
    $0.roughness = 0.62
    $0.isDoubleSided = true
  }
  let chrome = StandardMaterial {
    $0.color = Color(hex: 0xb8bcc2)
    $0.roughness = 0.24
    $0.metalness = 1
    $0.isDoubleSided = true
  }
  let painted = StandardMaterial {
    $0.color = Color(hex: trim)
    $0.roughness = 0.6
    $0.isDoubleSided = true
  }
  let amber = StandardMaterial {
    $0.color = Color(hex: 0xe07a12)
    $0.roughness = 0.3
    $0.clearcoat = 1
  }
  let stripe: Outline = [[0.0745, 0.492], [0.0765, 0.488], [0.0745, 0.482]]
  let indicators = SIDES.map { side -> Geometry in
    let place = GOLF_BODY.front(side * 0.58, 0.46)
    return createBox(0.15, 0.036, 0.02).rotateY(side * 0.07).translate(place.x, place.y, place.z + 0.069)
  }
  let exhaust = createCylinder(top: 0.032, bottom: 0.032, height: 0.16, sides: 20, isOpen: true).rotateX(.pi / 2).translate(0.42, 0.275, -1.86)
  let stripes = [true, false].map { GOLF_BODY.wrap(stripe, isFront: $0, to: $0 ? 1.65 : -1.65) }
  let flaps = createMudFlaps(axles: (1.2375, -1.2375), halfTrack: 0.705, wheelRadius: 0.305, width: 0.19, top: 0.27)
  let glasses = SIDES.map { createBox(0.13, 0.078, 0.002).translate($0 * GOLF_MIRROR.x, GOLF_MIRROR.y, GOLF_MIRROR.z + 0.022) }
  return [
    Mesh(mergeGeometries(buildBlack()), plastic),
    Mesh(mergeGeometries([buildBadge(GOLF_BODY.front(0, 0.667), facing: 1), buildBadge(GOLF_BODY.rear(0, 0.835), facing: -1), exhaust] + glasses), chrome),
    Mesh(mergeGeometries(stripes + [flaps]), painted),
    Mesh(mergeGeometries(indicators), amber),
  ]
}

func createGolfInside(eye: Vector3) -> [Mesh] {
  let cabin = StandardMaterial {
    $0.color = Color(hex: 0x0d0e10)
    $0.roughness = 0.9
    $0.isDoubleSided = true
  }
  let cage = StandardMaterial {
    $0.color = Color(hex: 0xb9bdc2)
    $0.roughness = 0.5
  }
  let linings = createLinings(GOLF_BODY, arches: GOLF_ARCHES, floor: 0.27, firewall: 0.8, bulkhead: -1.0, seatEye: eye)
  return [Mesh(mergeGeometries(linings), cabin), Mesh(createCage(GOLF_GLASSHOUSE, floor: 0.27, hoop: -0.42), cage)]
}
