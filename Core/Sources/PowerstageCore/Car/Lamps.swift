import CoreGraphics
import Foundation

private let PIXELS_PER_METRE = 2600.0
private let HEADLIGHT = (left: 0.36, bottom: 0.38, width: 0.44, height: 0.27)
private let TAIL = (inner: 0.5, corner: 0.22, length: 0.76, bottom: 0.63, height: 0.27, end: -1.4)

private func createSheet(_ width: Double, _ height: Double, _ origin: SIMD2<Double>) -> Canvas {
  let canvas = Canvas(width: Int(jsRound(width * PIXELS_PER_METRE)), height: Int(jsRound(height * PIXELS_PER_METRE)))
  canvas.lineCap = .round
  canvas.lineJoin = .round
  canvas.transform(PIXELS_PER_METRE, 0, 0, -PIXELS_PER_METRE, -origin.x * PIXELS_PER_METRE, Double(canvas.height) + origin.y * PIXELS_PER_METRE)
  return canvas
}

private func trace(_ canvas: Canvas, _ outline: Outline) {
  canvas.beginPath()
  for point in outline { canvas.lineTo(point.x, point.y) }
}

private func fill(_ canvas: Canvas, _ outline: Outline, _ style: Canvas.Style) {
  canvas.fillStyle = style
  trace(canvas, outline)
  canvas.fill()
}

private func stroke(_ canvas: Canvas, _ outline: Outline, color: String, width: Double) {
  canvas.strokeStyle = Canvas.Style(stringLiteral: color)
  canvas.lineWidth = width
  trace(canvas, outline)
  canvas.stroke()
}

private func blend(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ colors: [String]) -> Canvas.Style {
  let stops = colors.enumerated().map { (Double($0) / Double(colors.count - 1), $1) }
  return .linear(gradient(stops), from: CGPoint(x: x0, y: y0), to: CGPoint(x: x1, y: y1))
}

private let HEADLIGHT_LENS: Outline = [[0.385, 0.462], [0.5, 0.53], [0.62, 0.592], [0.72, 0.632], [0.775, 0.636], [0.768, 0.56], [0.735, 0.48], [0.66, 0.432], [0.55, 0.408], [0.5, 0.41]]
private let DAYLIGHT: Outline = [[0.425, 0.458], [0.51, 0.426], [0.58, 0.43], [0.66, 0.45], [0.718, 0.49], [0.745, 0.55]]
private let REFLECTORS: [Outline] = [
  [[0.475, 0.468], [0.535, 0.452], [0.555, 0.53], [0.54, 0.535], [0.47, 0.492]],
  [[0.55, 0.452], [0.615, 0.462], [0.635, 0.57], [0.572, 0.545]],
  [[0.632, 0.468], [0.685, 0.488], [0.72, 0.598], [0.652, 0.576]],
]

private func paintHeadlight() -> (map: Texture, glow: Texture) {
  let (left, bottom, width, height) = HEADLIGHT
  let lens = createSheet(width, height, [left, bottom])
  let glow = createSheet(width, height, [left, bottom])
  glow.fillRect(left, bottom, width, height)
  let outline = smoothOutline(HEADLIGHT_LENS, 6)
  fill(lens, outline, blend(0.5, 0.4, 0.6, 0.62, ["#1a1e23", "#0b0d10", "#22272d"]))
  lens.save()
  trace(lens, outline)
  lens.clip()
  stroke(lens, [[0.385, 0.462], [0.5, 0.526], [0.62, 0.588], [0.72, 0.628], [0.775, 0.632]], color: "#7d868f", width: 0.007)
  for cell in REFLECTORS {
    let (x, y) = (cell[0].x, cell[0].y)
    fill(lens, cell, blend(x, y, x + 0.09, y + 0.09, ["#e6edf5", "#59636e", "#cfd8e2", "#2c333b", "#a9b4c0"]))
    stroke(lens, cell + [cell[0]], color: "#0a0b0d", width: 0.005)
    let centre = CGPoint(x: x + 0.045, y: y + 0.038)
    let bulb = gradient([(0, "#ffffff"), (0.45, "#b9c6d6"), (0.55, "#171a1e"), (1, "rgba(160,175,190,0.5)")])
    lens.fillStyle = .radial(bulb, from: centre, startRadius: 0, to: centre, endRadius: 0.027)
    lens.beginPath()
    lens.ellipse(x + 0.045, y + 0.038, 0.027, 0.027, 0)
    lens.fill()
    glow.fillStyle = "#5a5f66"
    glow.beginPath()
    glow.ellipse(x + 0.045, y + 0.038, 0.012, 0.012, 0)
    glow.fill()
  }
  for sheet in [lens, glow] { stroke(sheet, DAYLIGHT, color: "#f4f8ff", width: 0.008) }
  lens.restore()
  stroke(lens, outline + [outline[0]], color: "#050607", width: 0.007)
  return (Texture(lens.image, TextureOptions(isSrgb: true, anisotropy: 8)), Texture(glow.image, TextureOptions(anisotropy: 4)))
}

private let TAIL_HOUSING: Outline = [[0.012, 0.878], [0.2, 0.888], [0.4, 0.868], [0.6, 0.83], [0.735, 0.79], [0.6, 0.765], [0.45, 0.752], [0.34, 0.69], [0.24, 0.655], [0.12, 0.645], [0.012, 0.65]]
private let TAIL_LENS: Outline = [[0.03, 0.858], [0.2, 0.866], [0.38, 0.847], [0.6, 0.813], [0.45, 0.793], [0.375, 0.775], [0.3, 0.715], [0.22, 0.68], [0.12, 0.667], [0.03, 0.67], [0.03, 0.71], [0.1, 0.712], [0.135, 0.735], [0.152, 0.778], [0.155, 0.818], [0.03, 0.82]]
private let TAIL_BAR: Outline = [[0.04, 0.842], [0.17, 0.845], [0.186, 0.826], [0.182, 0.772], [0.162, 0.72], [0.12, 0.692], [0.04, 0.689]]
private let TAIL_SPEAR: Outline = [[0.19, 0.846], [0.36, 0.834], [0.54, 0.814]]

private func paintTailLamp() -> (map: Texture, glow: Texture, relief: Texture) {
  let (length, height, bottom) = (TAIL.length, TAIL.height, TAIL.bottom)
  let lens = createSheet(length, height, [0, bottom])
  let glow = createSheet(length, height, [0, bottom])
  let relief = createSheet(length, height, [0, bottom])
  let sheets = [lens, glow, relief]
  for sheet in [glow, relief] { sheet.fillRect(0, bottom, length, height) }
  fill(lens, TAIL_HOUSING, "#08090b")
  stroke(lens, TAIL_HOUSING + [TAIL_HOUSING[0]], color: "#08090b", width: 0.012)
  fill(lens, TAIL_LENS, blend(0.03, 0.86, 0.3, 0.68, ["#7a0508", "#3a0204", "#820709", "#2e0103"]))
  fill(glow, TAIL_LENS, "#0d0d0d")
  fill(relief, TAIL_LENS, "#8a8a8a")
  lens.save()
  trace(lens, TAIL_LENS)
  lens.clip()
  for y in range(0.66, 0.87, 30) { stroke(lens, [[0, y], [0.7, y]], color: "rgba(0,0,0,0.42)", width: 0.0022) }
  lens.restore()
  for line in [TAIL_BAR, TAIL_SPEAR] {
    stroke(lens, line, color: "#0b0102", width: 0.03)
    stroke(glow, line, color: "#000000", width: 0.03)
    stroke(relief, line, color: "#202020", width: 0.03)
    for sheet in sheets {
      sheet.lineCap = .butt
      sheet.lineDash = [0.0175, 0.0045]
    }
    stroke(lens, line, color: "#d8140f", width: 0.019)
    stroke(lens, line, color: "#ff6b4d", width: 0.007)
    stroke(glow, line, color: "#7c7c7c", width: 0.019)
    stroke(glow, line, color: "#ffffff", width: 0.007)
    stroke(relief, line, color: "#ffffff", width: 0.019)
    for sheet in sheets { sheet.lineDash = [] }
  }
  for (width, color, height) in [(0.009, "#050506", "#000000"), (0.0022, "#c2433c", "#ffffff")] {
    stroke(lens, TAIL_LENS + [TAIL_LENS[0]], color: color, width: width)
    stroke(relief, TAIL_LENS + [TAIL_LENS[0]], color: height, width: width)
  }
  for y in [0.732, 0.772] {
    let block: Outline = [[0.032, y], [0.108 + (y - 0.732) * 0.4, y], [0.125 + (y - 0.732) * 0.3, y + 0.031], [0.032, y + 0.031]]
    fill(lens, block, blend(0.03, y, 0.05, y + 0.031, ["#4d545c", "#c3cad2", "#6d757e"]))
    lens.save()
    trace(lens, block)
    lens.clip()
    for x in range(0.03, 0.13, 20) { stroke(lens, [[x, y], [x, y + 0.031]], color: "rgba(20,24,28,0.45)", width: 0.0012) }
    for up in range(0, 0.031, 6) { stroke(lens, [[0.03, y + up], [0.13, y + up]], color: "rgba(20,24,28,0.45)", width: 0.0012) }
    lens.restore()
  }
  return (
    Texture(lens.image, TextureOptions(isSrgb: true, anisotropy: 8)),
    Texture(glow.image, TextureOptions(anisotropy: 4)),
    Texture(relief.image, TextureOptions(anisotropy: 4))
  )
}

private func soften(_ rows: [[Vector3]]) -> [[Vector3]] {
  rows.map { row in
    row.indices.map { column in (row[max(0, column - 1)] + row[min(row.count - 1, column + 1)] + row[column] * 2) * 0.25 }
  }
}

private func buildLens(_ rows: [[Vector3]], uv: [[SIMD2<Double>]], lift: Double) -> Geometry {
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

private func buildHeadlights() -> Geometry {
  let (left, bottom, width, height) = HEADLIGHT
  let (across, up) = (range(0, 1, 36), range(0, 1, 20))
  let rows = up.map { v in across.map { nosePoint(left + $0 * width, bottom + v * height) } }
  return buildLens(rows, uv: up.map { v in across.map { SIMD2($0, v) } }, lift: 0.005)
}

private func buildTailLamps() -> Geometry {
  let (inner, corner, length, bottom, height, end) = TAIL
  let up = range(0, 1, 14)
  let across = Array((range(0, corner, 14).dropLast() + range(corner, length, 34)).reversed())
  let rows = up.map { v -> [Vector3] in
    let y = bottom + v * height
    let edge = flankPoint(y, end).x
    return across.map { along in
      if along >= corner { return flankPoint(y, end + along - corner) }
      return hatchPoint(inner + along / corner * (edge - inner), y)
    }
  }
  return buildLens(rows, uv: up.map { v in across.map { SIMD2($0 / length, v) } }, lift: 0.014)
}

func createLamps() -> (meshes: [Mesh], brakeLight: StandardMaterial) {
  let headlight = paintHeadlight()
  let tail = paintTailLamp()
  let lens = { (material: StandardMaterial) in
    material.roughness = 0.3
    material.clearcoat = 1
    material.clearcoatRoughness = 0.03
    material.alphaTest = 0.5
    material.hasAlphaToCoverage = true
  }
  let front = StandardMaterial {
    lens($0)
    $0.map = headlight.map
    $0.emissive = Color(hex: 0xdfeaff)
    $0.emissiveMap = headlight.glow
    $0.emissiveIntensity = 1.6
  }
  let brakeLight = StandardMaterial {
    lens($0)
    $0.map = tail.map
    $0.bumpMap = tail.relief
    $0.bumpScale = 2
    $0.emissive = Color(hex: 0xff1408)
    $0.emissiveMap = tail.glow
  }
  return ([Mesh(buildHeadlights(), front), Mesh(buildTailLamps(), brakeLight)], brakeLight)
}
