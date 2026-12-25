import Foundation

private let WHITE = "#f0f1f2"
private let RED = "#cf101c"
private let BLACK = "#121418"
private let LIME = "#a4dc16"
private let NIGHT = "#0a1024"
private let ICE = "#d9f7ee"
private let AURORA = "#3df0a4"
private let BOARD = box(0.36, 0.38, 0.77, 0.82)

extension LiveryBrush {
  func paintImprezaDesign(_ livery: Int) {
    switch livery {
    case 1: paintAll(WHITE, paintArrowhead)
    case 2: paintAll(LIME, paintLightning)
    case 3: paintAll(NIGHT, paintAurora)
    default: break
    }
  }

  private func paintArrowhead() {
    switch view {
    case .left, .right:
      for (color, tip) in [(BLACK, 0.37), (WHITE, 0.33), (RED, 0.29)] {
        fill(color, [[tip, 0.58], [tip - 0.65, 1.45], [-2.4, 1.45], [-2.4, 0.1], [tip - 0.36, 0.1]])
      }
      paintNumber("7", BOARD, band: BLACK)
      line(BLACK, BOARD + BOARD.prefix(2), width: 0.006)
      write("KORSVIK", at: [1.22, 0.785], size: 0.056, color: RED, font: .avenirCondensedHeavyItalic)
      write("NORRSKEN", at: [-0.38, 0.42], size: 0.085, color: WHITE)
      write("FJELL OIL", at: [-1.9, 0.5], size: 0.06, color: WHITE)
    case .top:
      for (color, tip) in [(BLACK, 0.13), (WHITE, 0.09), (RED, 0.05)] {
        fill(color, [[0, tip], [0.55, tip - 0.32], [1, tip - 0.32], [1, -2.4], [-1, -2.4], [-1, tip - 0.32], [-0.55, tip - 0.32]])
      }
      for (color, grown) in [(BLACK, 0.035), (RED, 0.0)] {
        fill(color, [[0, 1.98 + grown * 2], [0.5 + grown, 0.8], [-0.5 - grown, 0.8]])
      }
      write("7", at: [0, -0.72], size: 0.36, color: WHITE, font: .helveticaBold, angle: .pi)
    case .front: break
    case .rear:
      fill(RED, box(-1, 0.1, 1, 1.5))
      write("NORRSKEN", at: [0, 0.74], size: 0.1, color: WHITE)
    }
  }

  private func paintLightning() {
    let edge: Outline = [[2.4, 0.26], [1.72, 0.3], [0.82, 0.45], [0.95, 0.56], [-0.18, 0.62], [-0.03, 0.75], [-1.2, 0.93], [-1.2, 1.5]]
    let bolt: Outline = [[-0.12, 0.9], [0.32, 0.9], [0.08, 1.3], [0.24, 1.3], [-0.2, 2.05], [-0.04, 1.5], [-0.24, 1.5]]
    switch view {
    case .left, .right:
      fill(BLACK, edge + [[-2.4, 1.5], [-2.4, 0], [2.4, 0]])
      line(WHITE, edge, width: 0.018)
      paintNumber("7", BOARD, band: BLACK, bandInk: LIME)
      line(BLACK, BOARD + BOARD.prefix(2), width: 0.006)
      write("NORRSKEN", at: [-0.38, 0.45], size: 0.085, color: LIME)
      write("FJELL", at: [-1.72, 0.83], size: 0.075, color: LIME)
      write("KORSVIK", at: [1.22, 0.785], size: 0.056, color: BLACK, font: .avenirCondensedHeavyItalic)
    case .top:
      fill(BLACK, box(-1, -2.4, 1, -1.2))
      fill(BLACK, bolt)
      line(WHITE, bolt + bolt.prefix(2), width: 0.014)
      write("7", at: [0, -0.7], size: 0.42, color: BLACK, font: .helveticaBold, angle: .pi)
    case .front: fill(BLACK, box(-1, 0.1, 1, 0.26))
    case .rear:
      fill(BLACK, box(-1, 0.1, 1, 1.5))
      write("NORRSKEN", at: [0, 0.74], size: 0.1, color: LIME)
    }
  }

  /// Curtains with a sharp lower edge that fade upwards. `around` runs along the sides and on over the nose and tail.
  private func paintAurora() {
    let curtains = [("150,70,230", 0.6, 0.075, 1.9, 0.3), ("40,190,220", 0.5, 0.07, 2.5, 1.7), ("61,240,164", 0.38, 0.085, 1.5, 3.4)]
    let along = range(-2.4, 2.4, 60)
    let isSide = view == .left || view == .right
    func around(_ at: Double) -> Double {
      switch view {
      case .left, .right, .top: at
      case .front: sheet.front + 0.8 - abs(at)
      case .rear: sheet.rear - 0.8 + abs(at)
      }
    }
    let random = randomFrom(21)
    for _ in 0..<130 { fill("rgba(255,255,255,0.8)", circle([random() * 4.6 - 2.3, isSide ? 0.7 + random() * 0.7 : random() * 4.6 - 2.3], 0.003 + random() * 0.004)) }
    for (color, base, swing, bends, phase) in curtains {
      for step in 0..<11 {
        let glow = 0.8 * pow(1 - Double(step) / 11, 1.6)
        for side in view == .top ? SIDES : [1] {
          func edge(_ step: Int) -> Outline {
            along.map { at in
              let height = base + swing * sin(around(at) * bends + phase) + swing * 0.4 * sin(around(at) * bends * 2.7) + Double(step) * 0.033
              return view == .top ? [side * (height - 0.32), at] : [at, height]
            }
          }
          fill("rgba(\(color),\(glow))", edge(step) + edge(step + 1).reversed())
        }
      }
    }
    switch view {
    case .left, .right:
      paintNumber("7", BOARD, ground: NIGHT, ink: ICE, band: AURORA, bandInk: NIGHT)
      write("NORRSKEN", at: [-0.38, 0.36], size: 0.08, color: ICE)
    case .top: write("7", at: [0, -0.7], size: 0.42, color: ICE, font: .helveticaBold, angle: .pi)
    case .front: break
    case .rear: write("NORRSKEN", at: [0, 0.76], size: 0.1, color: ICE)
    }
  }
}
