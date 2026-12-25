import Foundation

private let YELLOW = "#f7c00c"
private let RED = "#c4101c"
private let WHITE = "#eceef0"
private let GOLD = "#d0a044"
private let BLACK = "#0b0c0f"
private let BOARD = box(0.02, 0.6, 0.56, 0.88)

extension LiveryBrush {
  func paintGolfDesign(_ livery: Int) {
    switch livery {
    case 1: paintAll(YELLOW, paintSlash)
    case 2: paintAll(RED, paintMountains)
    case 3: paintAll(BLACK, paintGoldLines)
    default: break
    }
  }

  private func paintSlash() {
    let bars = [(0.1, -5.0), (0.29, 0.19), (0.4, 0.36)]
    let toRoof = 0.9125
    switch view {
    case .left, .right:
      for (from, to) in bars { fill(BLACK, [[from, 0.1], [to, 0.1], [to - 0.985, 1.45], [from - 0.985, 1.45]]) }
      fill(BLACK, box(-2, 0.1, 2.1, 0.255))
      paintNumber("16", BOARD, band: BLACK, bandInk: YELLOW)
      write("TRELLBY", at: [-0.72, 0.68], size: 0.11, color: YELLOW)
      write("GTI 16V", at: [-1.62, 0.83], size: 0.055, color: YELLOW)
    case .top:
      for (from, to) in bars { fill(BLACK, box(-1, to - toRoof, 1, from - toRoof)) }
      fill(BLACK, [[-0.52, 0.88], [0.52, 0.88], [0.44, 2.1], [-0.44, 2.1]])
      write("NORRSKEN", at: [0, 1.35], size: 0.13, color: YELLOW)
      write("16", at: [0, -0.1], size: 0.4, color: BLACK, font: .helveticaBold, angle: .pi)
    case .front: fill(BLACK, box(-1, 0.1, 1, 0.3))
    case .rear: fill(BLACK, box(-1, 0.1, 1, 1.45))
    }
  }

  private func paintMountains() {
    func range(_ lift: Double) -> Outline {
      (0...10).map { [-1.88 + Double($0) * 0.47, ($0 % 2 == 0 ? 0.42 : 0.8) + lift] } + [[2.82, 0], [-1.88, 0]]
    }
    switch view {
    case .left, .right:
      fill(BLACK, range(0.09))
      fill(WHITE, range(0))
      fill(BLACK, box(-2, 0.1, 2.1, 0.255))
      paintNumber("16", BOARD, band: BLACK)
      write("KORSVIK", at: [-0.47, 0.4], size: 0.12, color: RED, font: .avenirCondensedHeavyItalic)
      write("GTI 16V", at: [-1.62, 0.83], size: 0.055, color: WHITE)
    case .top:
      let peaks: Outline = [[-0.78, 1.97], [-0.52, 1.52], [-0.26, 1.77], [0, 1.32], [0.26, 1.77], [0.52, 1.52], [0.78, 1.97]]
      fill(BLACK, peaks.map { $0 - [0, 0.09] } + [[0.78, 2.1], [-0.78, 2.1]])
      fill(WHITE, peaks + [[0.78, 2.1], [-0.78, 2.1]])
      write("16", at: [0, -0.45], size: 0.55, color: WHITE, font: .helveticaBold, angle: .pi)
    case .front, .rear:
      fill(BLACK, box(-1, 0.42, 1, 0.51))
      fill(WHITE, box(-1, 0.1, 1, 0.42))
    }
  }

  private func paintGoldLines() {
    func frame(_ outline: Outline) {
      line(GOLD, outline + outline.prefix(2), width: 0.014)
      line(GOLD, grow(outline, -0.024) + grow(outline, -0.024).prefix(2), width: 0.005)
    }
    switch view {
    case .left, .right:
      frame([[1.84, 0.6], [1.84, 0.74], [0.95, 0.89], [-1.55, 0.89], [-1.7, 0.76], [-1.7, 0.6]])
      for pane in GOLF_SIDE_WINDOWS { fill(GOLD, grow(pane, 0.028)) }
      paintNumber("16", BOARD, ground: BLACK, ink: GOLD, band: GOLD, bandInk: BLACK)
      line(GOLD, BOARD + BOARD.prefix(2), width: 0.008)
      write("VOLTIX", at: [-0.62, 0.735], size: 0.13, color: GOLD)
    case .top:
      frame([[-0.64, 0.95], [0.64, 0.95], [0.58, 1.86], [-0.58, 1.86]])
      frame([[-0.5, -1.36], [0.5, -1.36], [0.5, 0.18], [-0.5, 0.18]])
      write("VOLTIX", at: [0, 1.35], size: 0.2, color: GOLD)
      write("16", at: [0, -0.6], size: 0.55, color: GOLD, font: .helveticaBold, angle: .pi)
    case .front: line(GOLD, [[-1, 0.385], [1, 0.385]], width: 0.01)
    case .rear: line(GOLD, [[-0.48, 0.755], [0.48, 0.755]], width: 0.01)
    }
  }
}
