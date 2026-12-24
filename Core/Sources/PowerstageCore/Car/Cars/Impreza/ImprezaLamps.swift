import CoreGraphics
import Foundation

private let SIZE = (width: 1024, height: 256)

private func paintHeadlamp() -> (map: Texture, glow: Texture) {
  let (lens, glow) = (Canvas(width: SIZE.width, height: SIZE.height), Canvas(width: SIZE.width, height: SIZE.height))
  let (wide, tall) = (Double(SIZE.width), Double(SIZE.height))
  glow.fillRect(0, 0, wide, tall)
  lens.fillStyle = .linear(gradient([(0, "#2c3238"), (0.16, "#b4bcc3"), (0.4, "#59626a"), (0.6, "#8d969e"), (0.86, "#c3cad0"), (1, "#30363c")]), from: CGPoint(x: 0, y: 0), to: CGPoint(x: 0, y: tall))
  lens.fillRect(0, 0, wide, tall)
  let bulb = CGPoint(x: 330, y: 128)
  lens.fillStyle = .radial(gradient([(0, "#ffffff"), (0.1, "#efe9d6"), (0.17, "#30363c"), (0.32, "#aeb7be"), (0.5, "#4d565e"), (0.72, "rgba(170,180,188,0.6)"), (1, "rgba(150,160,170,0)")]), from: bulb, startRadius: 0, to: bulb, endRadius: 210)
  lens.fillRect(0, 0, 590, tall)
  for x in stride(from: 24.0, to: 590, by: 22) { lens.stroke([[x, 0], [x, tall]], color: "rgba(40,48,56,0.3)", width: 2.5) }
  lens.fill([[590, 0], [612, 0], [612, tall], [590, tall]], "#1a1d21")
  let side = CGPoint(x: 780, y: 128)
  lens.fillStyle = .radial(gradient([(0, "#ffffff"), (0.14, "#a5adb4"), (0.28, "#4b545b"), (0.55, "#aab3ba"), (1, "rgba(150,160,170,0)")]), from: side, startRadius: 0, to: side, endRadius: 190)
  lens.fillRect(612, 0, wide - 612, tall)
  for x in stride(from: 624.0, to: wide, by: 15) { lens.stroke([[x, 0], [x, tall]], color: "rgba(40,48,56,0.24)", width: 2) }
  glow.fillStyle = .radial(gradient([(0, "#a8acaf"), (0.12, "#45484a"), (0.3, "#0c0d0d"), (1, "#000")]), from: bulb, startRadius: 0, to: bulb, endRadius: 220)
  glow.fillRect(0, 0, 590, tall)
  return (Texture(lens.image, TextureOptions(isSrgb: true, anisotropy: 8)), Texture(glow.image))
}

private func paintTailLamp() -> (map: Texture, glow: Texture) {
  let (lens, glow) = (Canvas(width: SIZE.width, height: SIZE.height), Canvas(width: SIZE.width, height: SIZE.height))
  let (wide, tall) = (Double(SIZE.width), Double(SIZE.height))
  lens.fillStyle = "#0b0c0e"
  lens.fillRect(0, 0, wide, tall)
  glow.fillRect(0, 0, wide, tall)
  let cells: [(Outline, String, String)] = [
    (box(14, 12, 1010, 150), "#c01214", "#d0d0d0"), (box(14, 160, 1010, 244), "#d9660f", "#000"), (box(40, 170, 300, 234), "#dfe3e6", "#000"),
  ]
  for (cell, color, light) in cells {
    lens.fill(cell, Canvas.Style(stringLiteral: color))
    glow.fill(cell, Canvas.Style(stringLiteral: light))
    for y in stride(from: cell[0].y + 7, to: cell[2].y, by: 14) { lens.stroke([[cell[0].x, y], [cell[1].x, y]], color: "rgba(0,0,0,0.2)", width: 2.5) }
  }
  lens.fillStyle = .linear(gradient([(0, "rgba(255,255,255,0.2)"), (0.3, "rgba(255,255,255,0)"), (1, "rgba(0,0,0,0.2)")]), from: CGPoint(x: 0, y: 0), to: CGPoint(x: 0, y: tall))
  lens.fillRect(0, 0, wide, tall)
  return (Texture(lens.image, TextureOptions(isSrgb: true, anisotropy: 8)), Texture(glow.image, TextureOptions(anisotropy: 4)))
}

func createImprezaLamps() -> (meshes: [Mesh], glass: Mesh, brakeLight: StandardMaterial) {
  let (front, tail) = (paintHeadlamp(), paintTailLamp())
  let reflector = StandardMaterial {
    $0.map = front.map
    $0.roughness = 0.3
    $0.metalness = 0.35
    $0.emissive = Color(hex: 0xfff1d6)
    $0.emissiveMap = front.glow
    $0.emissiveIntensity = 1.1
  }
  let clear = StandardMaterial {
    $0.color = Color(hex: 0xdfe8ee)
    $0.opacity = 0.14
    $0.roughness = 0.08
    $0.clearcoat = 1
    $0.clearcoatRoughness = 0.02
    $0.isTransparent = true
    $0.writesDepth = false
  }
  let brakeLight = StandardMaterial {
    shineLikeGlass($0)
    $0.map = tail.map
    $0.emissive = Color(hex: 0xff1408)
    $0.emissiveMap = tail.glow
  }
  return (
    [Mesh(IMPREZA_HEADLAMP.surface(out: -0.034, bulge: -0.012), reflector), Mesh(IMPREZA_TAILLAMP.surface(out: 0.001, bulge: 0.006), brakeLight)],
    Mesh(IMPREZA_HEADLAMP.surface(out: 0.001, bulge: 0.004), clear), brakeLight)
}
