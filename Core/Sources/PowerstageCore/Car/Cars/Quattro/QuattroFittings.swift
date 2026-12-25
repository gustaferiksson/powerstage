import Foundation

let QUATTRO_MIRROR = Vector3(0.895, 1.005, 0.34)

private func buildGrille() -> [Geometry] {
  let deep = QUATTRO_BODY.shrunk(by: 0.05)
  let (columns, ends) = (range(-0.4, 0.4, 16), [0.6, 0.752])
  let back = createGrid(ends.map { y in columns.map { deep.front($0, y) } })
  let lids = ends.map { y in createGrid([columns.map { QUATTRO_BODY.front($0, y) - Vector3(0, 0, 0.004) }, columns.map { deep.front($0, y) }]) }
  let walls = SIDES.map { side in createGrid(ends.map { y in [QUATTRO_BODY.front(side * 0.4, y), deep.front(side * 0.4, y)] }) }
  let slats = stride(from: 0.615, to: 0.75, by: 0.0155).map { y in
    createGrid([0.003, -0.003].map { lift in columns.map { QUATTRO_BODY.front($0, y + lift) - Vector3(0, 0, 0.012) } })
  }
  return [back] + lids + walls + slats
}

private func buildSpoilerOpening() -> [Geometry] {
  let columns = range(-0.38, 0.38, 14)
  let shell: Outline = [[0.275, 0.004], [0.276, 0.06], [0.449, 0.06], [0.45, 0.004]]
  let back = createGrid(shell.map { level in columns.map { quattroSpoilerFront($0, level.x) - Vector3(0, 0, level.y) } })
  let bars = [0.318, 0.362, 0.406].map { y in createGrid([0.004, -0.004].map { lift in columns.map { quattroSpoilerFront($0, y + lift) - Vector3(0, 0, 0.014) } }) }
  let posts = [-0.19, 0, 0.19].map { x in createGrid([0.276, 0.449].map { y in [-0.006, 0.006].map { quattroSpoilerFront(x + $0, y) - Vector3(0, 0, 0.01) } }) }
  let walls = SIDES.map { side in createGrid([0.275, 0.45].map { y in [0.004, 0.06].map { quattroSpoilerFront(side * 0.374, y) - Vector3(0, 0, $0) } }) }
  return [back] + bars + posts + walls
}

private func buildVents() -> [Geometry] {
  let bonnet = SIDES.flatMap { side in
    range(0.89, 1.19, 6).map { z in
      let deck = follow(QUATTRO_BODY.top, z) + follow(QUATTRO_BODY.crown, z) * 0.8
      return createBox(0.38, 0.006, 0.05).rotateX(-0.42).translate(side * 0.36, deck + 0.008, z)
    }
  }
  let rear = range(0.7, 0.82, 5).map { y in
    createBox(0.8, 0.005, 0.03).rotateX(-0.5).translate(0, y, QUATTRO_BODY.rear(0, y).z - 0.004)
  }
  return bonnet + rear
}

private func buildBlack() -> [Geometry] {
  let bezels = SIDES.map { side in
    createRoundBezel(radius: QUATTRO_RALLY_LAMP.radius, width: 0.01, depth: 0.09).translate(side * QUATTRO_RALLY_LAMP.x, QUATTRO_RALLY_LAMP.y, QUATTRO_LAMP_FACE)
  }
  let door = QUATTRO_BODY.flank(0.9, 0.42).x
  let foot: Outline = [[door - 0.05, 0.89], [door + 0.006, 0.89], [0.845, 0.97], [0.845, 1.015], [0.79, 1], [door - 0.05, 0.945]]
  let mirrors = createRoundedMirrors(at: QUATTRO_MIRROR, size: [0.16, 0.106], corner: 0.018, foot: foot)
  let wipers = [0.5, -0.08].map { x -> Geometry in
    let (foot, tip) = (QUATTRO_GLASSHOUSE.front(x, 0.93), QUATTRO_GLASSHOUSE.front(x - 0.46, 0.99))
    return createTube([foot, foot.lerp(tip, 0.5) + Vector3(0, 0, 0.02), tip].map { $0 + Vector3(0, 0.008, 0.012) }, 0.006)
  }
  return buildGrille() + buildSpoilerOpening() + buildVents() + bezels + mirrors + wipers + [
    createQuattroSplitter(),
    createTube([Vector3(-0.2, 1.31, -0.5), Vector3(-0.2, 1.43, -0.55), Vector3(-0.2, 1.57, -0.62)], 0.004),
    createBox(1.55, 0.03, 1.46).translate(0, 0.26, 0),
    createBox(0.96, 0.03, 0.95).translate(0, 0.285, 1.2),
    createBox(0.96, 0.03, 0.95).translate(0, 0.32, -1.2),
  ]
}

private func buildRings(radius: Double, at middle: Vector3) -> [Geometry] {
  [-1.5, -0.5, 0.5, 1.5].map { step in
    createTube(range(0, .pi * 2.2, 18).map { Vector3(cos($0) * radius, sin($0) * radius, 0) }, radius * 0.13).translate(middle.x + step * radius * 1.42, middle.y, middle.z)
  }
}

func createQuattroFittings(trim: Int) -> [Mesh] {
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
  let rings = buildRings(radius: 0.036, at: Vector3(0, 0.676, QUATTRO_BODY.front(0, 0.676).z + 0.004))
  let exhaust = createCylinder(top: 0.048, bottom: 0.048, height: 0.22, sides: 24, isOpen: true).rotateX(.pi / 2).translate(0.5, 0.3, -1.86)
  let glasses = SIDES.map { side in
    createPlane(width: 0.14, height: 0.088).rotateY(.pi).translate(side * QUATTRO_MIRROR.x, QUATTRO_MIRROR.y, QUATTRO_MIRROR.z + 0.021)
  }
  let indicators = SIDES.map { side in
    createGrid([0.502, 0.542].map { y in range(0.52, 0.7, 6).map { quattroSpoilerFront(side * $0, y) + Vector3(0, 0, 0.007) } })
  }
  let hooks = [Vector3(-0.3, 0.24, 2.12), Vector3(-0.3, 0.33, -1.9)].map { place in
    createTube(range(0, .pi * 2, 12).map { Vector3(0, cos($0) * 0.026, sin($0) * 0.026) }, 0.006).translate(place.x, place.y, place.z)
  }
  let shelf: Outline = [[-1.72, 1.052], [-1.76, 1.064], [-2.08, 1.088], [-2.08, 1.072], [-1.76, 1.042]]
  let flaps = createMudFlaps(axles: (1.11, -1.11), halfTrack: 0.77, wheelRadius: 0.32, width: 0.25, top: 0.32)
  return [
    Mesh(mergeGeometries(buildBlack()), plastic),
    Mesh(mergeGeometries(rings + glasses + [exhaust]), chrome),
    Mesh(mergeGeometries(hooks + [flaps, createSidePanel(shelf, x: 0, width: 1.45, bevel: 0.002)]), painted),
    Mesh(mergeGeometries(indicators), amber),
  ]
}

func createQuattroInside(eye: Vector3) -> [Mesh] {
  let cabin = StandardMaterial {
    $0.color = Color(hex: 0x0d0e10)
    $0.roughness = 0.9
    $0.isDoubleSided = true
  }
  let cage = StandardMaterial {
    $0.color = Color(hex: 0xb9bdc2)
    $0.roughness = 0.5
  }
  let linings = createLinings(QUATTRO_BODY, arches: QUATTRO_ARCHES, floor: 0.29, firewall: 0.62, bulkhead: -0.8, seatEye: eye)
  return [Mesh(mergeGeometries(linings), cabin), Mesh(createCage(QUATTRO_GLASSHOUSE, floor: 0.29, hoop: -0.42), cage)]
}
