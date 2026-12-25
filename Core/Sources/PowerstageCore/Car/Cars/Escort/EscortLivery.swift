import Foundation

private let WHITE = "#e8e8e6"
private let BLUE = "#143a86"
private let RED = "#cc1420"
private let BLACK = "#0e0f12"
private let SEAM = "rgba(16,18,22,0.75)"
private let VENT_WINDOW: Outline = [[0.392, 0.938], [0.148, 0.938], [0.143, 1.232]]
private let DOOR_WINDOW: Outline = [[0.12, 0.938], [0.111, 1.266], [0.07, 1.281], [-0.524, 1.29], [-0.545, 0.938]]
private let REAR_WINDOW: Outline = [[-0.608, 0.938], [-0.588, 1.288], [-0.88, 1.275], [-0.97, 1.248], [-1.4, 0.958], [-1.385, 0.938]]
private let WINDSCREEN: Outline = [[-0.622, 0.94], [0.622, 0.94], [0.502, 1.3], [-0.502, 1.3]]
private let BACK_WINDOW: Outline = [[-0.58, 0.965], [0.58, 0.965], [0.468, 1.277], [-0.468, 1.277]]

let ESCORT_LOOKS = [
  LiveryLook(rim: 0x9fa4aa, body: WHITE, line: BLUE, ink: BLACK, banner: (BLUE, "#fff")),
  LiveryLook(rim: 0xd9c9a0, body: "#43200f", line: "#43200f", ink: "#43200f", banner: ("#43200f", "#f6e3b6")),
  LiveryLook(rim: 0xe2e3e0, body: "#0c3d2a", line: "#f5c518", ink: "#f5c518", banner: ("#f5c518", "#0c3d2a")),
  LiveryLook(rim: 0xc09238, body: "#b3101a", line: "#eeeae0", ink: "#eeeae0", banner: ("#eeeae0", "#b3101a")),
]

private extension LiveryBrush {
  func paintFlank() {
    fill(WHITE, box(-2.2, 0.2, 1.8, 1.42))
    fill(BLUE, box(-2.2, 0.575, 1.8, 0.74))
    fill(RED, box(-2.2, 0.49, 1.8, 0.56))
    fill(BLACK, box(-2.2, 0.2, 1.8, 0.275))

    fill("#f4f4f2", box(-0.35, 0.36, 0.17, 0.72))
    line(BLACK, box(-0.35, 0.36, 0.17, 0.72) + [[-0.35, 0.36]], width: 0.006)
    fill(BLUE, box(-0.347, 0.655, 0.167, 0.717))
    write("POWERSTAGE", at: [-0.09, 0.686], size: 0.045, color: "#fff", font: .helveticaBold)
    write("8", at: [-0.09, 0.507], size: 0.27, color: BLACK, font: .helveticaBold)
    write("FJELL OIL", at: [0.92, 0.822], size: 0.075, color: BLUE)
    write("BRANTVIK", at: [-1.0, 0.842], size: 0.085, color: BLUE)
    write("RS 1800", at: [-1.84, 0.805], size: 0.06, color: BLACK)
    write("VOLTIX", at: [0.42, 0.655], size: 0.06, color: "#fff")
  }

  func paintFlankDetails() {
    let panes = [VENT_WINDOW, DOOR_WINDOW, REAR_WINDOW]
    fill(BLACK, escortRounded([[0.43, 0.922], [0.14, 1.262], [0.075, 1.297], [-0.54, 1.306], [-0.562, 0.922]], 0.02))
    fill(BLACK, escortRounded([[-0.592, 0.922], [-0.572, 1.304], [-0.88, 1.292], [-0.98, 1.264], [-1.43, 0.96], [-1.41, 0.922]], 0.02))
    for pane in panes { cut(escortRounded(pane, 0.022)) }
    line(SEAM, [[0.6, 0.9], [0.63, 0.75], [0.63, 0.45], [0.59, 0.335], [-0.575, 0.335], [-0.585, 0.75], [-0.578, 0.92]], width: 0.006)
    line(SEAM, [[-0.578, 0.92], [-0.557, 1.31]], width: 0.005)
    line(BLACK, [[-1.5, 0.95], [-1.03, 1.288], [-0.85, 1.313], [-0.5, 1.328], [-0.1, 1.326], [0.13, 1.305], [0.46, 0.925]], width: 0.009)
    line(BLACK, [[1.69, 0.7405], [-2.03, 0.7405]], width: 0.008)
    for axle in [ESCORT_AXLES.front, ESCORT_AXLES.rear] {
      line(SEAM, escortArchEdge(axle, ESCORT_ARCH.radius + 0.1), width: 0.005)
      for (index, place) in escortArchEdge(axle, ESCORT_ARCH.radius + 0.09).enumerated() where index % 5 == 4 { fill("#4a4d52", circle(place, 0.006)) }
      line(BLACK, escortArchEdge(axle, ESCORT_ARCH.radius), width: 0.014)
      let hole = escortArchEdge(axle, ESCORT_ARCH.radius - 0.005)
      cut(hole + [[hole[hole.count - 1].x, 0.2], [hole[0].x, 0.2]])
    }
  }

  func paintTop() {
    fill(WHITE, box(-0.9, -2.2, 0.9, 1.8))
    for side in SIDES {
      fill(BLUE, box(side * 0.3, -2.2, side * 0.47, 1.8))
      fill(RED, box(side * 0.225, -2.2, side * 0.285, 1.8))
    }
    // Stretched along the bonnet, which is always seen at a slant.
    let place = sheet.pixel(.top, Vector3(0, 0, 1.24))
    canvas.save()
    canvas.transform(1, 0, 0, 2.6, place.x, place.y)
    canvas.setFont(.helveticaBold, 0.115 * sheet.scale)
    canvas.fillStyle = Canvas.Style(stringLiteral: BLACK)
    canvas.fillText("VOLTIX", 0, 0)
    canvas.restore()
    fill("#f4f4f2", box(-0.2, -0.62, 0.2, -0.2))
    write("8", at: [0, -0.41], size: 0.36, color: BLACK, font: .helveticaBold)
  }

  func paintTopDetails() {
    for side in SIDES {
      fill(BLACK, box(side * 0.57, -1.5, side * 0.672, 0.5))
      line(SEAM, [[side * 0.675, 1.76], [side * 0.655, 0.66]], width: 0.006)
      line(SEAM, [[side * 0.62, -1.6], [side * 0.65, -2.08]], width: 0.006)
      fill("#25272b", circle([side * 0.55, 1.62], 0.017))
      fill("#a9adb2", circle([side * 0.55, 1.62], 0.009))
    }
    line(SEAM, [[-0.655, 0.66], [0.655, 0.66]], width: 0.006)
    fill(BLACK, box(-0.4, 0.585, 0.4, 0.635))
  }

  func paintPlate(_ color: String) {
    let middle = ESCORT_ART.plate
    fill(color, box(middle.x - 0.27, middle.y - 0.065, middle.x + 0.27, middle.y + 0.065))
    let edge = box(middle.x - 0.255, middle.y - 0.05, middle.x + 0.255, middle.y + 0.05)
    line(BLACK, edge + [edge[0]], width: 0.004)
    write("PWR 008R", at: middle - [0, 0.001], size: 0.092, color: BLACK, font: .helveticaBold)
  }

  func paintFront() {
    fill(WHITE, box(-0.9, 0.2, 0.9, 1.42))
    for side in SIDES {
      fill(BLUE, box(side * 0.698, 0.575, side * 0.9, 0.74))
      fill(RED, box(side * 0.698, 0.49, side * 0.9, 0.56))
    }
    write("FJELL OIL", at: [0, 0.33], size: 0.07, color: BLUE)
    for side in SIDES { write("VOLTIX", at: [side * 0.54, 0.345], size: 0.05, color: RED) }
  }

  func paintFrontDetails(_ look: LiveryLook) {
    fill(BLACK, escortRounded(box(-0.672, 0.562, 0.672, 0.784), 0.03))
    cut(escortRounded(box(-0.666, 0.568, 0.666, 0.768), 0.026))
    fill("#050506", escortRounded(box(-0.36, 0.385, 0.36, 0.445), 0.012))

    let badge = ESCORT_ART.badge
    fill("#dfe3e8", box(badge.x - 0.08, badge.y - 0.04, badge.x + 0.08, badge.y + 0.04))
    fill("#123a92", range(0, .pi * 2, 40).map { badge + [cos($0) * 0.061, sin($0) * 0.0235] })
    write("Ford", at: badge, size: 0.041, color: "#fff")
    paintPlate("#eceeee")

    fill(BLACK, escortRounded(grow(WINDSCREEN, 0.02), 0.03))
    cut(escortRounded(WINDSCREEN, 0.035))
    fill(look.banner.ground, [[-0.522, 1.243], [0.522, 1.243], [0.5, 1.302], [-0.5, 1.302]])
    write("POWERSTAGE", at: [0, 1.271], size: 0.052, color: look.banner.ink, font: .helveticaBold)
  }

  func paintRear() {
    fill(WHITE, box(-0.9, 0.2, 0.9, 1.42))
  }

  func paintRearDetails(_ look: LiveryLook) {
    fill(BLACK, box(-0.77, 0.557, 0.77, 0.695))
    line(SEAM, [[-0.66, 0.9], [-0.655, 0.715], [0.655, 0.715], [0.66, 0.9]], width: 0.006)
    paintPlate("#e8b90c")
    write("ESCORT", at: [0.5, 0.775], size: 0.05, color: look.ink, font: .helveticaBold)
    write("RS 1800", at: [-0.5, 0.775], size: 0.05, color: look.line)
    fill("#2a2c30", circle([0, 0.775], 0.013))
    fill(BLACK, escortRounded(grow(BACK_WINDOW, 0.018), 0.03))
    cut(escortRounded(BACK_WINDOW, 0.03))
  }
}

func paintEscortLivery(_ livery: Int) -> Texture {
  let look = ESCORT_LOOKS[livery]
  return ESCORT_SHEET.paint { brush in
    brush.paintEscortDesign(livery)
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
