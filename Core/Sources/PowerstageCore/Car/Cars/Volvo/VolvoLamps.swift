import CoreGraphics
import Foundation

private let FRONT = (bottom: 0.572, height: 0.182)
private let REAR = (bottom: 0.577, height: 0.19)

/// A line across the nose or tail from x, around the corner and along the side for `along` metres, always on the left.
private func followCorner(isFront: Bool, y: Double, from: Double, along: Double) -> [Vector3] {
  let facing = isFront ? 1.0 : -1.0
  let (tip, bow, radius) = isFront ? (2.1, VOLVO_BODY.bow.front, VOLVO_BODY.corner.front) : (-2.45, VOLVO_BODY.bow.rear, VOLVO_BODY.corner.rear)
  let wide = follow(VOLVO_BODY.width, tip - facing * (bow + radius))
  let place = { (x: Double) in isFront ? VOLVO_BODY.front(x, y) : VOLVO_BODY.rear(x, y) }
  let end = place(wide)
  let squeeze = VOLVO_BODY.flank(y, end.z).x / wide
  let face = range(from, wide - radius, 16).map(place)
  let arc = range(0, .pi / 2, 10).dropFirst().map { place(wide - radius + sin($0) * radius) }
  let side = range(0, along, 5).dropFirst().map { VOLVO_BODY.flank(y, end.z - facing * $0) }
  return (face + arc).map { Vector3($0.x * squeeze, $0.y, $0.z) } + side
}

/// How far each point lies along the line, in metres.
private func measure(_ line: [Vector3]) -> [Double] {
  zip(line, line.dropFirst()).reduce(into: [0.0]) { $0.append($0.last! + ($1.1 - $1.0).length) }
}

private func buildCornerLamp(isFront: Bool, from: Double, along: Double, bottom: Double, height: Double) -> (geometry: Geometry, width: Double) {
  let up = range(0, 1, 6)
  let lines = up.map { followCorner(isFront: isFront, y: bottom + $0 * height, from: from, along: along) }
  let places = measure(lines[3])
  let width = places.last!
  let uv = up.map { v in places.map { SIMD2($0 / width, v) } }
  let (rows, coordinates) = isFront ? (lines, uv) : (lines.map { $0.reversed() }, uv.map { $0.reversed() })
  return (buildLens(rows, uv: coordinates, lift: 0.005), width)
}

private func paintFront(_ width: Double) -> (map: Texture, glow: Texture) {
  let height = FRONT.height
  let (lens, glow) = (createLampSheet(width, height, [0, 0]), createLampSheet(width, height, [0, 0]))
  lens.fill(box(0, 0, width, height), "#0a0b0d")
  glow.fill(box(0, 0, width, height), "#000")

  let lamp = box(0.008, 0.01, 0.3, height - 0.01)
  let middle = CGPoint(x: 0.154, y: height / 2)
  lens.fill(lamp, blend(0, 0.01, 0, height - 0.01, ["#3f474e", "#7e8890", "#a4adb5", "#767f87", "#2f363c"]))
  lens.fill(circle([middle.x, middle.y], 0.078), .radial(gradient([(0, "#ffffff"), (0.16, "#dfe5ea"), (0.27, "#3c444b"), (0.5, "#78828a"), (0.85, "#c3cbd2"), (0.95, "#e6ebef"), (1, "#30373d")]), from: middle, startRadius: 0, to: middle, endRadius: 0.078))
  for x in stride(from: 0.02, to: 0.298, by: 0.0118) { lens.stroke([[x, 0.01], [x, height - 0.01]], color: "rgba(28,36,44,0.3)", width: 0.0016) }
  for y in [0.05, 0.128] { lens.stroke([[0.008, y], [0.3, y]], color: "rgba(28,36,44,0.3)", width: 0.0016) }
  lens.stroke(lamp + [lamp[0]], color: "#d9dde1", width: 0.004)
  glow.fill(lamp, .radial(gradient([(0, "#c8ccd0"), (0.12, "#606366"), (0.35, "#222426"), (1, "#0a0b0b")]), from: middle, startRadius: 0, to: middle, endRadius: 0.15))

  let split = height * 0.52
  lens.fill(box(0.31, split, width - 0.006, height - 0.01), blend(0, split, 0, height, ["#7d868e", "#b9c1c8", "#6a737b"]))
  lens.fill(box(0.31, 0.01, width - 0.006, split - 0.004), blend(0, 0, 0, split, ["#b9500a", "#f08a1c", "#d96c0e"]))
  for y in stride(from: 0.018, to: height - 0.012, by: 0.0085) { lens.stroke([[0.31, y], [width - 0.006, y]], color: "rgba(40,20,0,0.22)", width: 0.0016) }
  return (Texture(lens.image, TextureOptions(isSrgb: true, anisotropy: 8)), Texture(glow.image, TextureOptions(anisotropy: 4)))
}

private func paintRear(_ width: Double) -> (map: Texture, glow: Texture) {
  let height = REAR.height
  let (lens, glow) = (createLampSheet(width, height, [0, 0]), createLampSheet(width, height, [0, 0]))
  lens.fill(box(0, 0, width, height), "#0a0b0d")
  glow.fill(box(0, 0, width, height), "#000")
  let (split, top) = (height * 0.5, height - 0.008)
  // Inner end first. The outer column runs around the corner.
  let cells: [(Outline, String, String)] = [
    (box(0.008, split + 0.003, 0.128, top), "#8d0b0e", "#101010"), (box(0.008, 0.008, 0.128, split - 0.003), "#a80d10", "#b0b0b0"),
    (box(0.135, split + 0.003, 0.255, top), "#d5d9dc", "#000"), (box(0.135, 0.008, 0.255, split - 0.003), "#a80d10", "#b0b0b0"),
    (box(0.262, split + 0.003, width - 0.006, top), "#e07412", "#000"), (box(0.262, 0.008, width - 0.006, split - 0.003), "#bb0f12", "#d0d0d0"),
  ]
  for (cell, color, light) in cells {
    lens.fill(cell, Canvas.Style(stringLiteral: color))
    glow.fill(cell, Canvas.Style(stringLiteral: light))
    for y in stride(from: cell[0].y + 0.004, to: cell[2].y, by: 0.0085) { lens.stroke([[cell[0].x, y], [cell[1].x, y]], color: "rgba(0,0,0,0.24)", width: 0.0018) }
  }
  return (Texture(lens.image, TextureOptions(isSrgb: true, anisotropy: 8)), Texture(glow.image, TextureOptions(anisotropy: 4)))
}

func createVolvoLamps() -> (meshes: [Mesh], brakeLight: StandardMaterial) {
  let front = buildCornerLamp(isFront: true, from: 0.312, along: 0.05, bottom: FRONT.bottom, height: FRONT.height)
  let rear = buildCornerLamp(isFront: false, from: 0.345, along: 0.11, bottom: REAR.bottom, height: REAR.height)
  let (frontPaint, rearPaint) = (paintFront(front.width), paintRear(rear.width))
  let headlamp = StandardMaterial {
    shineLikeGlass($0)
    $0.map = frontPaint.map
    $0.emissive = Color(hex: 0xfff1d6)
    $0.emissiveMap = frontPaint.glow
    $0.emissiveIntensity = 1.1
  }
  let brakeLight = StandardMaterial {
    shineLikeGlass($0)
    $0.map = rearPaint.map
    $0.emissive = Color(hex: 0xff1408)
    $0.emissiveMap = rearPaint.glow
  }
  return ([Mesh(front.geometry, headlamp), Mesh(rear.geometry, brakeLight)], brakeLight)
}
