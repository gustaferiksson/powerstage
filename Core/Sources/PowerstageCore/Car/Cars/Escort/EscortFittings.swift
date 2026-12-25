import Foundation

private func buildGrille() -> [Geometry] {
  let profile: Outline = [[-0.012, -0.06], [-0.012, -0.004], [-0.01, 0.016], [0.004, 0.018], [0.01, -0.004]]
  let edge = escortRounded(box(-0.672, 0.562, 0.672, 0.774), 0.03)
  let frame = (edge + [edge[0]]).enumerated().map { index, point -> [Vector3] in
    let along = edge[(index + 1) % edge.count] - edge[(index + edge.count - 1) % edge.count]
    let out = SIMD2(along.y, -along.x) / (along * along).sum().squareRoot()
    return profile.map { step in
      let place = point + out * step.x
      let skin = ESCORT_BODY.front(place.x, place.y)
      return Vector3(skin.x, skin.y, skin.z + step.y)
    }
  }
  let slats = range(0.588, 0.75, 8).map { y -> Geometry in
    let rows = [(0.004, -0.04), (0.0035, -0.016), (0, -0.012), (-0.0035, -0.016), (-0.004, -0.04)].map { up, out in
      range(-0.66, 0.66, 14).map { x in ESCORT_BODY.front(x, y) + Vector3(0, up, out) }
    }
    return createGrid(rows.map { $0.reversed() })
  }
  let back = [0.77, 0.566].map { y in range(0.668, -0.668, 14).map { x in ESCORT_BODY.front(x, y) - Vector3(0, 0, 0.058) } }
  return [creaseNormals(createGrid(frame), 0.5), createGrid(back)] + slats
}

/// Ducktail on the boot lid, highest at its trailing edge.
private func buildSpoiler() -> Geometry {
  let rows = range(-1, 1, 30).map { share -> [Vector3] in
    let x = share * 0.665
    let deck = follow(ESCORT_BODY.top, -2.05) + follow(ESCORT_BODY.crown, -2.05) * (1 - pow(x / 0.75, 2))
    let height = 0.052 * pow(max(0, 1 - pow(abs(share), 9)), 0.5)
    let back = ESCORT_BODY.rear(x, 0.86).z
    return [(back + 0.135, 0.0), (back + 0.06, height * 0.4), (back - 0.018, height), (back - 0.026, height - 0.008), (back - 0.012, height * 0.35), (back - 0.004, -0.02)].map { Vector3(x, deck + $0.1 - 0.002, $0.0) }
  }
  return creaseNormals(createGrid(rows.map { $0.reversed() }), 0.6)
}

private func buildMirror(_ side: Double) -> Geometry {
  let face = escortRounded(box(-0.075, -0.047, 0.075, 0.047), 0.022)
  let rings = [(0.0, 0.9), (0.0, 1.0), (0.018, 1.0), (0.04, 0.9), (0.058, 0.7), (0.068, 0.4), (0.071, 0.0)].map { ahead, scale in
    (face + [face[0]]).map { Vector3(ESCORT_MIRROR.x + $0.x * scale, ESCORT_MIRROR.y + $0.y * scale, ESCORT_MIRROR.z + ahead) }
  }
  let root = ESCORT_BODY.flank(0.875, 0.42) - Vector3(0.012, 0, 0)
  let arm = createTube([root, Vector3(0.755, 0.915, 0.41), Vector3(0.8, 0.96, 0.39)], 0.013)
  let left = mergeGeometries([createGrid(rings), arm])
  return side > 0 ? left : mirrorEscort(left)
}

private func mirrorEscort(_ geometry: Geometry) -> Geometry {
  let flat = geometry.toNonIndexed()
  for name in ["position", "normal"] {
    let values = flat.attributes[name]!
    for index in stride(from: 0, to: values.array.count, by: 9) {
      let corner = Array(values.array[index..<index + 9])
      for (to, from) in [(0, 0), (3, 6), (6, 3)] {
        (values.array[index + to], values.array[index + to + 1], values.array[index + to + 2]) = (-corner[from], corner[from + 1], corner[from + 2])
      }
    }
  }
  return flat
}

private func buildBlack() -> [Geometry] {
  let bumper: Outline = [[-0.004, 0.55], [0.034, 0.549], [0.044, 0.54], [0.047, 0.514], [0.044, 0.488], [0.034, 0.479], [-0.004, 0.478]]
  let bezels = ESCORT_LAMPS.flatMap { lamp in
    SIDES.map { side in
      let middle = ESCORT_BODY.front(side * lamp.x, lamp.y)
      return createRoundBezel(radius: lamp.radius, width: 0.011, depth: 0.082).translate(middle.x, middle.y, middle.z + 0.024)
    }
  }
  let wipers = [0.5, -0.05].map { x -> Geometry in
    let (foot, tip) = (ESCORT_GLASSHOUSE.front(x, 0.955), ESCORT_GLASSHOUSE.front(x - 0.42, 1.0))
    return createTube([foot, foot.lerp(tip, 0.5), tip].map { $0 + Vector3(0, 0.008, 0.016) }, 0.006)
  }
  let handles = SIDES.map { side -> Geometry in
    let place = ESCORT_BODY.flank(0.838, -0.47)
    return createBox(0.02, 0.024, 0.13).translate(side * (place.x + 0.004), place.y, place.z)
  }
  let scuttle = createGrid([0.0, 1].map { share in
    range(-0.7, 0.7, 14).map { x in
      let deck = follow(ESCORT_BODY.top, 0.47) + follow(ESCORT_BODY.crown, 0.47) * (1 - pow(x / 0.72, 2))
      return Vector3(x, 0.78 + share * (deck - 0.004 - 0.78), 0.47)
    }
  })
  return buildGrille() + bezels + wipers + handles + SIDES.map(buildMirror) + [ESCORT_AXLES.front, ESCORT_AXLES.rear].map(createEscortArchLiner) + [
    createEscortMoulding(bumper, isFront: true, inner: 0.43, end: 1.645),
    createEscortMoulding(bumper.map { $0 - [0, 0.012] }, isFront: false, inner: 0.4, end: -1.72),
    createMudFlaps(axles: ESCORT_AXLES, halfTrack: 0.71, wheelRadius: 0.305, width: 0.24, top: 0.33),
    buildSpoiler(), scuttle,
    createTube([Vector3(0, 1.375, -0.72), Vector3(0, 1.5, -0.76), Vector3(0, 1.66, -0.83)], 0.004),
    createBox(1.4, 0.03, 1.55).translate(0, 0.262, 0),
    createBox(0.94, 0.03, 0.9).translate(0, 0.3, 1.2),
    createBox(0.94, 0.03, 0.9).translate(0, 0.335, -1.25),
  ]
}

func createEscortFittings() -> [Mesh] {
  let plastic = StandardMaterial {
    $0.color = Color(hex: 0x131417)
    $0.roughness = 0.6
    $0.isDoubleSided = true
  }
  let chrome = StandardMaterial {
    $0.color = Color(hex: 0xb8bcc2)
    $0.roughness = 0.24
    $0.metalness = 1
    $0.isDoubleSided = true
  }
  let amber = StandardMaterial {
    $0.color = Color(hex: 0xe07a12)
    $0.roughness = 0.3
    $0.clearcoat = 1
  }
  let indicators = SIDES.map { side -> Geometry in
    let place = ESCORT_BODY.front(side * 0.585, 0.455)
    return createBox(0.13, 0.036, 0.04).rotateY(side * 0.04).translate(place.x, 0.458, place.z + 0.018)
  }
  let exhaust = createCylinder(top: 0.034, bottom: 0.034, height: 0.2, sides: 20, isOpen: true).rotateX(.pi / 2).translate(-0.4, 0.31, -1.94)
  return [Mesh(mergeGeometries(buildBlack()), plastic), Mesh(exhaust, chrome), Mesh(mergeGeometries(indicators), amber)]
}

func createEscortInside(eye: Vector3) -> [Mesh] {
  let cabin = StandardMaterial {
    $0.color = Color(hex: 0x0d0e10)
    $0.roughness = 0.9
    $0.isDoubleSided = true
  }
  let cage = StandardMaterial {
    $0.color = Color(hex: 0xb9bdc2)
    $0.roughness = 0.5
  }
  let linings = createLinings(ESCORT_BODY, arches: [], floor: 0.27, firewall: 0.53, bulkhead: -1.1, seatEye: eye)
  return [Mesh(mergeGeometries(linings), cabin), Mesh(createCage(ESCORT_GLASSHOUSE, floor: 0.27, hoop: -0.58), cage)]
}
