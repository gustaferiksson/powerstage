import Foundation

private let POLE_SPACING = 20.0
private let BOARD_SPACING = 1000.0
private let SHARP_RADIUS = 40.0
private let RAIL_SPAN = 2.0
private let RAIL_PROFILE: Outline = [
  [0.07, 0.42], [0, 0.46], [0, 0.53], [0.06, 0.57], [0.06, 0.61], [0, 0.65], [0, 0.72], [0.07, 0.76],
  [0.09, 0.76], [0.02, 0.73], [0.02, 0.64], [0.08, 0.61], [0.08, 0.57], [0.02, 0.54], [0.02, 0.45], [0.09, 0.42],
]

private let poleGeometry = createCylinder(top: 0.022, bottom: 0.022, height: 1.7, sides: 6)
private let bandGeometry = createCylinder(top: 0.025, bottom: 0.025, height: 0.22, sides: 6)
private func plain(_ hex: Int, roughness: Float, metalness: Float = 0, nightGlow: Float = 0) -> StandardMaterial {
  StandardMaterial {
    $0.color = Color(hex: hex)
    $0.roughness = roughness
    $0.metalness = metalness
    $0.nightGlow = nightGlow
  }
}
private let loosePoles = (pole: plain(0xe23a12, roughness: 0.6, nightGlow: 0.6), band: plain(0xf4f6f8, roughness: 0.35, nightGlow: 3), girth: 1.0, height: 1.0)
private let pavedPoles = (pole: plain(0xe9ebea, roughness: 0.5, nightGlow: 2), band: plain(0x15171a, roughness: 0.5), girth: 2.4, height: 0.68)
private let railGeometry = creaseNormals(extrude(RAIL_PROFILE, depth: 1, steps: 1, bevelSize: 0, bevelDepth: 0, bevelOffset: 0), 0.9)
private let railPostGeometry = createBox(0.09, 1.5, 0.12)
private let railMaterial = plain(0xa4abb0, roughness: 0.42, metalness: 0.55, nightGlow: 0.25)
private func paintDryWall(_ canvas: Canvas) {
  let random = randomFrom(17)
  canvas.fillStyle = "#4b4843"
  canvas.fillRect(0, 0, 512, 512)
  for row in 0..<8 {
    var x = random() * -60
    while x < 512 {
      let width = 50 + random() * 70
      let tone = 118 + random() * 62
      canvas.fillStyle = "rgb(\(tone),\(tone * 0.965),\(tone * 0.9))"
      canvas.beginPath()
      canvas.roundRect(x + 2, Double(row * 64) + 2 + random() * 4, width - 5, 56 + random() * 4, 14)
      canvas.fill()
      x += width
    }
  }
}
private let wallGeometry = projectMetreUvs(mergeGeometries([createBox(0.42, 1.5, 1.02).translate(0.2, -0.13, 0.5), createBox(0.56, 1.1, 0.24).translate(0.2, 0.2, 0.12)]))
private let wallMaterial = StandardMaterial {
  let stones = paintTexture(width: 512, height: 512, isSrgb: true, paint: paintDryWall)
  $0.map = stones
  $0.bumpMap = stones
  $0.bumpScale = 2
  $0.roughness = 0.95
}
private let boardGeometry = createPlane(width: 1.5, height: 0.75)
private let postGeometry = createBox(0.07, 1.7, 0.07)
private let postMaterial = plain(0x6d5840, roughness: 0.9)

private func paintSign(_ paint: (Canvas) -> Void) -> StandardMaterial {
  let canvas = Canvas(width: 512, height: 256)
  paint(canvas)
  return StandardMaterial {
    $0.map = Texture(canvas.image, TextureOptions(isSrgb: true, anisotropy: 8))
    $0.roughness = 0.55
    $0.nightGlow = 0.8
  }
}

private func paintChevrons(_ canvas: Canvas, _ direction: Double) {
  canvas.fillStyle = "#f2c500"
  canvas.fillRect(0, 0, 512, 256)
  canvas.strokeStyle = "#111"
  canvas.lineWidth = 46
  for arrow in 0..<3 {
    let x = 256 + direction * Double(arrow * 150 - 180)
    canvas.beginPath()
    canvas.moveTo(x, 20)
    canvas.lineTo(x + direction * 80, 128)
    canvas.lineTo(x, 236)
    canvas.stroke()
  }
}
private let chevrons = (
  right: paintSign { paintChevrons($0, 1) },
  left: paintSign { paintChevrons($0, -1) }
)

private let jumpSign = paintSign { canvas in
  canvas.fillStyle = "#f2c500"
  canvas.fillRect(0, 0, 512, 256)
  canvas.strokeStyle = "#111"
  canvas.lineWidth = 26
  canvas.beginPath()
  canvas.moveTo(40, 214)
  canvas.bezierCurveTo(170, 214, 200, 130, 262, 130)
  canvas.lineTo(262, 214)
  canvas.lineTo(472, 214)
  canvas.stroke()
  canvas.fillStyle = "#111"
  canvas.translate(336, 78)
  canvas.rotate(-0.16)
  canvas.beginPath()
  canvas.roundRect(-74, -22, 148, 30, 10)
  canvas.roundRect(-46, -50, 84, 40, 16)
  canvas.fill()
  for wheel in [-44.0, 44] {
    canvas.beginPath()
    canvas.ellipse(wheel, 14, 17, 17, 0)
    canvas.fill()
  }
}

private func paintDistance(_ kilometre: Int) -> StandardMaterial {
  paintSign { canvas in
    canvas.fillStyle = "#f4f6f8"
    canvas.fillRect(0, 0, 512, 256)
    canvas.fillStyle = "#c8102e"
    canvas.fillRect(0, 0, 512, 60)
    canvas.fillStyle = "#111"
    canvas.setFont(.avenirCondensedBold, 150)
    canvas.fillText("\(kilometre) KM", 256, 212, isMiddle: false)
  }
}

func createRoadsideChunk(_ road: Road, _ index: Int, _ stage: StageId) -> Node {
  let startZ = Double(index) * CHUNK_LENGTH
  let start = road.at(startZ)
  let (originX, originZ, firstArc) = (start.x, start.z, start.arc)
  let endArc = road.at(startZ + CHUNK_LENGTH).arc
  let group = Node()
  group.position = Vector3(originX, 0, originZ)

  func placeAt(_ arc: Double, _ offset: Double, _ lift: Double) -> Vector3 {
    let place = road.place(arc, offset)
    return Vector3(place.x - originX, road.heightAt(place.x, place.z) + lift, place.z - originZ)
  }

  let polePositions = !road.hasPoles ? [] : stride(from: ceil(firstArc / POLE_SPACING) * POLE_SPACING, to: endArc, by: POLE_SPACING).flatMap { arc in
    let offset = road.at(road.zAtArc(arc)).halfWidth + 1.05
    return [-1.0, 1].filter { !road.isRailed(arc, $0) }.map { placeAt(arc, $0 * offset, 0) }
  }
  let look = stage.definition.isPaved ? pavedPoles : loosePoles
  func placeAll(_ lift: Double) -> [Matrix4] {
    polePositions.map { place in
      Matrix4(position: place + Vector3(0, lift * look.height, 0), rotation: Euler().quaternion, scale: Vector3(look.girth, look.height, look.girth))
    }
  }

  var beams: [Matrix4] = []
  var railPosts: [Matrix4] = []
  for rail in road.rails {
    let length = rail.end - rail.start
    let spans = Int(jsRound(length / RAIL_SPAN))
    func arcAt(_ span: Int) -> Double { rail.start + length * Double(span) / Double(spans) }
    func railAt(_ span: Int, _ gap: Double) -> Vector3 {
      let arc = arcAt(span)
      let sunk = span == 0 || span == spans ? 0.8 : 0
      return placeAt(arc, rail.side * (road.at(road.zAtArc(arc)).halfWidth + gap), -sunk)
    }
    for span in 0..<spans where arcAt(span) >= firstArc && arcAt(span) < endArc {
      let (here, next) = (railAt(span, RAIL_GAP), railAt(span + 1, RAIL_GAP))
      let (from, to) = rail.side > 0 ? (here, next) : (next, here)
      let along = to - from
      let heading = Quaternion(axis: Vector3(0, 1, 0), angle: atan2(along.x, along.z))
      let turn = Quaternion(axis: Vector3(1, 0, 0), angle: -asin(along.y / along.length)).premultiplied(by: heading)
      beams.append(Matrix4(position: from, rotation: turn, scale: Vector3(1, 1, along.length)))
      if span > 0 { railPosts.append(Matrix4(position: railAt(span, RAIL_GAP + 0.14), rotation: turn, scale: .one)) }
    }
  }
  let isWall = road.ground != nil
  let rails = InstancedMesh(isWall ? wallGeometry : railGeometry, isWall ? wallMaterial : railMaterial, matrices: beams)
  rails.receiveShadow = true
  let furniture = [
    InstancedMesh(poleGeometry, look.pole, matrices: placeAll(0.55)),
    InstancedMesh(bandGeometry, look.band, matrices: placeAll(1.15)),
    rails,
    InstancedMesh(railPostGeometry, railMaterial, matrices: isWall ? [] : railPosts),
  ].filter { !$0.matrices.isEmpty }
  for mesh in furniture { mesh.castShadow = true }
  group.add(furniture)

  func placeBoard(arc: Double, side: Double, facing: Double, material: StandardMaterial) {
    let offset = side * (road.at(road.zAtArc(arc)).halfWidth + 2.1)
    let board = Mesh(boardGeometry, material)
    let post = Mesh(postGeometry, postMaterial)
    board.position = placeAt(arc, offset, 1.35)
    post.position = placeAt(arc, offset, 0.55) + Vector3(0.06 * sin(facing), 0, 0.06 * cos(facing))
    board.rotation.y = .pi + facing
    board.castShadow = true
    post.castShadow = true
    group.add(board, post)
  }

  for bend in road.bends + road.chicanes.flatMap({ [$0.entry, $0.exit] }) {
    if bend.radius > SHARP_RADIUS || bend.middle < firstArc || bend.middle >= endArc { continue }
    let material = bend.sign > 0 ? chevrons.left : chevrons.right
    for step in [-1.0, 0, 1] {
      let arc = bend.middle + step * 7
      let facing = (road.at(road.zAtArc(arc)).heading + road.at(road.zAtArc(bend.start - 8)).heading) / 2
      placeBoard(arc: arc, side: -bend.sign, facing: facing, material: material)
    }
  }

  for jump in road.jumps {
    let arc = jump.lip - jump.ramp - 30
    if arc < firstArc || arc >= endArc { continue }
    let facing = road.at(road.zAtArc(arc)).heading
    for side in [-1.0, 1] { placeBoard(arc: arc, side: side, facing: facing, material: jumpSign) }
  }

  let kilometre = Int(ceil(firstArc / BOARD_SPACING))
  let boardArc = Double(kilometre) * BOARD_SPACING
  if kilometre > 0 && boardArc < min(endArc, road.finishArc) {
    placeBoard(arc: boardArc, side: -1, facing: road.at(road.zAtArc(boardArc)).heading, material: paintDistance(kilometre))
  }
  return group
}
