import Foundation

let DELTA_MIRROR = Vector3(0.885, 0.99, 0.5)

func createDeltaBadges() -> [Geometry] {
  let hatch = DELTA_BODY.rear(0, 0.69).z - 0.006
  let grille = DELTA_BODY.front(0, 0.67).z
  let places = [Vector3(0, 0.71, grille + 0.012), Vector3(0.27, 0.64, grille + 0.004), Vector3(-0.25, 0.64, grille + 0.004), Vector3(0.45, 0.69, hatch), Vector3(-0.43, 0.69, hatch)]
  return zip(DELTA_BADGES, places).map { badge, place in
    let plate = createPlane(width: badge.size.x, height: badge.size.y).translate(badge.art.x, badge.art.y, 0)
    let painted = DELTA_SHEET.project(plate) { _ in .front }.translate(-badge.art.x, -badge.art.y, 0).scale(0.5)
    return painted.rotateY(place.z > 0 ? 0 : .pi).translate(place.x, place.y, place.z)
  }
}

private func buildFrame(_ corners: Outline, width: Double, depth: Double, at z: Double) -> [Geometry] {
  zip(corners, corners.dropFirst() + [corners[0]]).map { from, to in
    let along = to - from
    let side = SIMD2(-along.y, along.x) * (width / 2 / (along.x * along.x + along.y * along.y).squareRoot())
    return createPlate([from - side, to - side, to + side, from + side], depth: depth, bevel: 0.0015).translate(0, 0, z)
  }
}

private let GRILLE: Outline = [[0.052, 0.744], [0.018, 0.655], [0.018, 0.597], [0.355, 0.597], [0.368, 0.744]]

private func buildNosePanel() -> [Geometry] {
  let deep = DELTA_BODY.shrunk(by: 0.045)
  let columns = range(-0.73, 0.73, 20)
  let back = createGrid([0.58, 0.762].map { y in columns.map { deep.front($0, y) } })
  let lids = [0.584, 0.758].map { y in createGrid([columns.map { DELTA_BODY.front($0, y) - Vector3(0, 0, 0.004) }, columns.map { deep.front($0, y) }]) }
  let ends = SIDES.map { side in createGrid([0.58, 0.762].map { y in [DELTA_BODY.front(side * 0.727, y), deep.front(side * 0.727, y)] }) }
  let slats = SIDES.flatMap { side in
    stride(from: 0.04, to: 0.36, by: 0.0155).map { x in createBox(0.0045, 0.15, 0.016).translate(side * x, 0.67, DELTA_BODY.front(x, 0.67).z - 0.012) }
  }
  return [back] + lids + ends + slats
}

private func buildBlack() -> [Geometry] {
  let bezels = DELTA_HEADLAMPS.flatMap { x, radius in
    SIDES.map { side in
      let middle = DELTA_BODY.front(side * x, DELTA_LAMP_HEIGHT)
      return createRoundBezel(radius: radius, width: 0.007, depth: 0.035).translate(middle.x, middle.y, middle.z - 0.013)
    }
  }
  let skirt: Outline = [[-0.03, 0.318], [0.018, 0.306], [0.026, 0.295], [0.024, 0.215], [-0.06, 0.205]]
  let skirts = SIDES.map { side in
    creaseNormals(createGrid([-0.93, -0.92, 0, 0.92, 0.93].map { z in
      skirt.map { Vector3(side * (0.8 + (abs(z) > 0.925 ? -0.05 : $0.x)), $0.y, z) }
    }), 0.4)
  }
  let door = DELTA_BODY.flank(0.88, 0.58).x
  let foot: Outline = [[door - 0.05, 0.875], [door + 0.006, 0.875], [0.835, 0.955], [0.835, 1.0], [0.78, 0.985], [door - 0.05, 0.93]]
  let mirrors = createRoundedMirrors(at: DELTA_MIRROR, size: [0.16, 0.106], corner: 0.018, foot: foot)
  let wipers = [0.5, -0.08].map { x -> Geometry in
    let (foot, tip) = (DELTA_GLASSHOUSE.front(x, 0.905), DELTA_GLASSHOUSE.front(x - 0.46, 0.965))
    return createTube([foot, foot.lerp(tip, 0.5) + Vector3(0, 0, 0.02), tip].map { $0 + Vector3(0, 0.008, 0.012) }, 0.006)
  }
  let hatchWiper = [DELTA_GLASSHOUSE.rear(-0.05, 0.99), DELTA_GLASSHOUSE.rear(0.2, 1.045), DELTA_GLASSHOUSE.rear(0.46, 1.05)].map { $0 + Vector3(0, 0.012, -0.012) }
  return buildNosePanel() + bezels + skirts + mirrors + wipers + [
    createTube(hatchWiper, 0.006),
    createTube([Vector3(-0.2, 1.36, -0.75), Vector3(-0.2, 1.48, -0.8), Vector3(-0.2, 1.62, -0.87)], 0.004),
    createGrid([(0.306, 0.002), (0.307, 0.035), (0.38, 0.035), (0.44, 0.035), (0.53, 0.035), (0.531, 0.002)].map { y, back in range(-0.66, 0.66, 16).map { deltaBumperFront($0, y) - Vector3(0, 0, back) } }),
    createBox(1.44, 0.03, 3.1).translate(0, 0.27, 0),
  ]
}

func createDeltaFittings(trim: Int) -> [Mesh] {
  let plastic = StandardMaterial {
    $0.color = Color(hex: 0x131417)
    $0.roughness = 0.62
    $0.isDoubleSided = true
  }
  let chrome = StandardMaterial {
    $0.color = Color(hex: 0xd8dbdf)
    $0.roughness = 0.26
    $0.metalness = 0.75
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
    $0.isDoubleSided = true
  }
  let nose = DELTA_BODY.front(0.36, 0.67).z
  let halves = [GRILLE, mirror(GRILLE)]
  let frame = halves.flatMap { buildFrame($0, width: 0.013, depth: 0.018, at: nose) }
  let edges = halves.flatMap { half in
    let middle = half.reduce(SIMD2(), +) / Double(half.count)
    return buildFrame(half.map { middle + ($0 - middle) * [0.95, 0.885] }, width: 0.0045, depth: 0.005, at: nose + 0.006)
  }
  let exhausts = SIDES.map { createCylinder(top: 0.034, bottom: 0.034, height: 0.2, sides: 24, isOpen: true).rotateX(.pi / 2).translate($0 * 0.52, 0.31, -1.86) }
  let indicators = SIDES.map { side in
    createGrid([0.447, 0.518].map { y in range(0.47, 0.63, 6).map { deltaBumperFront(side * $0, y) + Vector3(0, 0, 0.007) } })
  }
  let hooks = [Vector3(-0.3, 0.29, 1.885), Vector3(0.28, 0.35, -1.89)].map { place in
    createTube(range(0, .pi * 2, 12).map { Vector3(0, cos($0) * 0.026, sin($0) * 0.026) }, 0.006).translate(place.x, place.y, place.z)
  }
  let flaps = createMudFlaps(axles: (1.24, -1.24), halfTrack: 0.725, wheelRadius: 0.31, width: 0.21, top: 0.3)
  let mirrors = SIDES.map { side in
    createPlane(width: 0.14, height: 0.088).rotateY(.pi).translate(side * DELTA_MIRROR.x, DELTA_MIRROR.y, DELTA_MIRROR.z + 0.021)
  }
  return [
    Mesh(mergeGeometries(buildBlack()), plastic),
    Mesh(mergeGeometries(frame + exhausts + mirrors), chrome),
    Mesh(mergeGeometries(edges + hooks + [flaps]), painted),
    Mesh(mergeGeometries(indicators), amber),
  ]
}

func createDeltaInside(eye: Vector3) -> [Mesh] {
  let cabin = StandardMaterial {
    $0.color = Color(hex: 0x0d0e10)
    $0.roughness = 0.9
    $0.isDoubleSided = true
  }
  let cage = StandardMaterial {
    $0.color = Color(hex: 0xb9bdc2)
    $0.roughness = 0.5
  }
  let linings = createLinings(DELTA_BODY, arches: DELTA_ARCHES, floor: 0.29, firewall: 0.8, bulkhead: -1.0, seatEye: eye)
  return [Mesh(mergeGeometries(linings), cabin), Mesh(createCage(DELTA_GLASSHOUSE, floor: 0.29, hoop: -0.3), cage)]
}
