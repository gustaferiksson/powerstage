import Foundation

private let GREEN = "#087a43"
private let WHITE = "#f3f4f2"
private let ORANGE = "#f07818"
private let PURPLE = "#3a1880"
private let TEAL = "#19c9c4"
private let PINK = "#f0357f"
private let GOLD = "#c8922c"
private let RED = "#c8141e"
private let BLACK = "#101114"
private let BOARD = box(0.02, 0.6, 0.56, 0.875)

/// A broad stroke with torn ends.
private func slash(_ from: SIMD2<Double>, _ to: SIMD2<Double>, width: Double, seed: Int) -> Outline {
  let random = randomFrom(seed)
  let along = (to - from) / ((to - from) * (to - from)).sum().squareRoot()
  let across = SIMD2(-along.y, along.x) * width
  func tear(_ end: SIMD2<Double>, _ facing: Double) -> Outline {
    range(-0.5, 0.5, 6).enumerated().map { index, share in end + across * share * facing + along * facing * (index % 2 == 0 ? 0 : 0.12 + random() * 0.22) }
  }
  return tear(to, 1) + tear(from, -1)
}

extension LiveryBrush {
  func paintDeltaDesign(_ livery: Int) {
    switch livery {
    case 1: paintAll(GREEN, paintWave)
    case 2: paintAll(PURPLE, paintSplash)
    case 3: paintAll(GOLD, paintGold)
    default: break
    }
  }

  private func paintWave() {
    let steps = range(1.6, -1.7, 48).map { z -> (z: Double, middle: Double, half: Double) in
      let share = (1.6 - z) / 3.3
      return (z, 0.64 + 0.1 * sin(z * 2.6 + 0.4) * (1 - share) + 0.13 * share, 0.145 * share)
    }
    func wave(_ lift: Double, _ spread: Double) -> Outline {
      let ends = steps + [(-2.2, 0.77, 0.145)]
      return ends.map { [$0.z, $0.middle + lift + $0.half * spread] } + ends.reversed().map { [$0.z, $0.middle + lift - $0.half * spread] }
    }
    switch view {
    case .left, .right:
      fill(ORANGE, wave(0.05, 1))
      fill(WHITE, wave(0, 1))
      paintNumber("4", BOARD, band: ORANGE)
      write("KORSVIK", at: [0.28, 0.42], size: 0.1, color: WHITE, font: .avenirCondensedHeavyItalic)
      write("OLIO VERDANI", at: [-0.565, 0.42], size: 0.062, color: WHITE)
    case .top:
      for side in SIDES {
        let swoosh = range(1.85, 0.6, 24).map { z -> (z: Double, x: Double, half: Double) in
          let share = (1.85 - z) / 1.25
          return (z, 0.08 + 0.42 * share * share, 0.12 * share)
        }
        for (color, shift) in [(ORANGE, 0.035), (WHITE, 0.0)] {
          fill(color, swoosh.map { [side * ($0.x + shift + $0.half), $0.z] } + swoosh.reversed().map { [side * ($0.x + shift - $0.half), $0.z] })
        }
      }
      fill(ORANGE, box(-1, -1, 1, -0.95))
      fill(WHITE, box(-1, -2, 1, -1))
      write("KORSVIK", at: [0, -1.27], size: 0.12, color: GREEN, font: .avenirCondensedHeavyItalic, angle: .pi)
      write("4", at: [0, -0.4], size: 0.55, color: WHITE, font: .helveticaBold, angle: .pi)
    case .front: break
    case .rear:
      fill(ORANGE, box(-1, 0.675, 1, 0.965))
      fill(WHITE, box(-1, 0.625, 1, 0.915))
    }
  }

  private func paintSplash() {
    switch view {
    case .left, .right:
      fill(TEAL, slash([1.35, 0.42], [-1.35, 0.98], width: 0.24, seed: 2))
      fill(PINK, slash([0.75, 0.36], [-1.25, 0.72], width: 0.1, seed: 6))
      fill(WHITE, slash([1.2, 0.68], [-0.4, 0.99], width: 0.05, seed: 9))
      paintNumber("4", BOARD, band: PINK)
      write("KORSVIK", at: [0.28, 0.42], size: 0.1, color: WHITE, font: .avenirCondensedHeavyItalic)
    case .top:
      fill(TEAL, slash([0.42, 1.5], [-0.4, 1.2], width: 0.26, seed: 3))
      fill(PINK, slash([0.36, 1.26], [-0.32, 1.01], width: 0.09, seed: 4))
      fill(WHITE, slash([0.3, 1.68], [-0.38, 1.43], width: 0.045, seed: 5))
      fill(TEAL, slash([0.42, -0.15], [-0.42, -0.5], width: 0.5, seed: 7))
      fill(PINK, slash([0.38, -0.62], [-0.3, -0.9], width: 0.1, seed: 8))
      write("4", at: [0, -0.38], size: 0.5, color: WHITE, font: .helveticaBold, angle: .pi)
      fill(TEAL, box(-1, -2, 1, -1.035))
      write("KORSVIK", at: [0, -1.27], size: 0.12, color: PURPLE, font: .avenirCondensedHeavyItalic, angle: .pi)
    case .front: fill(TEAL, box(-1, 0.05, 1, 0.31))
    case .rear:
      fill(TEAL, slash([0.45, 0.82], [-0.45, 0.88], width: 0.1, seed: 2))
      fill(PINK, slash([0.4, 0.75], [-0.45, 0.78], width: 0.04, seed: 3))
    }
  }

  private func paintGold() {
    switch view {
    case .left, .right:
      fill(BLACK, box(-2.1, 0, 2.2, 0.578))
      fill(RED, box(-1.4, 0.578, 1.4, 0.592))
      paintNumber("4", BOARD, ground: BLACK, ink: "#e4b458", band: RED)
      write("KORSVIK", at: [0.28, 0.42], size: 0.1, color: GOLD, font: .avenirCondensedHeavyItalic)
      write("OLIO VERDANI", at: [-0.565, 0.42], size: 0.062, color: GOLD)
    case .top:
      fill(BLACK, [[-0.62, 0.8], [0.62, 0.8], [0.52, 2.1], [-0.52, 2.1]])
      write("KORSVIK", at: [0, 1.22], size: 0.16, color: GOLD, font: .avenirCondensedHeavyItalic)
      write("4", at: [0, -0.4], size: 0.55, color: BLACK, font: .helveticaBold, angle: .pi)
      fill(BLACK, box(-1, -2, 1, -1.035))
      write("KORSVIK", at: [0, -1.27], size: 0.12, color: GOLD, font: .avenirCondensedHeavyItalic, angle: .pi)
    case .front: fill(BLACK, box(-1, 0, 1, 0.58))
    case .rear: fill(BLACK, box(-1, 0, 1, 0.6))
    }
  }
}
