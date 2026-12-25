import CoreGraphics
import Foundation

/// The headlamp and the smaller driving lamp inside it, measured from the middle of the car.
let ESCORT_LAMPS = [(x: 0.553, y: 0.668, radius: 0.088), (x: 0.362, y: 0.668, radius: 0.07)]
private let TAIL = (inner: 0.492, outer: 0.742, bottom: 0.566, height: 0.12)

private func paintTailLamp() -> (map: Texture, glow: Texture) {
  let size = (width: TAIL.outer - TAIL.inner, height: TAIL.height)
  let (lens, glow) = (createLampSheet(size.width, size.height, [0, 0]), createLampSheet(size.width, size.height, [0, 0]))
  lens.fill(box(0, 0, size.width, size.height), "#0a0b0d")
  glow.fill(box(0, 0, size.width, size.height), "#000")
  // From the inner end: reversing lamp, brake and tail lamp, indicator.
  let cells: [(Outline, String, String)] = [
    (box(0.007, 0.008, 0.062, 0.112), "#c4c9ce", "#000"), (box(0.067, 0.008, 0.16, 0.112), "#b30d10", "#c8c8c8"), (box(0.165, 0.008, 0.243, 0.112), "#d86a10", "#000"),
  ]
  for (cell, color, light) in cells {
    lens.fill(cell, Canvas.Style(stringLiteral: color))
    glow.fill(cell, Canvas.Style(stringLiteral: light))
    for y in stride(from: cell[0].y, to: cell[2].y, by: 0.0095) { lens.stroke([[cell[0].x, y], [cell[1].x, y]], color: "rgba(0,0,0,0.25)", width: 0.002) }
  }
  return (Texture(lens.image, TextureOptions(isSrgb: true, anisotropy: 8)), Texture(glow.image, TextureOptions(anisotropy: 4)))
}

func createEscortLamps() -> (meshes: [Mesh], brakeLight: StandardMaterial) {
  let (round, tail) = (paintRoundLamp(), paintTailLamp())
  let fronts = [(0xffffff, Float(1.2)), (0xb4bac0, 0.45)].map { tint, glow in
    StandardMaterial {
      shineLikeGlass($0)
      $0.color = Color(hex: tint)
      $0.map = round.map
      $0.emissive = Color(hex: 0xfff1d6)
      $0.emissiveMap = round.glow
      $0.emissiveIntensity = glow
    }
  }
  let brakeLight = StandardMaterial {
    shineLikeGlass($0)
    $0.map = tail.map
    $0.emissive = Color(hex: 0xff1408)
    $0.emissiveMap = tail.glow
  }
  let lenses = zip(ESCORT_LAMPS, fronts).map { lamp, material in
    Mesh(mergeGeometries(SIDES.map { side in
      let middle = ESCORT_BODY.front(side * lamp.x, lamp.y)
      return createRoundLens(radius: lamp.radius, bulge: 0.016).translate(middle.x, middle.y, middle.z + 0.024)
    }), material)
  }
  let (across, up) = (range(0, 1, 20), range(0, 1, 6))
  let rows = up.map { v in across.map { ESCORT_BODY.rear(TAIL.outer - $0 * (TAIL.outer - TAIL.inner), TAIL.bottom + v * TAIL.height) } }
  let rear = buildLens(rows, uv: up.map { v in across.map { SIMD2(1 - $0, v) } }, lift: 0.012)
  return (lenses + [Mesh(rear, brakeLight)], brakeLight)
}
