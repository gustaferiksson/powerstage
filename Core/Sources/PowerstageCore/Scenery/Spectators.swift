import Foundation

private let FINE_CELL = 0.028
private let COARSE_CELL = 0.045
private let DETAIL_DISTANCE = 45.0
private let COLD_JACKETS = [0x1f3d6b, 0xb3261e, 0x20242a, 0xd9731a, 0x3a5a3c, 0x5c6470, 0xd8b021, 0x1d6f7a, 0x6d2f4c, 0x24282e]
private let WARM_JACKETS = [0xe8e2d2, 0xd9cdb0, 0xb3261e, 0x2f6f8f, 0xf0ede6, 0xc98a3a, 0x5b7f6a, 0xe2d4b8]
private let TAPE_GAP = 3.3
private let TAPE_SPAN = 2.4
private let BANNER_HEIGHT = 0.85
private let UP = Vector3(0, 1, 0)

private struct Arm {
  let elbow: Vector3
  let hand: Vector3
}

private struct Stance {
  let left: Arm
  let right: Arm
}

private let WAVING = 2
private let POSES = [
  Stance(left: Arm(elbow: Vector3(-0.31, 1.13, -0.05), hand: Vector3(-0.2, 0.96, 0.14)), right: Arm(elbow: Vector3(0.31, 1.13, -0.05), hand: Vector3(0.2, 0.96, 0.14))),
  Stance(left: Arm(elbow: Vector3(-0.28, 1.14, 0.06), hand: Vector3(-0.08, 1.2, 0.27)), right: Arm(elbow: Vector3(0.28, 1.14, 0.06), hand: Vector3(0.09, 1.24, 0.27))),
  Stance(left: Arm(elbow: Vector3(-0.31, 1.13, -0.03), hand: Vector3(-0.27, 0.9, 0.08)), right: Arm(elbow: Vector3(0.38, 1.52, 0.08), hand: Vector3(0.42, 1.8, 0.14))),
  Stance(left: Arm(elbow: Vector3(-0.37, 1.55, 0.06), hand: Vector3(-0.33, 1.84, 0.12)), right: Arm(elbow: Vector3(0.37, 1.55, 0.06), hand: Vector3(0.33, 1.84, 0.12))),
]

private struct FigureParts {
  let jacket: Double
  let trousers: Double
  let hat: Double
  let skin: Double
  let dark: Double

  var distance: Double { min(smoothUnion(jacket, trousers, 0.012), hat, skin, dark) }
  var garment: SIMD4<Float> { SIMD4<Float>(SIMD4(jacket, trousers, hat, skin) - dark) }
}

private func measureWinterFigure(_ point: Vector3, _ pose: Stance) -> FigureParts {
  let (x, y, z) = (point.x, point.y, point.z)
  let side = x < 0 ? -1.0 : 1.0
  let folds = 0.008 * noise(x * 13 + 5, y * 17 + z * 9)

  let thigh = taperedCapsule(point, Vector3(side * 0.085, 0.9, 0), Vector3(side * 0.105, 0.5, 0.025), 0.1, 0.078)
  let shin = taperedCapsule(point, Vector3(side * 0.105, 0.5, 0.025), Vector3(side * 0.12, 0.13, -0.01), 0.078, 0.078)
  let trousers = smoothUnion(thigh, shin, 0.03) + folds
  let boots = taperedCapsule(point, Vector3(side * 0.12, 0.05, -0.04), Vector3(side * 0.145, 0.04, 0.13), 0.058, 0.052)

  let quilting = 0.006 * abs(sin(y * 34))
  let torso = taperedCapsule(Vector3(x, y, z * 1.3), Vector3(0, 0.93, 0), Vector3(0, 1.34, 0), 0.165, 0.18)
  let shoulders = taperedCapsule(point, Vector3(-0.15, 1.39, -0.01), Vector3(0.15, 1.39, -0.01), 0.085, 0.085)
  let collar = taperedCapsule(point, Vector3(0, 1.44, 0), Vector3(0, 1.555, 0.004), 0.088, 0.079)
  let arm = x < 0 ? pose.left : pose.right
  let upperArm = taperedCapsule(point, Vector3(side * 0.19, 1.39, -0.01), arm.elbow, 0.075, 0.066)
  let forearm = taperedCapsule(point, arm.elbow, arm.hand, 0.066, 0.052)
  let body = max(smoothUnion(smoothUnion(torso, shoulders, 0.09), collar, 0.04), 0.83 - y)
  let jacket = smoothUnion(body, smoothUnion(upperArm, forearm, 0.025), 0.035) + folds - quilting
  let mittens = taperedCapsule(point, arm.hand, arm.hand + (arm.hand - arm.elbow) * 0.28, 0.042, 0.046)

  let face = (Vector3(x / 0.076, (y - 1.635) / 0.112, (z - 0.018) / 0.094).length - 1) * 0.08
  let nose = taperedCapsule(point, Vector3(0, 1.655, 0.105), Vector3(0, 1.622, 0.122), 0.009, 0.014)
  let skin = smoothUnion(face, nose, 0.018)
  let dome = (Vector3(x / 0.094, (y - 1.69) / 0.115, z / 0.106).length - 1) * 0.095
  let pompom = Vector3(x, y - 1.825, z + 0.01).length - 0.036 - 0.006 * noise(x * 90, y * 90 + z * 70)
  let cap = max(dome, 1.655 - y + z * 0.4)

  return FigureParts(jacket: jacket, trousers: trousers, hat: min(cap, pompom), skin: skin, dark: min(boots, mittens))
}

private func measureSummerFigure(_ point: Vector3, _ pose: Stance) -> FigureParts {
  let (x, y, z) = (point.x, point.y, point.z)
  let side = x < 0 ? -1.0 : 1.0
  let folds = 0.006 * noise(x * 13 + 5, y * 17 + z * 9)

  let thigh = taperedCapsule(point, Vector3(side * 0.08, 0.84, 0), Vector3(side * 0.105, 0.5, 0.02), 0.088, 0.068)
  let shin = taperedCapsule(point, Vector3(side * 0.105, 0.5, 0.02), Vector3(side * 0.12, 0.1, -0.01), 0.066, 0.06)
  let trousers = smoothUnion(thigh, shin, 0.03) + folds
  let shoes = taperedCapsule(point, Vector3(side * 0.12, 0.04, -0.04), Vector3(side * 0.145, 0.032, 0.13), 0.052, 0.045)

  let arm = x < 0 ? pose.left : pose.right
  let shoulder = Vector3(side * 0.17, 1.385, -0.01)
  let cuff = shoulder + (arm.elbow - shoulder) * 0.62
  let knuckles = arm.hand + (arm.hand - arm.elbow) * 0.32
  let torso = taperedCapsule(Vector3(x, y, z * 1.4), Vector3(0, 0.84, 0), Vector3(0, 1.32, 0), 0.152, 0.158)
  let shoulders = taperedCapsule(point, Vector3(-0.14, 1.385, -0.01), Vector3(0.14, 1.385, -0.01), 0.068, 0.068)
  let sleeve = taperedCapsule(point, shoulder, cuff, 0.062, 0.064)
  let jacket = smoothUnion(max(smoothUnion(torso, shoulders, 0.09), 0.85 - y), sleeve, 0.035) + folds

  let bareArm = smoothUnion(taperedCapsule(point, shoulder, arm.elbow, 0.046, 0.041), taperedCapsule(point, arm.elbow, arm.hand, 0.041, 0.029), 0.02)
  let palm = taperedCapsule(point, arm.hand, knuckles, 0.032, 0.036)
  let neck = taperedCapsule(point, Vector3(0, 1.42, -0.01), Vector3(0, 1.57, 0), 0.056, 0.052)
  let face = ellipsoid(point, Vector3(0, 1.635, 0.018), Vector3(0.076, 0.112, 0.094))
  let nose = taperedCapsule(point, Vector3(0, 1.655, 0.105), Vector3(0, 1.622, 0.122), 0.009, 0.014)
  let head = smoothUnion(smoothUnion(face, nose, 0.018), neck, 0.02)

  let hair = max(ellipsoid(point, Vector3(0, 1.655, -0.004), Vector3(0.086, 0.112, 0.101)), z + 0.35 * (1.66 - y) - 0.02, 1.575 - y)
  let crown = max(ellipsoid(point, Vector3(0, 1.69, 0), Vector3(0.093, 0.092, 0.107)), 1.69 - y)
  let peak = max(ellipsoid(point, Vector3(0, 1.7, 0.125), Vector3(0.082, 0.026, 0.105)), 0.04 - z)

  return FigureParts(jacket: jacket, trousers: trousers, hat: min(crown, peak), skin: min(head, smoothUnion(bareArm, palm, 0.015)), dark: min(shoes, hair))
}

private func sculptFigure(_ pose: Stance, isWarm: Bool, cell: Double) -> Geometry {
  let measure = isWarm ? measureSummerFigure : measureWinterFigure
  return sculpt(Sculpture(
    cell: cell, from: Vector3(-0.63, -0.03, -0.34), to: Vector3(0.63, 2.15, 0.46),
    distance: { measure($0, pose).distance }, garment: { measure($0, pose).garment }
  ))
}

private func sewFlag() -> Geometry {
  let cloth = createPlane(width: 1.05, height: 0.69, columns: 20, rows: 6).translate(0.955, 2.42, 0.14)
  let pole = createCylinder(top: 0.011, bottom: 0.011, height: 1.3, sides: 6).translate(0.43, 2.12, 0.14)
  return mergeGeometries([cloth, fillUvs(pole, 0.004)])
}

private func paintBanner(_ canvas: Canvas) {
  let (width, height) = (Double(canvas.width), Double(canvas.height))
  canvas.fillStyle = "#c4122c"
  canvas.fillRect(0, 0, width, height)
  canvas.fillStyle = "#14171c"
  canvas.fillRect(0, height * 0.86, width, height * 0.14)
  canvas.fillStyle = "#f7f8fa"
  canvas.fillRect(0, height * 0.82, width, height * 0.04)
  canvas.setFont(.avenirCondensedHeavyItalic, 190)
  canvas.fillText("POWERSTAGE", width / 2, height * 0.42, maxWidth: width * 0.88)
}

private func paintCross(_ canvas: Canvas, field: Canvas.Style, cross: Canvas.Style) {
  canvas.fillStyle = field
  canvas.fillRect(0, 0, 512, 320)
  canvas.fillStyle = cross
  canvas.fillRect(160, 0, 64, 320)
  canvas.fillRect(0, 128, 512, 64)
}

private func paintChequers(_ canvas: Canvas) {
  canvas.fillStyle = "#f3f4f6"
  canvas.fillRect(0, 0, 512, 320)
  canvas.fillStyle = "#14171c"
  for square in 0..<40 where (square + square / 8) % 2 == 0 {
    canvas.fillRect(Double(square % 8 * 64), Double(square / 8 * 64), 64, 64)
  }
}

private let COLD_FLAGS: [(Canvas) -> Void] = [
  { paintCross($0, field: "#0a5a9c", cross: "#f5c400") },
  { paintCross($0, field: "#f3f4f6", cross: "#0b3a82") },
]
private let WARM_FLAGS = [paintBanner, paintChequers]

private func printFlag(_ paint: (Canvas) -> Void) -> Texture {
  paintTexture(width: 512, height: 320, isSrgb: true) { canvas in
    paint(canvas)
    canvas.fillStyle = "#6b5136"
    canvas.fillRect(0, 0, 8, 320)
  }
}

private func stretchTape() -> Geometry {
  let geometry = createPlane(width: 1, height: 0.075, columns: 16)
  let position = geometry.position
  for vertex in 0..<position.count {
    let point = position.vector(vertex)
    let y = Double(Float(point.y - 0.09 * (1 - 4 * point.x * point.x)))
    position.set(vertex, Vector3(point.x, y, 0.02 * sin(point.x * 11) * (y > 0 ? 1 : -1)))
  }
  geometry.computeVertexNormals()
  return geometry
}

private struct Crowd {
  let z: Double
  let side: Double
  let people: Int
  let isShow: Bool
}

struct Gathering {
  let objects: [InstancedMesh]
  let setDistance: (Double) -> Void
}

final class Spectators {
  private let figures: [(fine: Geometry, coarse: Geometry)]
  private let clothing: StandardMaterial
  private let jackets: [Color]
  private let tapeGeometry = stretchTape()
  private let tapeMaterial: StandardMaterial
  private let stakeGeometry = createCylinder(top: 0.018, bottom: 0.022, height: 1.5, sides: 8)
  private let stakeMaterial: StandardMaterial
  private let flagGeometry = sewFlag()
  private let flagMaterials: [StandardMaterial]
  private let bannerGeometry = createPlane(width: 1, height: BANNER_HEIGHT, columns: 12, rows: 4)
  private let bannerMaterial: StandardMaterial

  init(_ grain: Texture, _ stage: StageId) {
    let isWarm = !stage.hasSnow
    let sculpted = concurrentMap(POSES.count * 2) { slot in
      sculptFigure(POSES[slot / 2], isWarm: isWarm, cell: slot % 2 == 0 ? FINE_CELL : COARSE_CELL)
    }
    figures = POSES.indices.map { (sculpted[$0 * 2], sculpted[$0 * 2 + 1]) }
    clothing = StandardMaterial {
      $0.roughness = 0.82
      $0.variant = .clothing(isWarm: isWarm)
    }
    jackets = (isWarm ? WARM_JACKETS : COLD_JACKETS).map { Color(hex: $0) }
    tapeMaterial = StandardMaterial {
      $0.map = paintTexture(width: 512, height: 32, isSrgb: true) { canvas in
        canvas.fillStyle = "#f2f2f0"
        canvas.fillRect(0, 0, 512, 32)
        canvas.fillStyle = "#cf1a22"
        for stripe in 0..<8 { canvas.fillRect(Double(stripe * 64), 0, 32, 32) }
      }
      $0.isDoubleSided = true
      $0.roughness = 0.4
    }
    stakeMaterial = StandardMaterial {
      $0.color = Color(hex: 0x7a6248)
      $0.roughness = 0.9
      $0.bumpMap = grain
    }
    flagMaterials = (isWarm ? WARM_FLAGS : COLD_FLAGS).map { paint in
      StandardMaterial {
        $0.map = printFlag(paint)
        $0.isDoubleSided = true
        $0.roughness = 0.75
        $0.variant = .crowdFlag
      }
    }
    bannerMaterial = StandardMaterial {
      $0.map = paintTexture(width: 1024, height: 360, isSrgb: true, paint: paintBanner)
      $0.isDoubleSided = true
      $0.roughness = 0.6
      $0.variant = .banner
    }
  }

  private func findCorner(_ site: Site) -> Crowd? {
    let random = randomFrom(site.index * 9173 + 57)
    if site.index < 1 || random() > 0.65 { return nil }
    for start in [14.0, 20, 26] {
      let z = site.startZ + start
      let row = site.road.at(z)
      if abs(row.curvature) < 1.0 / 170 { continue }
      let outside = -jsSign(row.curvature)
      for side in [outside, -outside] where [-4.0, 0, 4].allSatisfy({ site.forestDensity(z + $0, side * (row.halfWidth + 4.5)) < 0.12 && site.isLevel(z + $0, side) }) {
        return Crowd(z: z, side: side, people: 4 + Int(random() * 8), isShow: false)
      }
    }
    return nil
  }

  private func findCrowds(_ site: Site) -> [Crowd] {
    let road = site.road
    let stops = [(52, 9), (road.finishArc - 9, 13)] + road.jumps.map { ($0.lip + 5, 14) } + road.crowds.map { ($0, 8) } + road.chicanes.map { ($0.entry.end, 12) }
    let shows = stops.map { (z: road.zAtArc($0), people: $1) }.filter { $0.z >= site.startZ && $0.z < site.endZ }
    if shows.isEmpty { return findCorner(site).map { [$0] } ?? [] }
    return shows.flatMap { show in [-1, 1].map { Crowd(z: show.z, side: $0, people: show.people, isShow: true) } }
  }

  func gather(_ site: Site, _ colliders: inout [Collider]) -> Gathering? {
    let crowds = findCrowds(site)
    if crowds.isEmpty { return nil }
    let random = randomFrom(site.index * 1553 + 7)
    var stakes: [Matrix4] = []
    var tapes: [Matrix4] = []
    var banners: [Matrix4] = []
    var matrices: [[Matrix4]] = POSES.map { _ in [] }
    var colors: [[Color]] = POSES.map { _ in [] }
    var flags: [[Matrix4]] = flagMaterials.map { _ in [] }

    for crowd in crowds {
      let (centreZ, side) = (crowd.z, crowd.side)
      let row = site.road.at(centreZ)
      let edge = row.halfWidth + TAPE_GAP
      let advance = site.road.advance(row)
      let spans = Int(ceil((Double(crowd.people) * 0.6 + 2) / TAPE_SPAN))
      let firstZ = centreZ - Double(spans) * TAPE_SPAN * advance / 2
      let posts = (0...spans).map { site.placeAt(firstZ + Double($0) * TAPE_SPAN * advance, side * edge) }
      stakes += posts.map { Matrix4(translation: $0 + Vector3(0, 0.4, 0)) }
      let stretched = zip(posts, posts.dropFirst()).map { post, next -> Matrix4 in
        let along = side > 0 ? next - post : post - next
        let middle = (post + next) * 0.5 + Vector3(0, crowd.isShow ? 0.12 + BANNER_HEIGHT / 2 : 1, 0)
        return Matrix4(position: middle, rotation: Quaternion(from: Vector3(1, 0, 0), to: along.normalized), scale: Vector3(along.length, 1, 1))
      }
      if crowd.isShow { banners += stretched } else { tapes += stretched }

      for person in 0..<crowd.people {
        let z = centreZ + ((Double(person) - Double(crowd.people - 1) / 2) * 0.6 + (random() - 0.5) * 0.4) * advance
        var position = site.placeAt(z, side * (edge + 0.5 + Double(person % 2) * 0.75 + random() * 0.4))
        let size = 0.93 + random() * 0.13
        let turn = Quaternion(axis: UP, angle: row.heading - side * .pi / 2 - side * 0.65 + (random() - 0.5) * 0.7)
        position.y -= 0.07
        let matrix = Matrix4(position: position, rotation: turn, scale: Vector3(size * (0.96 + random() * 0.14), size, size))
        let isKeen = crowd.isShow && random() < 0.5
        let pose = isKeen ? 2 + Int(random() * 2) : Int(random() * Double(POSES.count))
        matrices[pose].append(matrix)
        colors[pose].append(jackets[Int(random() * Double(jackets.count))])
        colliders.append(Collider(x: position.x + site.originX, z: position.z + site.originZ, radius: 0.3))
        if pose == WAVING && random() < 0.7 { flags[Int(random() * Double(flags.count))].append(matrix) }
      }
    }

    let figures = self.figures
    let people = figures.indices.map { InstancedMesh(figures[$0].fine, clothing, matrices: matrices[$0], colors: colors[$0]) }
    let props = [
      InstancedMesh(stakeGeometry, stakeMaterial, matrices: stakes),
      InstancedMesh(tapeGeometry, tapeMaterial, matrices: tapes),
      InstancedMesh(bannerGeometry, bannerMaterial, matrices: banners),
    ]
    let waved = zip(flags, flagMaterials).map { InstancedMesh(flagGeometry, $1, matrices: $0) }
    return Gathering(objects: people + props + waved) { distance in
      for (mesh, figure) in zip(people, figures) { mesh.geometry = distance < DETAIL_DISTANCE ? figure.fine : figure.coarse }
    }
  }
}
