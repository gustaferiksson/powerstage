import Foundation

private let BLUE = "#0b46d8"
private let NEON = "#dff21e"
private let WHITE = "#eceef1"
private let ORANGE = "#f2560a"
private let BLACK = "#0c0d10"
private let RED = "#d3131c"
private let BOARD = box(0.5, 0.44, 1.0, 0.68)

extension LiveryBrush {
  func paintYarisDesign(_ livery: Int) {
    switch livery {
    case 1: paintAll(BLUE, paintElectric)
    case 2: paintAll(ORANGE, paintShards)
    case 3: paintAll(WHITE, paintPrototype)
    default: break
    }
  }

  private func paintElectric() {
    switch view {
    case .left, .right:
      fill(WHITE, [[1.15, -0.05], [1.15, 0.12], [0.35, 0.44], [-0.62, 0.55], [-0.62, 0.3], [0.1, -0.05]])
      fill(NEON, [[0.95, -0.05], [0.25, 0.3], [-0.62, 0.42], [-0.62, 0.2], [0.05, -0.05]])
      fill(WHITE, [[-0.2, 0.68], [-1.4, 0.86], [-1.75, 0.95], [-1.75, 0.62], [-1, 0.6]])
      fill(NEON, [[2.02, -0.1], [1.95, 0.36], [2.5, 0.46], [2.5, -0.1]])
      fill(NEON, box(-1.8, -0.1, -1.36, 0.45))
      paintNumber("69", BOARD, band: BLACK, bandInk: NEON)
      write("ARCTIC", at: [0.12, 0.6], size: 0.15, color: WHITE)
    case .top:
      fill(WHITE, [[-0.5, 0.6], [0.5, 0.6], [0.3, 2], [-0.3, 2]])
      fill(NEON, [[-0.14, 0.6], [0.14, 0.6], [0.1, 2], [-0.1, 2]])
      fill(WHITE, [[-0.5, 0.66], [0.5, 0.66], [0.3, -0.95], [-0.3, -0.95]])
      write("69", at: [0, 0.1], size: 0.4, color: BLUE, font: .helveticaBold, angle: .pi)
    case .front:
      fill(WHITE, [[-0.32, 0.72], [0.32, 0.72], [0, 0.46]])
      fill(NEON, [[-0.107, 0.72], [0.107, 0.72], [0, 0.55]])
      fill(NEON, [[0.56, -0.1], [0.6, 0.28], [1, 0.46], [1, -0.1]])
      fill(NEON, [[-0.56, -0.1], [-0.6, 0.28], [-1, 0.46], [-1, -0.1]])
    case .rear:
      fill(WHITE, box(-1, 0.6, 1, 0.8))
      fill(BLUE, box(-0.5, 0.45, 0.5, 0.8))
      write("ARCTIC", at: [0, 0.58], size: 0.15, color: WHITE)
      fill(BLACK, box(-1, 0.05, 1, 0.45))
    }
  }

  /// Triangles that take over the car towards the tail.
  private func paintShards() {
    let random = randomFrom(17)
    let size = 0.17
    func paintTriangles(_ thickness: (SIMD2<Double>) -> Double) {
      for row in -13...16 {
        for column in -13...16 {
          let corner = SIMD2(Double(column), Double(row)) * size
          let turned = (row + column) % 2 == 0
          let halves: [Outline] = turned ? [[[0, 0], [1, 0], [0, 1]], [[1, 0], [1, 1], [0, 1]]] : [[[0, 0], [1, 0], [1, 1]], [[0, 0], [1, 1], [0, 1]]]
          for half in halves {
            let place = half.map { corner + $0 * size }
            let share = thickness((place[0] + place[1] + place[2]) / 3)
            let (draw, tone) = (random(), random())
            if draw < share { fill(tone < 0.75 ? BLACK : "#2c2f35", grow(place, 0.002)) } else if draw < share + 0.16 { fill(tone < 0.5 ? "#ff8b3d" : "#b93c04", place) }
          }
        }
      }
    }
    func fade(_ z: Double) -> Double { smoothstep(0.75, -1.35, z) }
    switch view {
    case .left, .right:
      paintTriangles { fade($0.x) }
      paintNumber("69", BOARD, band: BLACK)
      write("NORRSKEN", at: [0.02, 0.38], size: 0.12, color: WHITE)
    case .top:
      paintTriangles { fade($0.y) }
      write("69", at: [0, 0.3], size: 0.36, color: WHITE, font: .helveticaBold, angle: .pi)
      write("NORRSKEN", at: [0, 1.72], size: 0.14, color: WHITE)
    case .front: paintTriangles { _ in 0 }
    case .rear:
      paintTriangles { _ in 0.93 }
      write("NORRSKEN", at: [0, 0.58], size: 0.12, color: WHITE)
    }
  }

  private func paintPrototype() {
    paintSwirls(dark: BLACK, light: WHITE, body: CarPanels(side: 0.85, roof: -0.95...0.68, belt: 0.72, gutter: 1.14))
    switch view {
    case .left, .right: paintNumber("69", BOARD, band: RED)
    case .top:
      fill(RED, box(-0.22, -0.12, 0.22, 0.3))
      write("69", at: [0, 0.09], size: 0.34, color: WHITE, font: .helveticaBold, angle: .pi)
    case .front: break
    case .rear:
      fill(RED, box(-0.24, 0.5, 0.24, 0.7))
      write("69", at: [0, 0.6], size: 0.18, color: WHITE, font: .helveticaBold)
    }
  }
}
