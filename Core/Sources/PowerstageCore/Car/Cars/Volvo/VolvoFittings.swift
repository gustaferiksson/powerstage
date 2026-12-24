import Foundation

let VOLVO_MIRROR = Vector3(0.905, 1.0, 0.56)

private func buildMirror(_ side: Double) -> [Geometry] {
  // Rings from the glass to the front: [ahead of the glass, size].
  let rings: Outline = [[0.012, 0.86], [0, 0.92], [0, 1], [0.03, 1], [0.055, 0.93], [0.075, 0.8], [0.083, 0.62], [0.085, 0]]
  let shape = roundedBox(0.175, 0.108, 0.022)
  let housing = createGrid(rings.map { ring in
    (shape + [shape[0]]).map { Vector3(VOLVO_MIRROR.x + $0.x * ring.y, VOLVO_MIRROR.y + $0.y * ring.y, VOLVO_MIRROR.z + ring.x) }
  })
  let door = VOLVO_BODY.flank(0.92, 0.6).x
  let foot: Outline = [[door - 0.05, 0.905], [door + 0.008, 0.905], [0.85, 0.965], [0.85, 1.01], [0.79, 1.0], [door - 0.05, 0.955]]
  let arm = createPlate(foot, depth: 0.045, bevel: 0.006).translate(0, 0, VOLVO_MIRROR.z + 0.03)
  let parts = [creaseNormals(housing, 0.6), arm]
  return side > 0 ? parts : parts.map(mirrorVolvo)
}

private func mirrorVolvo(_ geometry: Geometry) -> Geometry {
  let flat = geometry.toNonIndexed()
  let corners = (0..<flat.position.count).map { flat.position.vector($0) }
  let turned = stride(from: 0, to: corners.count, by: 3).flatMap { [corners[$0], corners[$0 + 2], corners[$0 + 1]] }
  for (index, corner) in turned.enumerated() {
    flat.position.array[index * 3] = Float(-corner.x)
    flat.position.array[index * 3 + 1] = Float(corner.y)
    flat.position.array[index * 3 + 2] = Float(corner.z)
  }
  return creaseNormals(flat, 0.6)
}

/// The rubber strip along the shoulder, on both sides.
private func buildStrip() -> [Geometry] {
  let rows = range(-2.36, 2.0, 40).map { z -> [Vector3] in
    let (y, out) = (0.772, min(0.009, 0.001 + min(z + 2.36, 2 - z) * 0.2))
    return [(0.013, -0.004), (0.01, out), (-0.01, out), (-0.013, -0.004)].map { Vector3(VOLVO_BODY.flank(y + $0.0, z).x + $0.1, y + $0.0, z) }
  }
  return [creaseNormals(createGrid(rows), 0.5), creaseNormals(createGrid(mirrorRows(rows)), 0.5)]
}

private func buildBlack() -> [Geometry] {
  let bumper: Outline = [[-0.09, 0.556], [0.058, 0.553], [0.072, 0.543], [0.076, 0.52], [0.069, 0.515], [0.076, 0.51], [0.078, 0.478], [0.071, 0.473], [0.078, 0.468], [0.076, 0.42], [0.06, 0.4], [-0.09, 0.396]]
  let spoiler: Outline = [[-0.02, 0.325], [0.01, 0.31], [0.03, 0.2], [0.02, 0.194], [-0.05, 0.24]]
  let lip: Outline = [[-2.32, 0.876], [-2.38, 0.892], [-2.462, 0.912], [-2.466, 0.903], [-2.44, 0.848], [-2.32, 0.855]]
  let wipers = [0.5, -0.08].map { x -> Geometry in
    let (foot, tip) = (VOLVO_GLASSHOUSE.front(x, 0.945), VOLVO_GLASSHOUSE.front(x - 0.46, 0.985))
    return createTube([foot, foot.lerp(tip, 0.5) + Vector3(0, 0, 0.012), tip].map { $0 + Vector3(0, 0.008, 0.012) }, 0.006)
  }
  return SIDES.flatMap(buildMirror) + buildStrip() + buildGrille() + wipers + [
    VOLVO_BODY.wrap(bumper, isFront: true, to: 1.72).translate(0, 0, 0.05),
    VOLVO_BODY.wrap(bumper, isFront: false, to: -1.76).translate(0, 0, -0.03),
    VOLVO_BODY.wrap(spoiler, isFront: true, to: 1.74),
    createSidePanel(lip, x: 0, width: 1.42, bevel: 0.004),
    createTube([Vector3(0, 1.41, -0.9), Vector3(0, 1.53, -0.95), Vector3(0, 1.67, -1.02)], 0.004),
    createSidePanel([[1.9, 0.27], [1.6, 0.25], [-1.75, 0.255], [-2.1, 0.33], [-2.4, 0.38], [-2.4, 0.36], [-2.1, 0.31], [-1.75, 0.235], [1.6, 0.23], [1.9, 0.25]], x: 0, width: 1.5, bevel: 0.002),
  ]
}

/// The egg-crate in front of its black recess.
private func buildGrille() -> [Geometry] {
  let place = { (x: Double, y: Double) in VOLVO_BODY.front(x, y) }
  let upright = range(-0.275, 0.275, 19).map { x in createBox(0.004, 0.18, 0.02).translate(x, 0.663, place(x, 0.663).z + 0.002) }
  let level = range(0.587, 0.739, 6).flatMap { y in range(-0.2175, 0.2175, 3).map { x in createBox(0.146, 0.005, 0.02).translate(x, y, place(x, y).z + 0.004) } }
  return upright + level
}

/// The bar across the grille with the iron mark in the middle.
private func buildGrilleBar() -> Geometry {
  let middle = VOLVO_BODY.front(0, 0.663)
  let bar = createPlate([[-0.144, -0.079], [-0.116, -0.079], [0.144, 0.079], [0.116, 0.079]], depth: 0.01, bevel: 0.002).translate(middle.x, middle.y, middle.z + 0.008)
  let frame = createPlate(roundedBox(0.066, 0.074, 0.008), depth: 0.016, bevel: 0.003).translate(middle.x, middle.y, middle.z + 0.008)
  return mergeGeometries([bar, frame])
}

private func buildIronMark(_ middle: Vector3) -> Geometry {
  let ring = createTube(range(0, .pi * 2, 16).map { middle + Vector3(cos($0) * 0.017, sin($0) * 0.017 - 0.004, 0) }, 0.0028)
  let arrow = [[0.012, 0.008, 0.026, 0.022], [0.026, 0.022, 0.015, 0.022], [0.026, 0.022, 0.026, 0.011]].map { createTube([middle + Vector3($0[0], $0[1], 0), middle + Vector3($0[2], $0[3], 0)], 0.0024) }
  return mergeGeometries([ring] + arrow)
}

func createVolvoFittings() -> [Mesh] {
  let plastic = StandardMaterial {
    $0.color = Color(hex: 0x131417)
    $0.roughness = 0.62
    $0.isDoubleSided = true
  }
  let chrome = StandardMaterial {
    $0.color = Color(hex: 0xd4d8dc)
    $0.roughness = 0.34
    $0.metalness = 0.75
    $0.isDoubleSided = true
  }
  let yellow = StandardMaterial {
    $0.color = Color(hex: 0xf2b90c)
    $0.roughness = 0.6
    $0.isDoubleSided = true
  }
  let exhaust = createCylinder(top: 0.03, bottom: 0.03, height: 0.2, sides: 20, isOpen: true).rotateX(.pi / 2).translate(0.5, 0.34, -2.39)
  let glasses = SIDES.map { createBox(0.15, 0.085, 0.002).translate($0 * VOLVO_MIRROR.x, VOLVO_MIRROR.y, VOLVO_MIRROR.z + 0.022) }
  let flaps = createMudFlaps(axles: (1.325, -1.325), halfTrack: 0.69, wheelRadius: 0.315, width: 0.2, top: 0.3)
  let grille = VOLVO_BODY.front(0, 0.663)
  return [
    Mesh(mergeGeometries(buildBlack() + [createBox(0.05, 0.058, 0.004).translate(0, grille.y, grille.z + 0.028)]), plastic),
    Mesh(mergeGeometries([buildGrilleBar(), buildIronMark(Vector3(0, grille.y, grille.z + 0.031)), exhaust] + glasses), chrome),
    Mesh(flaps, yellow),
  ]
}

func createVolvoInside(eye: Vector3) -> [Mesh] {
  let cabin = StandardMaterial {
    $0.color = Color(hex: 0x0d0e10)
    $0.roughness = 0.9
    $0.isDoubleSided = true
  }
  let cage = StandardMaterial {
    $0.color = Color(hex: 0x1d5fae)
    $0.roughness = 0.5
  }
  let shelf = createBox(1.42, 0.02, 0.62).translate(0, 0.9, -1.33)
  let linings = createLinings(VOLVO_BODY, arches: VOLVO_ARCHES, floor: 0.28, firewall: 0.8, bulkhead: -1.02, seatEye: eye)
  return [Mesh(mergeGeometries(linings + [shelf]), cabin), Mesh(createCage(VOLVO_GLASSHOUSE, floor: 0.28, hoop: -0.44), cage)]
}
