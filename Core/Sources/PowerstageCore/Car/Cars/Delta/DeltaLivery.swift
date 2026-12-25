import Foundation

private let WHITE = "#e8e9ea"
private let BLUE = "#14275f"
private let SKY = "#4aa3dc"
private let RED = "#cc1420"
private let BLACK = "#101114"
private let SEAM = "rgba(16,18,22,0.75)"
private let DOOR_WINDOW: Outline = [[0.645, 0.925], [0.205, 1.288], [-0.225, 1.3], [-0.205, 0.925]]
private let REAR_WINDOW: Outline = [[-0.315, 0.93], [-0.33, 1.302], [-0.845, 1.298], [-0.878, 0.948]]
private let QUARTER_WINDOW: Outline = [[-0.915, 0.95], [-0.882, 1.296], [-0.9, 1.296], [-1.165, 0.958]]
private let WINDOW_FRAME: Outline = [[0.735, 0.9], [0.225, 1.316], [-0.92, 1.322], [-1.21, 0.935], [-0.25, 0.905]]
private let WINDSCREEN: Outline = [[-0.67, 0.915], [0.67, 0.915], [0.56, 1.288], [-0.56, 1.288]]
private let HATCH_WINDOW: Outline = [[-0.655, 1.015], [0.655, 1.015], [0.555, 1.278], [-0.555, 1.278]]

/// Where the drawings for the loose badges lie on the front of the sheet, a part of it that no panel uses. They are drawn at twice their size.
let DELTA_BADGES = [
  (art: SIMD2(-0.8, 0.83), size: SIMD2(0.1, 0.1)),
  (art: SIMD2(-0.65, 0.83), size: SIMD2(0.13, 0.08)),
  (art: SIMD2(-0.48, 0.83), size: SIMD2(0.16, 0.09)),
  (art: SIMD2(-0.16, 0.83), size: SIMD2(0.4, 0.075)),
  (art: SIMD2(0.36, 0.83), size: SIMD2(0.56, 0.075)),
]

let DELTA_LOOKS = [
  LiveryLook(rim: 0xe3e4e5, trim: 0xb80f1a, body: WHITE, line: BLUE, ink: "#fff", banner: (BLUE, "#fff")),
  LiveryLook(rim: 0xeceeee, trim: 0xf07818, body: "#087a43", line: "#f3f4f2", ink: "#f3f4f2", banner: ("#f3f4f2", "#087a43")),
  LiveryLook(rim: 0xe6e7ea, trim: 0xf0357f, body: "#3a1880", line: "#19c9c4", ink: "#19c9c4", banner: ("#19c9c4", "#3a1880")),
  LiveryLook(rim: 0x1a1b1e, trim: 0xb80f1a, body: "#c8922c", line: "#c8922c", ink: "#c8922c", banner: (BLACK, "#c8922c"), metalness: 0.45),
]

private extension LiveryBrush {
  func paintStripes() {
    for (offset, color, width) in [(0.0, BLUE, 0.12), (0.095, SKY, 0.046), (0.15, RED, 0.034)] {
      let bend = SIMD2(-0.956 - offset / 2, 0.675 - offset)
      line(color, [[2.1, bend.y - 0.05], [1.76, bend.y - 0.05], [1.3, bend.y], bend, bend + [-0.6, 0.8]], width: width)
    }
  }

  func paintFlank() {
    fill(WHITE, box(-2, 0.05, 2.1, 1.5))
    paintStripes()
    fill(WHITE, box(1.41, 0.05, 2.1, 0.578))
    fill(BLUE, box(-2, 0.05, 2.1, 0.33))
    fill(BLUE, box(-2, 0.05, -1.3, 0.475))

    fill("#f6f6f6", box(0.02, 0.6, 0.56, 0.875))
    fill(BLUE, box(0.02, 0.828, 0.56, 0.875))
    write("POWERSTAGE", at: [0.29, 0.851], size: 0.04, color: "#fff", font: .helveticaBold)
    write("4", at: [0.29, 0.712], size: 0.21, color: BLACK, font: .helveticaBold)
    write("KORSVIK", at: [0.28, 0.42], size: 0.1, color: BLUE, font: .avenirCondensedHeavyItalic)
    write("OLIO VERDANI", at: [-0.565, 0.42], size: 0.062, color: RED, font: .helveticaBoldItalic)
  }

  func paintFlankDetails() {
    fill(BLACK, box(-0.9, 0.05, 0.9, 0.315))
    fill(BLACK, box(1.4, 0.434, 2.1, 0.53))
    fill(BLACK, box(-2, 0.488, -1.4, 0.6))
    line("rgba(16,18,22,0.35)", [[0.79, 0.578], [-0.86, 0.578]], width: 0.004)
    write("TRELLBY", at: [1.725, 0.482], size: 0.045, color: "#fff", font: .helveticaBold)
    write("TRELLBY", at: [-1.69, 0.544], size: 0.045, color: "#fff", font: .helveticaBold)

    fill(BLACK, WINDOW_FRAME)
    for pane in [DOOR_WINDOW, REAR_WINDOW, QUARTER_WINDOW] { cut(pane) }
    fill(BLACK, [[0.735, 0.9], [0.52, 0.905], [0.52, 1.04]])
    line("#2b2e33", [[-0.262, 0.91], [-0.278, 1.316]], width: 0.004)
    line(BLACK, [[-1.12, 1.322], [-0.3, 1.332], [0.2, 1.322], [0.76, 0.9]], width: 0.013)
    for offset in [0.0, 0.026, 0.052] { line("rgba(16,18,22,0.85)", [[-0.985 - offset, 1.285], [-1.262 - offset, 0.95]], width: 0.009) }

    line(SEAM, [[0.765, 0.9], [0.795, 0.58], [0.76, 0.315]], width: 0.006)
    line(SEAM, [[-0.262, 0.91], [-0.285, 0.58], [-0.28, 0.315]], width: 0.006)
    line(SEAM, [[-1.215, 0.935], [-1.225, 0.78], [-1.19, 0.65]], width: 0.006)
    line(SEAM, [[0.765, 0.895], [1.4, 0.822], [1.86, 0.762]], width: 0.004)
    for (z, y) in [(-0.12, 0.838), (-1.07, 0.868)] {
      fill(BLACK, box(z - 0.088, y - 0.03, z + 0.088, y + 0.03))
      fill("#2e3136", box(z - 0.075, y - 0.006, z + 0.03, y + 0.02))
    }
    if view == .left { line(SEAM, box(-1.63, 0.8, -1.47, 0.925) + [[-1.63, 0.8]], width: 0.004) }
    fill("#e07a12", box(0.88, 0.625, 0.935, 0.652))
    fill("#f2c21a", box(0.865, 0.8, 0.945, 0.845))
    write("HF", at: [0.905, 0.823], size: 0.045, color: RED, font: .avenirCondensedHeavyItalic)
    for (z, y, radius) in DELTA_ARCHES {
      cut(circle([z, y], radius - 0.006))
      cut(box(z - radius + 0.006, 0.05, z + radius - 0.006, y))
    }
  }

  func paintTop() {
    fill(WHITE, box(-0.9, -2, 0.9, 2.1))
    for (offset, color, width) in [(0.0, BLUE, 0.15), (0.12, SKY, 0.055), (0.185, RED, 0.04)] {
      line(color, [[-0.9, 0.72 - offset], [0, 1.68 - offset], [0.9, 0.72 - offset]], width: width)
    }
    fill(BLUE, box(-0.9, -0.1, 0.9, 0.35))
    fill(SKY, box(-0.9, -0.16, 0.9, -0.115))
    fill(RED, box(-0.9, -0.21, 0.9, -0.175))
    write("LANCIA", at: [0, 0.06], size: 0.2, color: "#fff", font: .helveticaBold)
    fill("#f6f6f6", box(-0.24, -0.86, 0.24, -0.34))
    write("4", at: [0, -0.6], size: 0.4, color: BLACK, font: .helveticaBold, angle: .pi)
    fill(BLUE, box(-0.9, -1.4, 0.9, -1.035))
    fill(BLUE, box(-0.62, -1.76, 0.62, -1.4))
    write("KORSVIK", at: [0, -1.27], size: 0.12, color: "#fff", font: .avenirCondensedHeavyItalic, angle: .pi)
  }

  func paintTopDetails() {
    for x in [-0.61, 0.61] { line(SEAM, [[x, 0.86], [x * 1.11, 1.8]], width: 0.005) }
    for z in stride(from: 1.42, to: 1.56, by: 0.021) { line("rgba(14,16,20,0.9)", [[-0.31, z], [0.31, z]], width: 0.008) }
    for z in stride(from: 0.915, to: 0.99, by: 0.021) { line("rgba(14,16,20,0.9)", [[-0.36, z], [0.36, z]], width: 0.008) }
    fill(BLACK, box(-0.75, 0.7, 0.75, 0.872))
  }

  func paintFront() {
    fill(WHITE, box(-0.9, 0.05, 0.9, 1.5))
    fill(BLUE, box(-0.9, 0.05, 0.9, 0.3))
  }

  func paintFrontDetails(_ look: LiveryLook) {
    fill("#25272b", box(-0.9, 0.434, 0.9, 0.53))
    fill(BLACK, box(-0.735, 0.565, 0.735, 0.763))
    cut(box(-0.725, 0.585, 0.725, 0.757))
    for x in stride(from: -0.345, to: 0.4, by: 0.138) { cut(box(x - 0.058, 0.445, x + 0.058, 0.52)) }
    for y in [0.32, 0.346, 0.372] { cut(box(-0.38, y, 0.38, y + 0.017)) }
    write("KORSVIK", at: [0, 0.548], size: 0.026, color: look.line, font: .helveticaBold)
    fill(BLACK, grow(WINDSCREEN, 0.022))
    cut(WINDSCREEN)
    fill(look.banner.ground, [[-0.582, 1.225], [0.582, 1.225], [0.56, 1.292], [-0.56, 1.292]])
    write("POWERSTAGE", at: [0, 1.257], size: 0.06, color: look.banner.ink, font: .helveticaBold)
    paintBadges()
  }

  func paintBadges() {
    fill(BLACK, box(-0.89, 0.772, 0.7, 0.888))
    let shield = DELTA_BADGES[0].art
    fill("#c5c9ce", smoothOutline([[0, -0.048], [0.043, 0.0], [0.045, 0.036], [0, 0.048], [-0.045, 0.036], [-0.043, 0.0]], 6).map { shield + $0 })
    fill(BLUE, smoothOutline([[0, -0.043], [0.038, 0.0], [0.04, 0.032], [0, 0.043], [-0.04, 0.032], [-0.038, 0.0]], 6).map { shield + $0 })
    fill("#f0f1f2", circle(shield + [0, 0.004], 0.031))
    fill(BLUE, circle(shield + [0, 0.004], 0.024))
    fill("#f0f1f2", box(shield.x - 0.003, shield.y - 0.02, shield.x + 0.003, shield.y + 0.028))
    fill(BLUE, box(shield.x - 0.026, shield.y - 0.006, shield.x + 0.026, shield.y + 0.014))
    write("LANCIA", at: shield + [0, 0.004], size: 0.014, color: "#fff", font: .helveticaBold)

    let texts = [("HF", 0.07, "#f2c21a", RED), ("integrale", 0.03, "#12304f", "#ff705c"), ("LANCIA", 0.05, "#12304f", "#ff705c"), ("DELTA HF integrale 16v", 0.045, "#12304f", "#ff705c")]
    for (badge, (text, size, ground, ink)) in zip(DELTA_BADGES.dropFirst(), texts) {
      let (half, art) = (badge.size / 2, badge.art)
      fill("#c5c9ce", box(art.x - half.x, art.y - half.y, art.x + half.x, art.y + half.y))
      fill(ground, box(art.x - half.x + 0.005, art.y - half.y + 0.005, art.x + half.x - 0.005, art.y + half.y - 0.005))
      write(text, at: art + (text == "integrale" ? [0, 0.018] : [0, 0]), size: size, color: ink, font: text == "HF" ? .avenirCondensedHeavyItalic : .helveticaBold)
    }
    write("HF 16v", at: DELTA_BADGES[2].art + [0, -0.018], size: 0.04, color: "#ff705c", font: .helveticaBold)
  }

  func paintRear() {
    fill(WHITE, box(-0.9, 0.05, 0.9, 1.5))
    fill(BLUE, box(-0.9, 0.05, 0.9, 0.475))
  }

  func paintRearDetails(_ look: LiveryLook) {
    fill(BLACK, box(-0.9, 0.488, 0.9, 0.6))
    fill(BLACK, box(-0.605, 0.645, 0.605, 0.735))
    fill("#0b0c0e", box(-0.31, 0.72, 0.31, 0.875))
    fill("#f1f1f1", box(-0.255, 0.742, 0.255, 0.85))
    write("PWR 004", at: [0, 0.796], size: 0.082, color: BLACK, font: .helveticaBold)
    fill("#c9c6b4", box(-0.3, 0.735, -0.272, 0.862))
    fill("#c9c6b4", box(0.272, 0.735, 0.3, 0.862))
    line(SEAM, [[-0.7, 0.945], [0.7, 0.945]], width: 0.005)
    fill(BLACK, grow(HATCH_WINDOW, 0.022))
    cut(HATCH_WINDOW)
    write("OLIO VERDANI", at: [0, 0.41], size: 0.055, color: look.ink)
  }
}

func paintDeltaLivery(_ livery: Int) -> Texture {
  let look = DELTA_LOOKS[livery]
  return DELTA_SHEET.paint { brush in
    brush.paintDeltaDesign(livery)
    switch brush.view {
    case .left, .right:
      if livery == 0 { brush.paintFlank() }
      brush.paintFlankDetails()
    case .front:
      if livery == 0 { brush.paintFront() }
      brush.paintFrontDetails(look)
    case .rear:
      if livery == 0 { brush.paintRear() }
      brush.paintRearDetails(look)
    case .top:
      if livery == 0 { brush.paintTop() }
      brush.paintTopDetails()
    }
  }
}
