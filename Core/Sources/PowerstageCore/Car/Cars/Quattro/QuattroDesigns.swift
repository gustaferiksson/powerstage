import Foundation

private let GRAPHITE = "#26292e"
private let SIGNAL = "#f4c81c"
private let TURQUOISE = "#0f8f95"
private let CREAM = "#f3ead6"
private let CORAL = "#f2694a"
private let SAND = "#f6b45c"
private let SILVER = "#b4b9be"
private let RED = "#c8161e"
private let BLACK = "#101114"

extension LiveryBrush {
  func paintQuattroDesign(_ livery: Int) {
    switch livery {
    case 1: paintAll(GRAPHITE, paintCheckers)
    case 2: paintAll(TURQUOISE, paintSunrise)
    case 3: paintAll(SILVER, paintSlash)
    default: break
    }
  }

  /// Squares that shrink from the first edge to the last one.
  private func fadeSquares(_ color: String, from: Double, to: Double, across: ClosedRange<Double>, size: Double, isAlongX: Bool = false) {
    let (columns, rows) = (Int(abs(to - from) / size), Int((across.upperBound - across.lowerBound) / size))
    for column in 0..<columns {
      let half = size / 2 * (1 - Double(column) / Double(columns))
      let along = from + (to > from ? 1 : -1) * (Double(column) + 0.5) * size
      for row in 0..<rows where (row + column) % 2 == 0 {
        let up = across.lowerBound + (Double(row) + 0.5) * size
        let middle: SIMD2<Double> = isAlongX ? [up, along] : [along, up]
        fill(color, box(middle.x - half, middle.y - half, middle.x + half, middle.y + half))
      }
    }
  }

  private func paintCheckers() {
    switch view {
    case .left, .right:
      fill(SIGNAL, box(-2.7, 0, -1.68, 1.5))
      fadeSquares(SIGNAL, from: -1.68, to: 0.6, across: 0.385...1.4, size: 0.145)
      fill(GRAPHITE, box(-2.7, 0, -1.465, 0.6))
      fill(SIGNAL, box(1.44, 0, 2.3, 0.3))
      paintNumber("5", QUATTRO_BOARD, band: SIGNAL, bandInk: GRAPHITE)
      write("VALDORF", at: [0.02, 0.268], size: 0.09, color: SIGNAL, font: .avenirCondensedHeavyItalic)
    case .top:
      fadeSquares(SIGNAL, from: 1.95, to: 0.7, across: -0.87...0.87, size: 0.145, isAlongX: true)
      write("5", at: [0, -0.3], size: 0.5, color: SIGNAL, font: .helveticaBold, angle: .pi)
      fill(SIGNAL, box(-1, -2.7, 1, -1.4))
      write("VALDORF", at: [0, -2.4], size: 0.24, color: GRAPHITE, font: .avenirCondensedHeavyItalic, angle: .pi)
    case .front: fill(SIGNAL, box(-1, 0, 1, 0.3))
    case .rear:
      fill(SIGNAL, box(-1, 0.6, 1, 1))
      fill(GRAPHITE, box(-1, 0.862, 1, 0.94))
    }
  }

  private func paintSunrise() {
    let bands = [(0.78, CREAM), (0.66, SAND), (0.54, CORAL), (0.42, CREAM), (0.34, TURQUOISE)]
    switch view {
    case .left, .right:
      for (radius, color) in bands { fill(color, circle([-1.11, 0.335], radius)) }
      fill(CREAM, box(-0.8, 0, 2.3, 0.345))
      fill(CORAL, box(-0.8, 0.345, 2.3, 0.385))
      for (color, level) in [(CORAL, 0.6), (TURQUOISE, 0.575), (CORAL, 0.41)] { fill(color, box(-2.7, 0, -1.465, level)) }
      paintNumber("5", QUATTRO_BOARD, ground: CREAM, ink: TURQUOISE, band: CORAL, bandInk: CREAM)
      write("VALDORF", at: [0.02, 0.268], size: 0.09, color: TURQUOISE, font: .avenirCondensedHeavyItalic)
    case .top:
      for (radius, color) in bands { fill(color, circle([0, 1.95], radius * 1.25)) }
      write("5", at: [0, -0.3], size: 0.5, color: CREAM, font: .helveticaBold, angle: .pi)
      fill(CORAL, box(-1, -0.76, 1, -0.7))
      fill(CREAM, box(-1, -2.7, 1, -2.1))
      write("VALDORF", at: [0, -2.4], size: 0.24, color: TURQUOISE, font: .avenirCondensedHeavyItalic, angle: .pi)
    case .front:
      fill(CREAM, box(-1, 0, 1, 0.345))
      fill(CORAL, box(-1, 0.345, 1, 0.385))
    case .rear:
      fill(CORAL, box(-1, 0.575, 1, 0.6))
      fill(CORAL, box(-1, 0, 1, 0.41))
    }
  }

  private func paintSlash() {
    switch view {
    case .left, .right:
      fill(RED, [[0.95, 0], [0.45, 0], [-1.25, 1.5], [-0.6, 1.5]])
      fill(BLACK, [[0.38, 0], [0.26, 0], [-1.45, 1.5], [-1.32, 1.5]])
      fill(BLACK, [[0.16, 0], [0.11, 0], [-1.6, 1.5], [-1.54, 1.5]])
      fill(BLACK, box(1.44, 0, 2.3, 0.3))
      fill(BLACK, box(-2.7, 0, -1.465, 0.42))
      paintNumber("5", QUATTRO_BOARD, band: BLACK)
      write("VALDORF", at: [-0.42, 0.268], size: 0.085, color: BLACK, font: .avenirCondensedHeavyItalic)
    case .top:
      fill(RED, [[0.12, 2.3], [0.68, 2.3], [0.68, -1.6], [0.12, -1.6]])
      fill(BLACK, [[0.02, 2.3], [0.07, 2.3], [0.07, -1.6], [0.02, -1.6]])
      write("5", at: [-0.32, -0.3], size: 0.5, color: BLACK, font: .helveticaBold, angle: .pi)
      fill(RED, box(-1, -2.7, 1, -2.1))
      write("VALDORF", at: [0, -2.4], size: 0.24, color: "#fff", font: .avenirCondensedHeavyItalic, angle: .pi)
    case .front: fill(BLACK, box(-1, 0, 1, 0.3))
    case .rear: fill(BLACK, box(-1, 0, 1, 0.42))
    }
  }
}
