import Foundation

private let BROWN = "#43200f"
private let CREAM = "#f6e3b6"
private let AMBER = "#f4a51c"
private let ORANGE = "#dc5210"
private let GREEN = "#0c3d2a"
private let YELLOW = "#f5c518"
private let RED = "#b3101a"
private let IVORY = "#eeeae0"
private let BLACK = "#0e0f12"
private let BOARD = box(-0.35, 0.36, 0.17, 0.72)

extension LiveryBrush {
  func paintEscortDesign(_ livery: Int) {
    switch livery {
    case 1: paintAll(BROWN, paintRays)
    case 2: paintAll(GREEN, paintRacingGreen)
    case 3: paintAll(RED, paintWorks)
    default: break
    }
  }

  private func paintRays() {
    let rays = [(ORANGE, 0.33, 0.5), (AMBER, 0.53, 0.68), (CREAM, 0.71, 0.86)]
    switch view {
    case .left, .right:
      for (color, from, to) in rays { fill(color, [[1.74, 0.5], [-2.13, from], [-2.4, from], [-2.4, to], [-2.13, to]]) }
      fill(BLACK, box(-2.2, 0.2, 1.8, 0.275))
      paintNumber("8", BOARD, ground: CREAM, ink: BROWN, band: BROWN, bandInk: CREAM)
      line(BROWN, BOARD + BOARD.prefix(2), width: 0.006)
      write("BRANTVIK", at: [0.95, 0.815], size: 0.08, color: CREAM)
      write("RS 1800", at: [-1.05, 0.845], size: 0.06, color: CREAM)
    case .top:
      for (color, from, to) in [(CREAM, 0.0, 0.1), (AMBER, 0.14, 0.27), (ORANGE, 0.31, 0.46)] {
        for side in SIDES { fill(color, [[0, 1.78], [side * from, 0.6], [side * from, -2.3], [side * to, -2.3], [side * to, 0.6]]) }
      }
      fill(BROWN, circle([0, -0.4], 0.32))
      write("8", at: [0, -0.4], size: 0.46, color: CREAM, font: .helveticaBold, angle: .pi)
    case .front: write("FJELL OIL", at: [0, 0.33], size: 0.07, color: CREAM)
    case .rear: for (color, from, to) in rays { fill(color, box(-1, from, 1, to)) }
    }
  }

  private func paintRacingGreen() {
    switch view {
    case .left, .right:
      fill(YELLOW, [[1.42, 0.92], [1.2, 0.1], [2, 0.1], [2, 0.92]])
      fill(YELLOW, box(-2.3, 0.728, 1.6, 0.752))
      fill(BLACK, box(-2.2, 0.2, 1.8, 0.275))
      paintNumber("8", BOARD, band: YELLOW, bandInk: GREEN)
      write("FJELL OIL", at: [-1.02, 0.835], size: 0.085, color: YELLOW)
      write("RS 1800", at: [0.92, 0.82], size: 0.065, color: YELLOW)
    case .top:
      fill(YELLOW, box(-1, 1.42, 1, 1.9))
      for side in SIDES { fill(YELLOW, box(side * 0.08, -2.3, side * 0.25, 1.9)) }
      write("8", at: [-0.4, -0.4], size: 0.34, color: YELLOW, font: .helveticaBold, angle: .pi)
    case .front:
      fill(YELLOW, box(-1, 0.1, 1, 0.9))
      write("FJELL OIL", at: [0, 0.33], size: 0.07, color: GREEN)
    case .rear: for side in SIDES { fill(YELLOW, box(side * 0.08, 0.1, side * 0.25, 1.5)) }
    }
  }

  private func paintWorks() {
    switch view {
    case .left, .right:
      fill(IVORY, box(-2.3, 0.915, 2, 1.5))
      fill(IVORY, box(-2.3, 0.728, 2, 0.752))
      fill(BLACK, box(-2.2, 0.2, 1.8, 0.275))
      fill(IVORY, circle([-0.09, 0.55], 0.215))
      write("8", at: [-0.09, 0.545], size: 0.32, color: BLACK, font: .helveticaBold)
      write("BRANTVIK", at: [0.95, 0.82], size: 0.08, color: IVORY)
      write("RS 1800", at: [-1.05, 0.835], size: 0.065, color: IVORY)
    case .top:
      fill(IVORY, box(-1, -1.55, 1, 0.55))
      fill(IVORY, [[-0.36, 0.5], [0.36, 0.5], [0.27, 1.9], [-0.27, 1.9]])
      fill(RED, circle([0, -0.4], 0.32))
      write("8", at: [0, -0.4], size: 0.46, color: IVORY, font: .helveticaBold, angle: .pi)
    case .front: fill(IVORY, box(-1, 0.728, 1, 0.752))
    case .rear:
      fill(IVORY, box(-1, 0.9, 1, 1.5))
      fill(IVORY, box(-1, 0.728, 1, 0.752))
    }
  }
}
