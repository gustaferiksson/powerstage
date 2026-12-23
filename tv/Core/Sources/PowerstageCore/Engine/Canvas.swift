import CoreGraphics
import CoreText
import Foundation

// The faces Chrome resolves on a Mac for the font strings in the TypeScript.
enum CanvasFont {
  case helveticaBold, helveticaBoldItalic, avenirCondensedBold, avenirCondensedHeavyItalic

  fileprivate var face: (name: String, stretch: Double) {
    switch self {
    case .helveticaBold: return ("HelveticaNeue-Bold", 1)
    case .helveticaBoldItalic: return ("HelveticaNeue-BoldItalic", 1)
    // tvOS has no Avenir Next Condensed; 0.8 is its width relative to Avenir Next.
    #if os(tvOS)
    case .avenirCondensedBold: return ("AvenirNext-Bold", 0.8)
    case .avenirCondensedHeavyItalic: return ("AvenirNext-HeavyItalic", 0.8)
    #else
    case .avenirCondensedBold: return ("AvenirNextCondensed-Bold", 1)
    case .avenirCondensedHeavyItalic: return ("AvenirNextCondensed-HeavyItalic", 1)
    #endif
    }
  }
}

final class Canvas {
  enum Style: ExpressibleByStringInterpolation {
    case color(CGColor)
    case linear(CGGradient, from: CGPoint, to: CGPoint)
    case radial(CGGradient, from: CGPoint, startRadius: CGFloat, to: CGPoint, endRadius: CGFloat)

    init(stringLiteral value: String) { self = .color(cssColor(value)) }
  }

  private struct State {
    var fillStyle: Style = "#000"
    var strokeStyle: Style = "#000"
    var lineWidth = 1.0
    var lineCap = CGLineCap.butt
    var lineJoin = CGLineJoin.miter
    var lineDash: [CGFloat] = []
    var blendMode = CGBlendMode.normal
    var font = CanvasFont.helveticaBold
    var fontSize = 10.0
  }

  let width: Int
  let height: Int
  private let context: CGContext
  private var path = CGMutablePath()
  private var state = State()
  private var saved: [State] = []

  init(width: Int, height: Int) {
    self.width = width
    self.height = height
    context = CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
      space: canvasColorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.setShouldSmoothFonts(false)
    context.interpolationQuality = .high
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
  }

  var image: CGImage { context.makeImage()! }

  var fillStyle: Style { get { state.fillStyle } set { state.fillStyle = newValue } }
  var strokeStyle: Style { get { state.strokeStyle } set { state.strokeStyle = newValue } }
  var lineWidth: Double { get { state.lineWidth } set { state.lineWidth = newValue } }
  var lineCap: CGLineCap { get { state.lineCap } set { state.lineCap = newValue } }
  var lineJoin: CGLineJoin { get { state.lineJoin } set { state.lineJoin = newValue } }
  var lineDash: [CGFloat] { get { state.lineDash } set { state.lineDash = newValue } }
  var blendMode: CGBlendMode { get { state.blendMode } set { state.blendMode = newValue } }

  func setFont(_ font: CanvasFont, _ size: Double) { (state.font, state.fontSize) = (font, size) }

  func save() {
    saved.append(state)
    context.saveGState()
  }

  func restore() {
    state = saved.removeLast()
    context.restoreGState()
  }

  func transform(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ e: Double, _ f: Double) {
    context.concatenate(CGAffineTransform(a: a, b: b, c: c, d: d, tx: e, ty: f))
  }

  func translate(_ x: Double, _ y: Double) { context.translateBy(x: x, y: y) }
  func rotate(_ angle: Double) { context.rotate(by: angle) }

  func beginPath() { path = CGMutablePath() }
  func closePath() { path.closeSubpath() }
  func moveTo(_ x: Double, _ y: Double) { path.move(to: CGPoint(x: x, y: y)) }

  func lineTo(_ x: Double, _ y: Double) {
    if path.isEmpty { return moveTo(x, y) }
    path.addLine(to: CGPoint(x: x, y: y))
  }

  func quadraticCurveTo(_ controlX: Double, _ controlY: Double, _ x: Double, _ y: Double) {
    path.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: controlX, y: controlY))
  }

  func bezierCurveTo(_ firstX: Double, _ firstY: Double, _ secondX: Double, _ secondY: Double, _ x: Double, _ y: Double) {
    path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: firstX, y: firstY), control2: CGPoint(x: secondX, y: secondY))
  }

  func roundRect(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ radius: Double) {
    path.addRoundedRect(in: CGRect(x: x, y: y, width: width, height: height), cornerWidth: radius, cornerHeight: radius)
  }

  func ellipse(_ x: Double, _ y: Double, _ radiusX: Double, _ radiusY: Double, _ rotation: Double) {
    let placed = CGAffineTransform(translationX: x, y: y).rotated(by: rotation)
    path.addEllipse(in: CGRect(x: -radiusX, y: -radiusY, width: radiusX * 2, height: radiusY * 2), transform: placed)
  }

  func clip() {
    context.addPath(path)
    context.clip()
  }

  func fill() { paint(path) }
  func fillRect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) { paint(CGPath(rect: CGRect(x: x, y: y, width: width, height: height), transform: nil)) }

  func stroke() {
    guard case .color(let color) = state.strokeStyle else { preconditionFailure("Gradient strokes are not supported") }
    context.setBlendMode(state.blendMode)
    context.setStrokeColor(color)
    context.setLineWidth(state.lineWidth)
    context.setLineCap(state.lineCap)
    context.setLineJoin(state.lineJoin)
    context.setLineDash(phase: 0, lengths: state.lineDash)
    context.addPath(path)
    context.strokePath()
  }

  func fillText(_ text: String, _ x: Double, _ y: Double, isMiddle: Bool = true, maxWidth: Double = .infinity) {
    guard case .color(let color) = state.fillStyle else { preconditionFailure("Gradient text is not supported") }
    let face = state.font.face
    var stretch = CGAffineTransform(scaleX: face.stretch, y: 1)
    let font = CTFontCreateWithName(face.name as CFString, state.fontSize, &stretch)
    let attributes = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color] as CFDictionary
    let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes))
    let natural = CTLineGetTypographicBounds(line, nil, nil, nil)
    let squeeze = min(1, maxWidth / natural)
    context.saveGState()
    context.setBlendMode(state.blendMode)
    context.translateBy(x: x - natural * squeeze / 2, y: y + (isMiddle ? middleShift(font, size: state.fontSize) : 0))
    context.scaleBy(x: squeeze, y: 1)
    context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    context.textPosition = .zero
    CTLineDraw(line, context)
    context.restoreGState()
  }

  func drawImage(_ image: CGImage, source: CGRect, in target: CGRect) {
    context.saveGState()
    context.setBlendMode(state.blendMode)
    context.translateBy(x: target.minX, y: target.maxY)
    context.scaleBy(x: 1, y: -1)
    context.draw(image.cropping(to: source)!, in: CGRect(origin: .zero, size: target.size))
    context.restoreGState()
  }

  private func paint(_ shape: CGPath) {
    context.setBlendMode(state.blendMode)
    if case .color(let color) = state.fillStyle {
      context.setFillColor(color)
      context.addPath(shape)
      context.fillPath()
      return
    }
    context.saveGState()
    context.addPath(shape)
    context.clip()
    let reach: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    if case .linear(let gradient, let from, let to) = state.fillStyle {
      context.drawLinearGradient(gradient, start: from, end: to, options: reach)
    }
    if case .radial(let gradient, let from, let startRadius, let to, let endRadius) = state.fillStyle {
      context.drawRadialGradient(gradient, startCenter: from, startRadius: startRadius, endCenter: to, endRadius: endRadius, options: reach)
    }
    context.restoreGState()
  }
}

let canvasColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

// Chrome puts "middle" halfway between the typographic ascent and descent, scaled to one em.
private func middleShift(_ font: CTFont, size: Double) -> Double {
  guard let table = CTFontCopyTable(font, CTFontTableTag(kCTFontTableOS2), []) as Data?, table.count >= 72 else { return size * 0.3 }
  func metric(_ offset: Int) -> Double { Double(Int16(bitPattern: UInt16(table[offset]) << 8 | UInt16(table[offset + 1]))) }
  let (ascent, descent) = (metric(68), -metric(70))
  return (ascent - descent) / 2 / (ascent + descent) * size
}

private func cssColor(_ text: String) -> CGColor {
  func make(_ channels: [Double], _ alpha: Double) -> CGColor {
    CGColor(colorSpace: canvasColorSpace, components: channels.map { CGFloat(min(255, max(0, $0.rounded())) / 255) } + [CGFloat(alpha)])!
  }
  if text.hasPrefix("#") {
    let digits = text.dropFirst()
    let full = digits.count == 3 ? digits.map { "\($0)\($0)" }.joined() : String(digits)
    let value = Int(full, radix: 16)!
    return make([Double(value >> 16 & 255), Double(value >> 8 & 255), Double(value & 255)], 1)
  }
  let numbers = text.split(whereSeparator: { "rgba(), ".contains($0) }).map { Double($0)! }
  return make(Array(numbers.prefix(3)), numbers.count > 3 ? numbers[3] : 1)
}

func gradient(_ stops: [(Double, String)]) -> CGGradient {
  CGGradient(colorsSpace: canvasColorSpace, colors: stops.map { cssColor($0.1) } as CFArray, locations: stops.map { CGFloat($0.0) })!
}

// Straight alpha, as in ImageData.
func imageFrom(rgba: [UInt8], width: Int, height: Int) -> CGImage {
  CGImage(
    width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
    space: canvasColorSpace, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
    provider: CGDataProvider(data: Data(rgba) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent
  )!
}
