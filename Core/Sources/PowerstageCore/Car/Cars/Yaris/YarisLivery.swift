import CoreGraphics
import Foundation

private let WHITE = "#dfe1e4"
private let RED = "#c8060c"
private let BLACK = "#0c0d10"

let YARIS_SHEET = LiverySheet(front: 2.45, rear: -1.75, halfWidth: 0.95, bottom: -0.05, top: -0.05 + 632.0 / 480)

let YARIS_ARCHES = [
  (z: 1.563, y: 0.17, radius: 0.405),
  (z: -0.982, y: 0.17, radius: 0.405),
]

private let FRONT_WINDOW: Outline = [[1.0, 0.765], [0.86, 0.85], [0.7, 0.945], [0.5, 1.04], [0.28, 1.1], [0, 1.125], [-0.02, 1.0], [-0.03, 0.825], [0.5, 0.785]]
private let REAR_WINDOW: Outline = [[-0.09, 1.12], [-0.32, 1.105], [-0.5, 1.06], [-0.62, 0.98], [-0.6, 0.92], [-0.48, 0.875], [-0.12, 0.83]]

private let LOWER_GRILLE: Outline = [[-0.53, 0.275], [0.53, 0.275], [0.525, 0.2], [0.49, 0.15], [0.36, 0.11], [0.29, 0.03], [-0.29, 0.03], [-0.36, 0.11], [-0.49, 0.15], [-0.525, 0.2]]
private let UPPER_SLOT: Outline = [[0.09, 0.478], [0.3, 0.478], [0.4, 0.468], [0.36, 0.435], [0.28, 0.428], [0.09, 0.428]]

let YARIS_LOOKS = [
  LiveryLook(rim: 0x17181b, body: WHITE, line: "#e0b400", ink: "#c9ccd1", banner: (BLACK, "#eceef0"), title: "Panasonic"),
  LiveryLook(rim: 0xe9ebed, body: "#0b46d8", line: "#dff21e", ink: "#dff21e", banner: ("#0b46d8", "#dff21e")),
  LiveryLook(rim: 0x17181b, body: "#f2560a", line: "#f2560a", ink: "#f2560a", banner: ("#f2560a", "#0c0d10")),
  LiveryLook(rim: 0x2a2c30, body: "#e9eaeb", line: "#e9eaeb", ink: "#e9eaeb", banner: (BLACK, "#e9eaeb")),
]

private extension LiveryBrush {
  func paintFlank(isLeft: Bool) {
    let tail = isLeft ? RED : BLACK
    fill(WHITE, box(-1.75, -0.05, 2.45, 1.3))
    if isLeft { fill(BLACK, [[2.02, -0.05], [1.95, 0.5], [1.75, 0.64], [1.02, 0.69], [1.02, 0.76], [2.45, 0.76], [2.45, -0.05]]) }
    if !isLeft { fill(RED, [[1.93, -0.05], [1.85, 0.42], [1.95, 0.6], [2.45, 0.6], [2.45, -0.05]]) }
    fill(isLeft ? RED : BLACK, [[0.05, 1.12], [0.05, 1.3], [-1.75, 1.3], [-1.75, 0.95], [-0.95, 0.88], [-0.55, 0.9]])
    fill(RED, [[0.55, 0.77], [-0.12, 0.815], [-0.2, 0.75], [0.48, 0.7]])
    fill(tail, [[-1.27, -0.05], [-1.27, 0.5], [-1.18, 0.6], [-1.24, 0.78], [-1.75, 0.8], [-1.75, -0.05]])
    fill(BLACK, [[1.12, -0.05], [1.12, 0.2], [0.72, 0.235], [0.05, 0.27], [0.2, -0.05]])
    fill(RED, [[0.8, 0.235], [0.76, 0.265], [-0.1, 0.315], [0.1, -0.05], [0.3, -0.05], [0.13, 0.255]])
    fill(RED, [[-0.3, 0.34], [-0.62, 0.37], [-0.62, 0.17]])

    write("DENSO", at: [0.13, 0.555], size: 0.15, color: RED)
    write("TOYOTA GAZOO Racing", at: [0.27, 0.37], size: 0.05, color: "#15161a")
    fill("#101114", box(0.52, 0.47, 1.0, 0.66))
    fill(RED, box(0.52, 0.52, 0.66, 0.66))
    write("ARCTIC", at: [0.83, 0.61], size: 0.075, color: "#fff", font: .helveticaBold)
    write("POWERSTAGE", at: [0.83, 0.545], size: 0.04, color: "#fff", font: .helveticaBold)
    write("69", at: [0.59, 0.59], size: 0.1, color: "#fff", font: .helveticaBold)
    write("Mobil 1", at: [-1.02, 0.65], size: 0.055, color: isLeft ? "#15161a" : "#fff", font: .helveticaBold)
  }

  func paintFlankDetails() {
    fill(BLACK, [[1.35, 0.72], [0.9, 0.76], [0.22, 1.08], [0.22, 1.3], [1.35, 1.3]])
    fill(BLACK, box(1.12, -0.05, -0.6, 0.035))
    fill(BLACK, box(-0.11, 0.82, 0, 1.14))
    for pane in [FRONT_WINDOW, REAR_WINDOW] {
      fill(BLACK, grow(pane, 0.03))
      cut(pane)
    }
    fill("#17191d", [[-0.2, 0.68], [-0.36, 0.8], [-0.62, 0.79], [-0.6, 0.71]])
    fill("#050506", [[-0.34, 0.52], [-0.38, 0.58], [-0.55, 0.57], [-0.52, 0.51]])
    fill("#050506", [[-0.02, 0.695], [0.16, 0.695], [0.18, 0.73], [0, 0.735]])

    line("rgba(20,22,26,0.7)", [[1.08, 0.74], [1.12, 0.4], [1.08, 0.08], [0.0, 0.06], [-0.13, 0.3], [-0.12, 0.6], [-0.04, 0.81]], width: 2.5 / sheet.scale)
    fill(BLACK, [[-1.0, 0.785], [-1.2, 0.8], [-1.45, 0.84], [-1.45, 0.69], [-1.33, 0.72], [-1.2, 0.77]])
    cut(box(-1.75, -0.05, -1.2, 0.185))
    for (z, y, radius) in YARIS_ARCHES {
      fill(BLACK, circle([z, y], radius + 0.018))
      cut(circle([z, y], radius))
      cut(box(z - radius, -0.05, z + radius, y))
    }
  }

  func paintTop() {
    fill(WHITE, box(-0.95, -1.75, 0.95, 2.45))
    fill(BLACK, [[0.95, 2.45], [0.95, 1.0], [0.68, 1.0], [0.64, 1.5], [0.5, 1.95], [0.36, 2.45]])
    fill(RED, [[-0.95, 2.45], [-0.95, 1.95], [-0.5, 1.95], [-0.36, 1.87], [0.3, 1.87], [0.3, 2.15], [0.12, 2.45]])
    fill(RED, box(-0.3, 1.5, 0.3, 1.7))
    write("POWERSTAGE", at: [0, 1.6], size: 0.08, color: "#fff", font: .helveticaBold)
    write("DENSO", at: [0, 1.775], size: 0.14, color: RED)
    paintScreen()
    fill(RED, [[-0.62, 0.66], [-0.62, 0.22], [0.3, 0.22], [0.3, 0.66]])
    fill(RED, [[0.42, 0.1], [0.7, 0.1], [0.7, -1.1], [0.42, -1.1]])
    fill(BLACK, [[-0.7, 0.1], [-0.56, 0.1], [-0.56, -1.1], [-0.7, -1.1]])
    fill("#f4f4f4", box(-0.2, -0.38, 0.2, 0.05))
    write("69", at: [0, -0.16], size: 0.32, color: "#111", font: .helveticaBold)
  }

  func paintScreen() {
    let screen: Outline = [[-0.7, 1.08], [-0.55, 1.33], [-0.3, 1.46], [0, 1.5], [0.3, 1.46], [0.55, 1.33], [0.7, 1.08], [0.535, 0.74], [0.3, 0.71], [0, 0.7], [-0.3, 0.71], [-0.535, 0.74]]
    fill(BLACK, grow(screen, 0.07))
    cut(screen)
  }

  func paintTopDetails() {
    let hatch: Outline = [[-0.5, -0.93], [0.5, -0.93], [0.56, -1.33], [-0.56, -1.33]]
    fill(BLACK, box(-0.95, -1.75, 0.95, -0.9))
    cut(hatch)
    for side in [1.0, -1.0] {
      let vent: Outline = [[0.36, 1.53], [0.6, 1.36], [0.6, 1.58], [0.46, 1.7]]
      let placed = side > 0 ? vent : mirror(vent)
      fill("#08090a", placed)
      for slat in 0..<4 {
        let up = 1.47 + Double(slat) * 0.05
        fill("#2b2e33", box(side * 0.44, up, side * 0.58, up + 0.01))
      }
    }
  }

  func paintFront() {
    fill(WHITE, box(-0.95, -0.05, 0.95, 1.2))
    fill(BLACK, [[0.6, -0.05], [0.6, 0.24], [0.56, 0.4], [0.4, 0.47], [0.36, 1.2], [0.95, 1.2], [0.95, -0.05]])
    fill(RED, [[-0.95, -0.05], [-0.95, 0.36], [-0.7, 0.38], [-0.4, 0.45], [-0.3, 0.5], [-0.3, 0.67], [0.3, 0.67], [0.2, 0.42], [0.1, 0.27], [0.1, -0.05]])
    for x in [-0.345, 0.345] {
      fill("#0c4a9a", box(x - 0.15, 0.3, x + 0.15, 0.366))
      write("CCI", at: [x, 0.333], size: 0.055, color: "#fff", font: .helveticaBold)
    }
    for side in SIDES {
      fill("#e8b800", [[side * 0.61, 0.325], [side * 0.8, 0.345], [side * 0.8, 0.395], [side * 0.61, 0.375]])
      write("PIRELLI", at: [side * 0.705, 0.36], size: 0.038, color: RED, font: .helveticaBold, angle: side * -0.1)
      write("OMP", at: [side * 0.72, 0.24], size: 0.05, color: "#e6e8ea", font: .helveticaBold)
    }
  }

  func paintFrontDetails() {
    fill(BLACK, [[-0.53, 0.29], [-0.56, 0.02], [-0.28, 0.0], [0.28, 0.0], [0.56, 0.02], [0.53, 0.29]])
    cut(LOWER_GRILLE)
    for side in [1.0, -1.0] {
      let slot = side > 0 ? UPPER_SLOT : mirror(UPPER_SLOT)
      fill(BLACK, slot)
      fill("#c9ced4", [[side * 0.09, 0.482], [side * 0.3, 0.482], [side * 0.4, 0.472], [side * 0.3, 0.466], [side * 0.09, 0.468]])
      fill("#050607", [[side * 0.4, 0.46], [side * 0.52, 0.53], [side * 0.76, 0.625], [side * 0.755, 0.56], [side * 0.72, 0.48], [side * 0.55, 0.42]])
      fill("#050607", [[side * 0.575, 0.27], [side * 0.65, 0.275], [side * 0.62, 0.215], [side * 0.575, 0.195]])
    }
  }

  func paintRear() {
    fill(BLACK, box(-0.95, -0.05, 0.95, 1.2))
    fill(RED, [[0.95, -0.05], [0.95, 0.8], [0.4, 0.78], [0.4, 0.42], [0.52, 0.42], [0.52, -0.05]])
    fill(WHITE, [[-0.4, 0.735], [-0.52, 0.665], [-0.55, 0.62], [-0.52, 0.42], [0.42, 0.42], [0.36, 0.7], [0.28, 0.735]])
    fill(WHITE, [[0.52, 0.32], [0.72, 0.2], [0.52, 0.2]])
    fill(WHITE, box(-0.6, 0.2, -0.575, 0.47))
    write("69", at: [0, 0.64], size: 0.12, color: "#111", font: .helveticaBold)
    write("TOYOTA GAZOO Racing", at: [-0.06, 0.535], size: 0.05, color: "#15161a")
    for side in SIDES {
      fill("#e8b800", box(side * 0.68, 0.36, side * 0.84, 0.41))
      write("PIRELLI", at: [side * 0.76, 0.385], size: 0.032, color: RED, font: .helveticaBold)
    }
  }

  func paintRearDetails(_ look: LiveryLook) {
    fill(BLACK, [[-0.72, 0.77], [-0.52, 0.665], [-0.4, 0.745], [0.28, 0.745], [0.4, 0.71], [0.52, 0.665], [0.72, 0.77], [0.6, 0.96], [-0.6, 0.96]])
    fill(BLACK, box(-0.95, -0.05, 0.95, 0.2))
    let opening: Outline = [[-0.56, 0.425], [0.56, 0.425], [0.54, 0.29], [0.48, 0.235], [-0.48, 0.235], [-0.54, 0.29]]
    fill(BLACK, grow(opening, 0.012))
    cut(opening)
    write("GR YARIS", at: [-0.4, 0.8], size: 0.034, color: look.ink)
    for side in SIDES {
      fill(BLACK, [[side * 0.5, 0.87], [side * 0.8, 0.86], [side * 0.8, 0.7], [side * 0.66, 0.67], [side * 0.5, 0.665]])
      cut([[side * 0.6, -0.05], [side * 0.6, 0.185], [side * 0.95, 0.185], [side * 0.95, -0.05]])
    }
  }
}

func paintYarisLivery(_ livery: Int) -> Texture {
  let look = YARIS_LOOKS[livery]
  return YARIS_SHEET.paint { brush in
    brush.paintYarisDesign(livery)
    switch brush.view {
    case .left, .right:
      if livery == 0 { brush.paintFlank(isLeft: brush.view == .left) }
      brush.paintFlankDetails()
    case .front:
      if livery == 0 { brush.paintFront() }
      brush.paintFrontDetails()
    case .rear:
      if livery == 0 { brush.paintRear() }
      brush.paintRearDetails(look)
    case .top:
      livery == 0 ? brush.paintTop() : brush.paintScreen()
      brush.paintTopDetails()
    }
  }
}
