import Foundation

private let WHITE = "#e8e9ea"
private let NAVY = "#10264f"
private let BLUE = "#0d5cab"
private let YELLOW = "#f7bd0a"
private let BLACK = "#101114"
private let SEAM = "rgba(16,18,22,0.75)"
private let DOOR_WINDOW: Outline = [[0.655, 0.965], [0.4, 1.31], [0.36, 1.327], [-0.41, 1.337], [-0.41, 0.965]]
private let REAR_WINDOW: Outline = [[-0.475, 0.965], [-0.475, 1.337], [-1.02, 1.325], [-1.08, 1.3], [-1.38, 0.99], [-1.37, 0.965]]
private let WINDSCREEN: Outline = [[-0.67, 0.965], [0.67, 0.965], [0.585, 1.33], [-0.585, 1.33]]
private let BACKLIGHT: Outline = [[-0.655, 0.96], [0.655, 0.96], [0.57, 1.315], [-0.57, 1.315]]

let VOLVO_LOOKS = [
  LiveryLook(rim: 0xc9a046, trim: 0xf2b90c, body: NAVY, line: YELLOW, ink: "#dfe2e5", banner: (NAVY, YELLOW)),
  LiveryLook(rim: 0xd9d6c8, trim: 0xe9dfc2, body: "#0f4329", line: "#d8a23a", ink: "#efe6cc", banner: ("#0f4329", "#efe6cc")),
  LiveryLook(rim: 0xe8eaec, trim: 0xe85f45, body: "#152c57", line: "#f06a4e", ink: "#8fdcc2", banner: ("#152c57", "#8fdcc2")),
  LiveryLook(rim: 0x24272b, body: "#dfe4e8", line: "#e85c0c", ink: "#e85c0c", banner: ("#1f262d", "#eef1f3")),
]

private extension LiveryBrush {
  func paintFlank() {
    fill(WHITE, box(-2.6, 0.1, 2.3, 1.46))
    fill(NAVY, box(-2.6, 0.1, 2.3, 0.5))
    fill(YELLOW, box(-2.6, 0.5, 2.3, 0.53))
    fill(NAVY, [[-0.62, 0.4], [-1.6, 1.46], [-3, 1.46], [-3, 0.4]])
    fill(BLUE, [[-0.38, 0.5], [-0.58, 0.5], [-1.5, 1.46], [-1.3, 1.46]])
    fill(YELLOW, [[-0.58, 0.5], [-0.66, 0.5], [-1.58, 1.46], [-1.5, 1.46]])
    fill("#f6f6f6", box(0.1, 0.315, 0.6, 0.752))
    fill(YELLOW, box(0.1, 0.69, 0.6, 0.752))
    write("POWERSTAGE", at: [0.35, 0.72], size: 0.055, color: NAVY, font: .helveticaBold)
    write("24", at: [0.35, 0.495], size: 0.37, color: BLACK, font: .helveticaBold)
    write("ÄLGKRAFT", at: [-0.16, 0.65], size: 0.085, color: BLUE)
    write("FROSTVIK", at: [-0.16, 0.41], size: 0.07, color: WHITE, font: .helveticaBold)
    write("VOLVO", at: [-2.02, 0.68], size: 0.105, color: WHITE, font: .helveticaBold)
  }

  func paintFlankDetails() {
    for pane in [DOOR_WINDOW, REAR_WINDOW] {
      fill(BLACK, grow(pane, 0.018))
      cut(pane)
    }
    fill(BLACK, box(-2.6, 0.1, 2.3, 0.25))
    fill(BLACK, box(1.99, 0.552, 2.3, 0.764))
    line(SEAM, [[0.7, 0.93], [0.7, 0.28], [-0.45, 0.28], [-0.45, 1.36]], width: 0.006)
    fill(BLACK, box(-0.42, 0.832, -0.28, 0.872))
    fill(BLACK, circle([-0.35, 0.8], 0.007))
    for (z, y, radius) in VOLVO_ARCHES {
      cut(circle([z, y], radius - 0.006))
      cut(box(z - radius + 0.006, 0.1, z + radius - 0.006, y))
    }
  }

  func paintTop() {
    fill(WHITE, box(-0.9, -2.6, 0.9, 2.3))
    fill(NAVY, box(-0.9, -2.6, 0.9, -1.45))
    for side in [1.0, -1.0] {
      fill(BLUE, [[side * 0.66, -0.79], [side * 0.9, -0.79], [side * 0.9, -0.99], [side * 0.66, -0.99]])
      fill(YELLOW, [[side * 0.66, -0.99], [side * 0.9, -0.99], [side * 0.9, -1.07], [side * 0.66, -1.07]])
      fill(NAVY, [[side * 0.66, -1.11], [side * 0.9, -1.11], [side * 0.9, -1.5], [side * 0.66, -1.5]])
    }
    paintBonnetSeam()
    fill(NAVY, [[-0.3, 2.2], [-0.3, 0.8], [0.02, 0.8], [0.02, 2.2]])
    fill(BLUE, [[0.02, 2.2], [0.02, 0.8], [0.13, 0.8], [0.13, 2.2]])
    fill(YELLOW, [[0.13, 2.2], [0.13, 0.8], [0.19, 0.8], [0.19, 2.2]])
    fill("#f6f6f6", box(-0.28, -0.75, 0.28, -0.2))
    write("24", at: [0, -0.475], size: 0.42, color: BLACK, font: .helveticaBold, angle: .pi)
  }

  func paintBonnetSeam() { line(SEAM, [[-0.75, 2.08], [-0.76, 0.86], [0.76, 0.86], [0.75, 2.08]], width: 0.006) }

  func paintTopDetails() {
    for side in SIDES { fill(BLACK, box(side * 0.66, -1.5, side * 0.752, 0.75)) }
    for x in stride(from: -0.4, to: 0.41, by: 0.022) { line(BLACK, [[x, 0.9], [x, 0.95]], width: 0.01) }
    for x in [-0.55, 0.55] {
      line("#8d9298", [[x - 0.03, 1.86], [x + 0.03, 1.86]], width: 0.012)
      fill(BLACK, circle([x, 1.86], 0.012))
    }
    line(SEAM, [[-0.74, -2.44], [-0.74, -1.74], [0.74, -1.74], [0.74, -2.44]], width: 0.006)
  }

  func paintFront() {
    fill(WHITE, box(-0.9, 0.1, 0.9, 1.46))
    fill(NAVY, box(-0.9, 0.1, 0.9, 0.5))
  }

  func paintFrontDetails(_ look: LiveryLook) {
    fill(BLACK, box(-0.9, 0.552, 0.9, 0.764))
    fill("#040405", box(-0.304, 0.568, 0.304, 0.758))
    line("#a9aeb4", box(-0.304, 0.569, 0.304, 0.757) + [[-0.304, 0.569]], width: 0.006)
    fill("#050506", box(-0.5, 0.28, 0.5, 0.38))
    for y in [0.313, 0.346] { line("#33363a", [[-0.5, y], [0.5, y]], width: 0.005) }
    fill(BLACK, grow(WINDSCREEN, 0.02))
    cut(WINDSCREEN)
    fill(look.banner.ground, [[-0.6, 1.262], [0.6, 1.262], [0.583, 1.336], [-0.583, 1.336]])
    write("POWERSTAGE", at: [0, 1.297], size: 0.062, color: look.banner.ink, font: .helveticaBold)
  }

  func paintRear() {
    fill(NAVY, box(-0.9, 0.1, 0.9, 1.46))
  }

  func paintRearDetails(_ look: LiveryLook) {
    fill(BLACK, box(-0.9, 0.568, 0.9, 0.776))
    fill(look.body, box(-0.33, 0.568, 0.33, 0.776))
    line(SEAM, [[-0.9, 0.782], [0.9, 0.782]], width: 0.005)
    fill("#0b0c0e", box(-0.27, 0.605, 0.27, 0.725))
    fill("#f1f1f1", box(-0.258, 0.615, 0.258, 0.715))
    write("PWR 240", at: [0, 0.664], size: 0.082, color: BLACK, font: .helveticaBold)
    write("VOLVO", at: [0.55, 0.818], size: 0.05, color: look.ink, font: .helveticaBold)
    write("240 TURBO", at: [-0.53, 0.818], size: 0.045, color: look.ink)
    fill(BLACK, grow(BACKLIGHT, 0.02))
    cut(BACKLIGHT)
  }
}

func paintVolvoLivery(_ livery: Int) -> Texture {
  let look = VOLVO_LOOKS[livery]
  return VOLVO_SHEET.paint { brush in
    brush.paintVolvoDesign(livery)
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
      livery == 0 ? brush.paintTop() : brush.paintBonnetSeam()
      brush.paintTopDetails()
    }
  }
}
