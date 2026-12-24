import CoreGraphics
import Foundation

private let PIXELS_PER_METRE = 2600.0

func createLampSheet(_ width: Double, _ height: Double, _ origin: SIMD2<Double>) -> Canvas {
  let canvas = Canvas(width: Int(jsRound(width * PIXELS_PER_METRE)), height: Int(jsRound(height * PIXELS_PER_METRE)))
  canvas.lineCap = .round
  canvas.lineJoin = .round
  canvas.transform(PIXELS_PER_METRE, 0, 0, -PIXELS_PER_METRE, -origin.x * PIXELS_PER_METRE, Double(canvas.height) + origin.y * PIXELS_PER_METRE)
  return canvas
}

extension Canvas {
  func trace(_ outline: Outline) {
    beginPath()
    for point in outline { lineTo(point.x, point.y) }
  }

  func fill(_ outline: Outline, _ style: Style) {
    fillStyle = style
    trace(outline)
    fill()
  }

  func stroke(_ outline: Outline, color: String, width: Double) {
    strokeStyle = Style(stringLiteral: color)
    lineWidth = width
    trace(outline)
    stroke()
  }
}

func blend(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ colors: [String]) -> Canvas.Style {
  let stops = colors.enumerated().map { (Double($0) / Double(colors.count - 1), $1) }
  return .linear(gradient(stops), from: CGPoint(x: x0, y: y0), to: CGPoint(x: x1, y: y1))
}

private func soften(_ rows: [[Vector3]]) -> [[Vector3]] {
  rows.map { row in
    row.indices.map { column in (row[max(0, column - 1)] + row[min(row.count - 1, column + 1)] + row[column] * 2) * 0.25 }
  }
}

func buildLens(_ rows: [[Vector3]], uv: [[SIMD2<Double>]], lift: Double) -> Geometry {
  let smooth = soften(soften(rows))
  let normal = createGrid(smooth).normal
  let columns = rows[0].count
  let raised = smooth.enumerated().map { up, row in
    row.enumerated().map { column, point in point + normal.vector(up * columns + column) * lift }
  }
  let mirrored = raised.map { row in row.reversed().map { Vector3(-$0.x, $0.y, $0.z) } }
  let parts = [(raised, uv), (mirrored, uv.map { $0.reversed() })].map { side, coordinates in
    createGrid(side).setAttribute("uv", VertexAttribute(coordinates.joined().flatMap { [Float($0.x), Float($0.y)] }, itemSize: 2))
  }
  return mergeGeometries(parts)
}

func shineLikeGlass(_ material: StandardMaterial) {
  material.roughness = 0.3
  material.clearcoat = 1
  material.clearcoatRoughness = 0.03
  material.alphaTest = 0.5
  material.hasAlphaToCoverage = true
}

/// A domed round glass around the origin, facing forwards.
func createRoundLens(radius: Double, bulge: Double) -> Geometry {
  let rows = range(0, 1, 6).map { share in
    range(.pi * 2, 0, 32).map { Vector3(cos($0) * share * radius, sin($0) * share * radius, bulge * (1 - share * share)) }
  }
  let uv = rows.joined().flatMap { [Float($0.x / radius / 2 + 0.5), Float($0.y / radius / 2 + 0.5)] }
  return createGrid(rows).setAttribute("uv", VertexAttribute(uv, itemSize: 2))
}

/// The ring around it, which reaches back into the body by `depth`.
func createRoundBezel(radius: Double, width: Double, depth: Double) -> Geometry {
  let profile: Outline = [[radius, -depth], [radius, 0], [radius + width * 0.5, 0.004], [radius + width, 0], [radius + width, -depth]]
  return creaseNormals(createRevolved(profile, 36).rotateY(-.pi / 2), 0.6)
}

/// Fluted glass over a round reflector, for createRoundLens.
func paintRoundLamp(tint: String = "#dfe7ee") -> (map: Texture, glow: Texture) {
  let (lens, glow) = (Canvas(width: 256, height: 256), Canvas(width: 256, height: 256))
  glow.fillRect(0, 0, 256, 256)
  let middle = CGPoint(x: 128, y: 128)
  lens.fillStyle = .radial(gradient([(0, "#ffffff"), (0.12, tint), (0.22, "#4a525a"), (0.45, "#7d8791"), (0.62, "#39414a"), (0.86, "#aab4bd"), (0.95, "#59626b"), (1, "#15181b")]), from: middle, startRadius: 0, to: middle, endRadius: 128)
  lens.fillRect(0, 0, 256, 256)
  for x in stride(from: 8.0, to: 256, by: 16) { lens.stroke([[x, 0], [x, 256]], color: "rgba(30,38,46,0.28)", width: 3) }
  for y in [84.0, 172] { lens.stroke([[0, y], [256, y]], color: "rgba(30,38,46,0.35)", width: 3) }
  glow.fillStyle = .radial(gradient([(0, "#c0c4c8"), (0.14, "#5a5d60"), (0.3, "#0c0d0e"), (1, "#030303")]), from: middle, startRadius: 0, to: middle, endRadius: 128)
  glow.fillRect(0, 0, 256, 256)
  return (Texture(lens.image, TextureOptions(isSrgb: true, anisotropy: 8)), Texture(glow.image))
}
