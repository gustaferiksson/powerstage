import Foundation

private let CREAM = "#efe6cc"
private let GREEN = "#0f4329"
private let GOLD = "#d8a23a"
private let MINT = "#7fd3b6"
private let NAVY = "#152c57"
private let CORAL = "#f06a4e"
private let SLATE = "#1f262d"
private let SNOW = "#e8ecef"
private let ORANGE = "#e85c0c"
private let BOARD = box(0.1, 0.315, 0.6, 0.752)

extension LiveryBrush {
  func paintVolvoDesign(_ livery: Int) {
    switch livery {
    case 1: paintAll(GREEN, paintForest)
    case 2: paintAll(MINT, paintSteps)
    case 3: paintAll(SNOW, paintSnow)
    default: break
    }
  }

  private func paintForest() {
    switch view {
    case .left, .right:
      fill(CREAM, box(-2.6, 0.94, 2.3, 1.5))
      fill(CREAM, box(-2.6, 0.5, 2.3, 0.772))
      fill(GOLD, box(-2.6, 0.462, 2.3, 0.482))
      paintNumber("24", BOARD, band: GREEN, bandInk: CREAM)
      line(GREEN, BOARD + BOARD.prefix(2), width: 0.008)
      write("ÄLGKRAFT", at: [-0.19, 0.64], size: 0.085, color: GREEN)
      write("FROSTVIK", at: [-0.19, 0.38], size: 0.07, color: CREAM, font: .helveticaBold)
      write("ÄLGKRAFT", at: [-1.96, 0.67], size: 0.072, color: GREEN)
    case .top:
      fill(CREAM, box(-1, -1.5, 1, 0.78))
      for side in SIDES {
        for (from, to) in [(-2.6, -1.5), (0.78, 2.3)] {
          fill(CREAM, box(side * 0.14, from, side * 0.34, to))
          fill(GOLD, box(side * 0.365, from, side * 0.385, to))
        }
      }
      write("24", at: [0, -0.4], size: 0.55, color: GREEN, font: .helveticaBold, angle: .pi)
    case .front: fill(GOLD, box(-1, 0.462, 1, 0.482))
    case .rear:
      fill(CREAM, box(-1, 0.93, 1, 1.5))
      fill(GOLD, box(-1, 0.462, 1, 0.482))
    }
  }

  private func paintSteps() {
    switch view {
    case .left, .right:
      for (color, rim) in [(CORAL, 0.035), (NAVY, 0.0)] {
        for (from, top) in [(-0.1, 0.42), (-0.4, 0.56), (-0.7, 0.7), (-1, 1.5)] { fill(color, box(-2.6, 0.1, from + rim, top + rim)) }
        for (from, top) in [(1.35, 0.42), (1.6, 0.56), (1.85, 1.5)] { fill(color, box(from - rim, 0.1, 2.3, top + rim)) }
      }
      paintNumber("24", BOARD, band: CORAL)
      write("FROSTVIK", at: [-1.96, 0.675], size: 0.078, color: MINT, font: .helveticaBold)
      write("ÄLGKRAFT", at: [1.3, 0.81], size: 0.075, color: NAVY)
    case .top:
      for (color, rim) in [(CORAL, 0.035), (NAVY, 0.0)] {
        fill(color, box(-1, -2.6, 1, rim - 1))
        for (half, from) in [(1.0, 1.85), (0.54, 1.6), (0.27, 1.35)] { fill(color, box(-half - rim, from - rim, half + rim, 2.3)) }
      }
      write("24", at: [0, -0.35], size: 0.55, color: NAVY, font: .helveticaBold, angle: .pi)
    case .front, .rear: fill(NAVY, box(-1, 0.1, 1, 1.5))
    }
  }

  private func paintSnow() {
    paintSplinters([SNOW, SNOW, SNOW, "#a7b5bf", "#647885", "#2b3640"], body: CarPanels(side: 0.8, roof: -1.45...0.65, belt: 0.92, gutter: 1.37))
    switch view {
    case .left, .right:
      paintNumber("24", BOARD, ground: SLATE, ink: SNOW, band: ORANGE)
      write("FROSTVIK", at: [-1.96, 0.675], size: 0.078, color: ORANGE, font: .helveticaBold)
    case .top: write("24", at: [0, -0.4], size: 0.6, color: ORANGE, font: .helveticaBold, angle: .pi)
    case .front, .rear: break
    }
  }
}
