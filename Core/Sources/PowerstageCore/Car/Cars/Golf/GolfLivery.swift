import Foundation

private let WHITE = "#e6e7e8"
private let RED = "#cf1020"
private let BLUE = "#1b4a9c"
private let SKY = "#3f9bd8"
private let BLACK = "#101114"
private let SEAM = "rgba(16,18,22,0.75)"
private let DOOR_WINDOW: Outline = [[0.655, 0.965], [0.19, 1.31], [0.12, 1.325], [-0.4, 1.33], [-0.4, 0.965]]
private let REAR_WINDOW: Outline = [[-0.475, 0.965], [-0.475, 1.33], [-0.98, 1.32], [-1.03, 1.295], [-1.15, 1.01], [-1.13, 0.965]]
private let WINDSCREEN: Outline = [[-0.655, 0.965], [0.655, 0.965], [0.57, 1.325], [-0.57, 1.325]]
private let HATCH_WINDOW: Outline = [[-0.6, 0.97], [0.6, 0.97], [0.54, 1.29], [-0.54, 1.29]]

let GOLF_SIDE_WINDOWS = [DOOR_WINDOW, REAR_WINDOW]

let GOLF_LOOKS = [
  LiveryLook(rim: 0xd4d6d8, trim: 0xb80f1a, body: WHITE, line: RED, ink: BLACK, banner: (BLACK, "#fff")),
  LiveryLook(rim: 0x1b1c1f, trim: 0xf0b90a, body: "#16171a", line: "#f7c00c", ink: "#f7c00c", banner: (BLACK, "#f7c00c")),
  LiveryLook(rim: 0xe6e7e8, trim: 0xe6e7e8, body: "#c4101c", line: "#eceef0", ink: "#eceef0", banner: (BLACK, "#fff")),
  LiveryLook(rim: 0xc9973a, trim: 0xb8892f, body: "#0b0c0f", line: "#d0a044", ink: "#d0a044", banner: (BLACK, "#d0a044")),
]

private extension LiveryBrush {
  func paintFlank() {
    fill(WHITE, box(-2, 0.1, 2.1, 1.45))
    fill(BLUE, [[2.1, 0.1], [0.86, 0.1], [0.05, 0.56], [-1.15, 1.45], [-0.75, 1.45], [0.35, 0.62], [2.1, 0.62]])
    fill(SKY, [[0.8, 0.1], [0.66, 0.1], [-0.12, 0.56], [-1.32, 1.45], [-1.2, 1.45], [0, 0.56]])
    fill(RED, [[0.6, 0.1], [0.34, 0.1], [-0.36, 0.56], [-1.56, 1.45], [-1.38, 1.45], [-0.18, 0.56]])
    if view == .right {
      // The bonnet stripes run on over the wing.
      for (color, from, to) in [(BLUE, 1.41, 2.6), (SKY, 1.264, 1.364), (RED, 1.014, 1.194)] {
        fill(color, [[from + 0.09, 1], [to + 0.09, 1], [to - 0.15, 0.62], [from - 0.15, 0.62]])
      }
    }
    fill(BLACK, box(-2, 0.1, 2.1, 0.255))

    fill("#f4f4f4", box(0.02, 0.6, 0.56, 0.88))
    fill(RED, box(0.02, 0.83, 0.56, 0.88))
    write("POWERSTAGE", at: [0.29, 0.854], size: 0.04, color: "#fff", font: .helveticaBold)
    write("16", at: [0.29, 0.712], size: 0.21, color: BLACK, font: .helveticaBold)
    write("GTI 16V", at: [-1.62, 0.83], size: 0.055, color: BLACK)
  }

  func paintFlankDetails(_ look: LiveryLook) {
    for pane in GOLF_SIDE_WINDOWS {
      fill(BLACK, grow(pane, 0.018))
      cut(pane)
    }
    line(SEAM, [[0.72, 0.94], [0.72, 0.28], [-0.43, 0.28], [-0.43, 1.35]], width: 0.006)
    line(SEAM, [[0.86, 0.93], [0.88, 0.7], [0.88, 0.26]], width: 0.004)
    line(SEAM, [[-1.58, 0.94], [-1.72, 0.92], [-1.72, 0.55]], width: 0.004)
    line(BLACK, [[-1.5, 1.338], [-1.3, 1.352], [-0.3, 1.367], [0.24, 1.357], [0.79, 0.945]], width: 0.011)
    fill(BLACK, box(-0.38, 0.845, -0.23, 0.885))
    fill(BLACK, box(-0.86, 0.475, 0.86, 0.515))
    fill(look.line, box(-0.86, 0.488, 0.86, 0.496))
    for (z, y, radius) in GOLF_ARCHES {
      fill(BLACK, circle([z, y], radius + 0.05))
      cut(circle([z, y], radius - 0.006))
      cut(box(z - radius + 0.006, 0.1, z + radius - 0.006, y))
    }
  }

  func paintTop() {
    fill(WHITE, box(-0.9, -2, 0.9, 2.1))
    fill(BLUE, [[-0.9, 2.1], [-0.9, 1.35], [0.1, 1.98], [0.1, 2.1]])
    fill(SKY, [[-0.9, 1.3], [-0.9, 1.2], [0.28, 1.95], [0.28, 2.1], [0.16, 2.1], [0.16, 1.97]])
    fill(RED, [[-0.9, 1.13], [-0.9, 0.95], [0.5, 1.84], [0.5, 2.1], [0.34, 2.1], [0.34, 1.92]])
    paintTopSeams()
    write("GTI", at: [0.3, 1.25], size: 0.24, color: BLACK)
    fill("#f4f4f4", box(-0.24, -0.95, 0.24, -0.45))
    write("16", at: [0, -0.7], size: 0.36, color: BLACK, font: .helveticaBold)
    fill(BLUE, [[0.9, 0.35], [0.9, 0.05], [-0.9, -0.35], [-0.9, -0.05]])
    fill(RED, [[0.9, -0.0], [0.9, -0.12], [-0.9, -0.52], [-0.9, -0.4]])
  }

  func paintTopSeams() {
    line(SEAM, [[-0.71, 1.93], [-0.745, 0.88], [0.745, 0.88], [0.71, 1.93]], width: 0.006)
    line(SEAM, [[-0.56, -1.44], [0.56, -1.44]], width: 0.006)
  }

  func paintFront() {
    fill(WHITE, box(-0.9, 0.1, 0.9, 1.45))
    fill(BLUE, box(-0.9, 0.1, 0.9, 0.42))
  }

  func paintFrontDetails(_ look: LiveryLook) {
    fill(BLACK, box(-0.745, 0.565, 0.745, 0.768))
    line(look.line, box(-0.74, 0.57, 0.74, 0.763) + [[-0.74, 0.57]], width: 0.009)
    fill("#050506", [[-0.52, 0.27], [0.52, 0.27], [0.52, 0.36], [-0.52, 0.36]])
    for y in [0.3, 0.33] { line("#33363a", [[-0.52, y], [0.52, y]], width: 0.005) }
    fill(BLACK, grow(WINDSCREEN, 0.022))
    cut(WINDSCREEN)
    write("POWERSTAGE", at: [0, 1.29], size: 0.055, color: look.banner.ink, font: .helveticaBold)
  }

  func paintRear() {
    fill(WHITE, box(-0.9, 0.1, 0.9, 1.45))
    fill(BLUE, box(-0.9, 0.1, 0.9, 0.42))
  }

  func paintRearDetails(_ look: LiveryLook) {
    line(SEAM, [[-0.66, 0.96], [-0.7, 0.8], [-0.5, 0.78], [-0.5, 0.575], [0.5, 0.575], [0.5, 0.78], [0.7, 0.8], [0.66, 0.96]], width: 0.006)
    fill("#0b0c0e", box(-0.27, 0.6, 0.27, 0.72))
    fill("#f1f1f1", box(-0.255, 0.612, 0.255, 0.708))
    write("PWR 016", at: [0, 0.66], size: 0.075, color: BLACK, font: .helveticaBold)
    write("Golf", at: [0.52, 0.845], size: 0.06, color: look.ink)
    write("GTI 16V", at: [-0.5, 0.845], size: 0.055, color: look.line)
    fill(BLACK, grow(HATCH_WINDOW, 0.022))
    cut(HATCH_WINDOW)
  }
}

func paintGolfLivery(_ livery: Int) -> Texture {
  let look = GOLF_LOOKS[livery]
  return GOLF_SHEET.paint { brush in
    brush.paintGolfDesign(livery)
    switch brush.view {
    case .left, .right:
      if livery == 0 { brush.paintFlank() }
      brush.paintFlankDetails(look)
    case .front:
      if livery == 0 { brush.paintFront() }
      brush.paintFrontDetails(look)
    case .rear:
      if livery == 0 { brush.paintRear() }
      brush.paintRearDetails(look)
    case .top: livery == 0 ? brush.paintTop() : brush.paintTopSeams()
    }
  }
}
