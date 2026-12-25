import Foundation

private let WHITE = "#eceded"
private let YELLOW = "#f7bd12"
private let RED = "#c8161e"
private let GREY = "#3a3634"
private let BLACK = "#101114"
private let SEAM = "rgba(16,18,22,0.75)"
private let DOOR_WINDOW: Outline = [[0.49, 0.955], [0.165, 1.243], [-0.335, 1.254], [-0.345, 0.968]]
private let QUARTER_WINDOW: Outline = [[-0.425, 0.972], [-0.415, 1.254], [-0.77, 1.249], [-1.1, 0.99]]
private let WINDOW_FRAME: Outline = [[0.57, 0.928], [0.2, 1.266], [-0.3, 1.275], [-0.8, 1.27], [-1.16, 0.972], [-0.6, 0.95]]
private let WINDSCREEN: Outline = [[-0.655, 0.945], [0.655, 0.945], [0.55, 1.246], [-0.55, 1.246]]
private let REAR_WINDOW: Outline = [[-0.6, 1.02], [0.6, 1.02], [0.53, 1.24], [-0.53, 1.24]]

let QUATTRO_BOARD = box(-0.27, 0.575, 0.27, 0.88)
let QUATTRO_LOOKS = [
  LiveryLook(rim: 0xe9e9e6, trim: 0xf7bd12, body: WHITE, line: GREY, ink: GREY, banner: (YELLOW, GREY)),
  LiveryLook(rim: 0xf4c81c, trim: 0xf4c81c, body: "#26292e", line: "#f4c81c", ink: "#f4c81c", banner: ("#f4c81c", "#26292e")),
  LiveryLook(rim: 0xf3ead6, trim: 0xf2694a, body: "#0f8f95", line: "#f3ead6", ink: "#f3ead6", banner: ("#f3ead6", "#0f8f95")),
  LiveryLook(rim: 0x1a1b1e, trim: 0xc8161e, body: "#b4b9be", line: RED, ink: RED, banner: (RED, "#fff"), metalness: 0.5),
]

extension LiveryBrush {
  func paintQuattroRings(at middle: SIMD2<Double>, radius: Double, color: String) {
    for step in [-1.5, -0.5, 0.5, 1.5] {
      let ring = circle(middle + [step * radius * 1.42, 0], radius)
      line(color, ring + [ring[0]], width: radius * 0.24)
    }
  }
}

private extension LiveryBrush {
  func paintWorks() {
    switch view {
    case .left, .right: paintFlank()
    case .front: paintFront()
    case .rear: paintRear()
    case .top: paintTop()
    }
  }

  func paintFlank() {
    let slope = SIMD2(-1, 0.62)
    for (offset, color, width) in [(0.0, GREY, 0.125), (0.1, RED, 0.07), (0.205, YELLOW, 0.135)] {
      let bend = SIMD2(-0.34 + offset * 0.28, 0.335 + offset)
      line(color, [[1.35, bend.y], bend, bend + slope * 2.4], width: width)
    }
    for (from, to, levels) in [(1.465, 2.3, [0.562, 0.33, 0.27]), (-2.7, -1.465, [0.6, 0.42, 0.36])] {
      for (color, level) in zip([YELLOW, RED, GREY], levels) { fill(color, box(from, 0.05, to, level)) }
    }
    paintNumber("5", QUATTRO_BOARD, band: GREY, bandInk: YELLOW)
    fill(GREY, box(-0.8, 0.05, 0.76, 0.385))
    write("AUDI SPORT", at: [0, 0.264], size: 0.075, color: WHITE, font: .helveticaBold)
    write("VALDORF", at: [0.02, 0.538], size: 0.062, color: GREY, font: .avenirCondensedHeavyItalic)
  }

  func paintFlankDetails(_ look: LiveryLook) {
    fill(BLACK, WINDOW_FRAME)
    for pane in [DOOR_WINDOW, QUARTER_WINDOW] { cut(pane) }
    line("#2b2e33", [[-0.382, 0.955], [-0.374, 1.275]], width: 0.004)
    line(SEAM, [[0.555, 0.92], [0.575, 0.58], [0.56, 0.38]], width: 0.006)
    line(SEAM, [[-0.385, 0.945], [-0.4, 0.58], [-0.39, 0.38]], width: 0.006)
    line(SEAM, [[0.56, 0.905], [1.1, 0.862], [1.88, 0.77]], width: 0.004)
    fill(BLACK, box(-0.335, 0.892, -0.2, 0.93))
    fill("#2e3136", box(-0.322, 0.906, -0.225, 0.922))
    fill(BLACK, [[-0.635, 0.46], [-0.735, 0.46], [-0.735, 0.765], [-0.635, 0.765]])
    for y in stride(from: 0.5, to: 0.75, by: 0.05) { line(look.line, [[-0.635, y], [-0.735, y]], width: 0.008) }
    for step in 0..<4 { line("rgba(16,18,22,0.85)", [[-1.2 - Double(step) * 0.03, 1.13], [-1.27 - Double(step) * 0.03, 1.06]], width: 0.01) }
    fill("#e07a12", box(0.63, 0.785, 0.69, 0.812))
    write("TRELLBY", at: [1.72, 0.42], size: 0.058, color: look.ink, font: .helveticaBold)
    write("quattro", at: [-1.72, 0.5], size: 0.075, color: look.ink, font: .helveticaBoldItalic)
    for (z, y, radius) in QUATTRO_ARCHES {
      cut(circle([z, y], radius - 0.006))
      cut(box(z - radius + 0.006, 0.05, z + radius - 0.006, y))
    }
  }

  func paintTop() {
    for (offset, color, width) in [(0.0, GREY, 0.14), (0.115, RED, 0.08), (0.235, YELLOW, 0.15)] {
      line(color, [[-1, 1.15 + offset], [1, 1.95 + offset]], width: width)
      fill(color, box(-1, -0.86 + offset - width / 2, 1, -0.86 + offset + width / 2))
    }
    paintQuattroRings(at: [0, 0.03], radius: 0.085, color: GREY)
    write("5", at: [0, -0.3], size: 0.4, color: GREY, font: .helveticaBold, angle: .pi)
    fill(GREY, box(-1, -1.62, 1, -1.38))
    fill(YELLOW, box(-1, -2.7, 1, -2.12))
    write("VALDORF", at: [0, -2.4], size: 0.24, color: GREY, font: .avenirCondensedHeavyItalic, angle: .pi)
  }

  func paintTopDetails() {
    for x in [-0.66, 0.66] { line(SEAM, [[x, 0.7], [x * 1.1, 1.86]], width: 0.005) }
    for side in SIDES { fill(BLACK, box(side * 0.36 - 0.2, 0.86, side * 0.36 + 0.2, 1.22)) }
    fill(BLACK, box(-0.75, 0.5, 0.75, 0.675))
    line(SEAM, [[-0.72, -1.52], [0.72, -1.52]], width: 0.005)
  }

  func paintFront() {
    fill(YELLOW, box(-1, 0.05, 1, 0.562))
    fill(RED, box(-1, 0.05, 1, 0.33))
    fill(GREY, box(-1, 0.05, 1, 0.27))
  }

  func paintFrontDetails(_ look: LiveryLook) {
    fill(BLACK, box(-0.775, 0.59, 0.775, 0.762))
    cut(box(-0.392, 0.606, 0.392, 0.746))
    cut(box(-0.37, 0.282, 0.37, 0.443))
    write("VALDORF", at: [0, 0.505], size: 0.075, color: look.ink, font: .avenirCondensedHeavyItalic)
    fill(BLACK, grow(WINDSCREEN, 0.022))
    cut(WINDSCREEN)
    fill(look.banner.ground, [[-0.575, 1.18], [0.575, 1.18], [0.548, 1.25], [-0.548, 1.25]])
    write("POWERSTAGE", at: [0, 1.214], size: 0.06, color: look.banner.ink, font: .helveticaBold)
  }

  func paintRear() {
    fill(YELLOW, box(-1, 0.05, 1, 0.6))
    fill(RED, box(-1, 0.05, 1, 0.42))
    fill(GREY, box(-1, 0.05, 1, 0.36))
  }

  func paintRearDetails(_ look: LiveryLook) {
    fill(BLACK, box(-0.775, 0.675, 0.775, 0.835))
    fill("#0b0c0e", box(-0.275, 0.435, 0.275, 0.565))
    fill("#f1f1f1", box(-0.26, 0.447, 0.26, 0.553))
    write("PWR 005", at: [0, 0.499], size: 0.085, color: BLACK, font: .helveticaBold)
    paintQuattroRings(at: [-0.52, 0.9], radius: 0.032, color: look.ink)
    write("quattro", at: [0.52, 0.9], size: 0.075, color: look.ink, font: .helveticaBoldItalic)
    line(SEAM, [[-0.72, 0.855], [0.72, 0.855]], width: 0.005)
    fill(BLACK, grow(REAR_WINDOW, 0.022))
    cut(REAR_WINDOW)
  }
}

func paintQuattroLivery(_ livery: Int) -> Texture {
  let look = QUATTRO_LOOKS[livery]
  return QUATTRO_SHEET.paint { brush in
    if livery == 0 { brush.paintAll(WHITE, brush.paintWorks) } else { brush.paintQuattroDesign(livery) }
    switch brush.view {
    case .left, .right: brush.paintFlankDetails(look)
    case .front: brush.paintFrontDetails(look)
    case .rear: brush.paintRearDetails(look)
    case .top: brush.paintTopDetails()
    }
  }
}
