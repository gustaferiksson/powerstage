import CoreGraphics
import Foundation

private let GAP = 8.0

enum LiveryView { case left, right, front, rear, top }

/// One texture with the car seen from five sides. All measures are in metres of the car: z forward, x to the left, y up.
struct LiverySheet {
  let front: Double
  let rear: Double
  let halfWidth: Double
  let bottom: Double
  let top: Double
  var scale = 480.0

  private var length: Double { (front - rear) * scale }
  private var height: Double { (top - bottom) * scale }
  private var breadth: Double { halfWidth * 2 * scale }
  private var width: Double { length + breadth + GAP * 2 }
  private var depth: Double { max(length, (height + GAP) * 3) }

  private func corner(_ view: LiveryView) -> SIMD2<Double> {
    switch view {
    case .left: [0, 0]
    case .right: [0, height + GAP]
    case .front: [0, (height + GAP) * 2]
    case .rear: [breadth + GAP, (height + GAP) * 2]
    case .top: [length + GAP, 0]
    }
  }

  func pixel(_ view: LiveryView, _ point: Vector3) -> SIMD2<Double> {
    let across: Double = switch view {
    case .left: front - point.z
    case .right: point.z - rear
    case .front, .top: point.x + halfWidth
    case .rear: halfWidth - point.x
    }
    let down = view == .top ? point.z - rear : top - point.y
    return corner(view) + SIMD2(across, down) * scale
  }

  func project(_ geometry: Geometry, _ pick: (Int) -> LiveryView) -> Geometry {
    let flat = geometry.toNonIndexed()
    let (position, uv) = (flat.position, flat.uv)
    for corner in stride(from: 0, to: position.count, by: 3) {
      let view = pick(corner / 6)
      for vertex in corner..<corner + 3 {
        let place = pixel(view, position.vector(vertex))
        uv.array[vertex * 2] = Float(place.x / width.rounded())
        uv.array[vertex * 2 + 1] = Float(1 - place.y / depth.rounded())
      }
    }
    return flat
  }

  func paint(_ draw: (LiveryBrush) -> Void) -> Texture {
    let canvas = Canvas(width: Int(width.rounded()), height: Int(depth.rounded()))
    for view in [LiveryView.left, .right, .top, .front, .rear] { draw(LiveryBrush(canvas: canvas, sheet: self, view: view)) }
    return Texture(canvas.image, TextureOptions(isSrgb: true, anisotropy: 8))
  }
}

func circle(_ centre: SIMD2<Double>, _ radius: Double) -> Outline {
  (0..<64).map { centre + SIMD2(cos(Double($0) / 10.186), sin(Double($0) / 10.186)) * radius }
}

func mirror(_ outline: Outline) -> Outline { outline.map { SIMD2(-$0.x, $0.y) } }

func box(_ left: Double, _ bottom: Double, _ right: Double, _ top: Double) -> Outline {
  [[left, bottom], [right, bottom], [right, top], [left, top]]
}

func grow(_ outline: Outline, _ amount: Double) -> Outline {
  let middle = outline.reduce(SIMD2(), +) / Double(outline.count)
  return outline.map { SIMD2($0.x + jsSign($0.x - middle.x) * amount, $0.y + jsSign($0.y - middle.y) * amount) }
}

/// Points are [z, y] on the sides, [x, y] on the front and rear and [x, z] on top.
struct LiveryBrush {
  let canvas: Canvas
  let sheet: LiverySheet
  let view: LiveryView

  private func toPixel(_ point: SIMD2<Double>) -> SIMD2<Double> {
    switch view {
    case .left, .right: sheet.pixel(view, Vector3(0, point.y, point.x))
    case .front, .rear: sheet.pixel(view, Vector3(point.x, point.y, 0))
    case .top: sheet.pixel(view, Vector3(point.x, 0, point.y))
    }
  }

  private func trace(_ outline: Outline) {
    canvas.beginPath()
    for point in outline {
      let place = toPixel(point)
      canvas.lineTo(place.x, place.y)
    }
  }

  func fill(_ color: String, _ outline: Outline) {
    canvas.fillStyle = Canvas.Style(stringLiteral: color)
    trace(outline)
    canvas.closePath()
    canvas.fill()
  }

  /// width is in metres.
  func line(_ color: String, _ outline: Outline, width: Double) {
    canvas.strokeStyle = Canvas.Style(stringLiteral: color)
    canvas.lineWidth = width * sheet.scale
    trace(outline)
    canvas.stroke()
  }

  func cut(_ outline: Outline) {
    canvas.blendMode = .destinationOut
    fill("#000", outline)
    canvas.blendMode = .normal
  }

  func write(_ text: String, at: SIMD2<Double>, size: Double, color: String, font: CanvasFont = .helveticaBoldItalic, angle: Double = 0) {
    let place = toPixel(at)
    canvas.save()
    canvas.translate(place.x, place.y)
    canvas.rotate(angle)
    canvas.setFont(font, size * sheet.scale)
    canvas.fillStyle = Canvas.Style(stringLiteral: color)
    canvas.fillText(text, 0, 0)
    canvas.restore()
  }
}
