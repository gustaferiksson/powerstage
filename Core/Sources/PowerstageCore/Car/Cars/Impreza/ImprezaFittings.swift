import Foundation

private func createMirrorPod(_ side: Double) -> Geometry {
  let (middle, half, depth) = (Vector3(0.905, 0.985, 0.64), SIMD2(0.098, 0.062), 0.13)
  let dome = range(0, 1, 9).map { SIMD2(pow(1 - pow(1 - $0, 2.2), 0.5), -$0 * depth) }
  let rings: Outline = dome + [[0.92, -depth], [0.9, 0.014 - depth], [0, 0.014 - depth]]
  let rows = rings.map { ring in
    range(.pi * 2, 0, 28).map { angle -> Vector3 in
      let (x, y) = (cos(angle), sin(angle))
      let size = pow(pow(abs(x), 2.8) + pow(abs(y), 2.8), -1 / 2.8) * ring.x
      return middle + Vector3(x * size * half.x, y * size * half.y, ring.y)
    }
  }
  let root = IMPREZA_BODY.flank(0.87, 0.6)
  let arms = [0.61, 0.56].map { z in
    createTube([Vector3(side * (root.x - 0.05), 0.885, z), Vector3(side * 0.79, 0.93, z), Vector3(side * 0.86, 0.955, z - 0.01)], 0.02)
  }
  return mergeGeometries([creaseNormals(createGrid(side > 0 ? rows : mirrorRows(rows)), 0.7)] + arms)
}

private func buildBlack(_ mouths: Geometry) -> [Geometry] {
  let lip: Outline = [[-0.01, 0.255], [0.018, 0.25], [0.03, 0.215], [0.024, 0.2], [-0.03, 0.205]]
  let wipers = [0.5, -0.1].map { x -> Geometry in
    let (foot, tip) = (IMPREZA_GLASSHOUSE.front(x, 0.93), IMPREZA_GLASSHOUSE.front(x - 0.5, 0.97))
    return createTube([foot, foot.lerp(tip, 0.5) + Vector3(0, 0, 0.03), tip].map { $0 + Vector3(0, 0.012, 0.012) }, 0.007)
  }
  let slats = [0.588, 0.627].map { y in
    ImprezaPanel(inner: (0, 0), outer: (0.35, 0.35), lower: [[0, y]], upper: [[0, y + 0.007]], isFront: true).surface(out: -0.018, rows: 1)
  }
  return wipers + slats + [mouths, createMirrorPod(1), createMirrorPod(-1)] + [
    IMPREZA_HEADLAMP.walls(depth: 0.036), IMPREZA_GRILLE.walls(depth: 0.05), IMPREZA_MOUTH.walls(depth: 0.055),
    IMPREZA_BODY.wrap(lip, isFront: true, to: 1.66),
    createMudFlaps(axles: (1.26, -1.26), halfTrack: 0.73, wheelRadius: 0.32, width: 0.23, top: 0.32),
    createTube([Vector3(0.3, 1.34, -0.75), Vector3(0.3, 1.5, -0.8), Vector3(0.3, 1.64, -0.87)], 0.004),
    createBox(1.5, 0.03, 3.3).translate(0, 0.24, 0),
  ]
}

private func buildBadge() -> Geometry {
  let half = SIMD2(0.05, 0.029)
  let ring = createTube(range(0, .pi * 2, 20).map { imprezaSkin(cos($0) * half.x, 0.611 + sin($0) * half.y, isFront: true, out: 0.012) }, 0.004)
  let stars: [(SIMD2<Double>, Double)] = [([0.022, 0.008], 0.011), ([-0.004, 0.012], 0.007), ([-0.022, 0.006], 0.007), ([0.004, -0.006], 0.007), ([-0.012, -0.012], 0.007), ([0.02, -0.013], 0.007)]
  let points = stars.map { middle, size -> Geometry in
    let outline = (0..<8).map { step -> SIMD2<Double> in
      let radius = step % 2 == 0 ? size : size * 0.35
      return SIMD2(cos(Double(step) * .pi / 4), sin(Double(step) * .pi / 4)) * radius
    }
    let place = imprezaSkin(middle.x, 0.611 + middle.y, isFront: true, out: 0.012)
    return createPlate(outline, depth: 0.003, bevel: 0).translate(place.x, place.y, place.z)
  }
  return mergeGeometries([ring] + points)
}

func createImprezaFittings(mouths: Geometry) -> [Mesh] {
  let plastic = StandardMaterial {
    $0.color = Color(hex: 0x111215)
    $0.roughness = 0.55
    $0.isDoubleSided = true
  }
  let chrome = StandardMaterial {
    $0.color = Color(hex: 0xb8bcc2)
    $0.roughness = 0.25
    $0.metalness = 1
    $0.isDoubleSided = true
  }
  let amber = StandardMaterial {
    $0.color = Color(hex: 0xe0700f)
    $0.roughness = 0.3
    $0.clearcoat = 1
  }
  let bar = ImprezaPanel(inner: (0, 0), outer: (0.345, 0.352), lower: [[0, 0.602]], upper: [[0, 0.619]], isFront: true)
  let exhaust = createCylinder(top: 0.045, bottom: 0.045, height: 0.2, sides: 28, isOpen: true).rotateX(.pi / 2).translate(0.42, 0.275, -2.12)
  return [
    Mesh(mergeGeometries(buildBlack(mouths)), plastic),
    Mesh(mergeGeometries([bar.surface(out: -0.006, rows: 2, bulge: 0.004), buildBadge(), exhaust]), chrome),
    Mesh(IMPREZA_INDICATOR.surface(out: 0.001, rows: 4, bulge: 0.004), amber),
  ]
}

func createImprezaInside(eye: Vector3) -> [Mesh] {
  let cabin = StandardMaterial {
    $0.color = Color(hex: 0x0a0b0d)
    $0.roughness = 0.9
    $0.isDoubleSided = true
  }
  let cage = StandardMaterial {
    $0.color = Color(hex: 0xb9bdc2)
    $0.roughness = 0.5
  }
  let linings = createLinings(IMPREZA_BODY, arches: IMPREZA_ARCHES, floor: 0.27, firewall: 0.75, bulkhead: -1.15, seatEye: eye)
  return [Mesh(mergeGeometries(linings + [IMPREZA_GRILLE.surface(out: -0.05, rows: 1)]), cabin), Mesh(createCage(IMPREZA_CAGE_SPACE, floor: 0.27, hoop: -0.36), cage)]
}
