import Foundation

private let BLUE = "#1a2180"
private let YELLOW = "#ffd21c"
private let WHITE = "#f2f3f4"
private let BLACK = "#0e0f12"
private let SEAM = "rgba(4,5,16,0.8)"
private let DOOR_WINDOW: Outline = [[0.635, 0.905], [0.41, 1.1], [0.255, 1.225], [0.17, 1.268], [0.06, 1.285], [-0.285, 1.292], [-0.285, 0.93]]
private let REAR_WINDOW: Outline = [[-0.345, 0.932], [-0.345, 1.292], [-0.55, 1.285], [-0.72, 1.262], [-0.86, 1.215], [-1.05, 1.09], [-1.17, 0.99], [-1.18, 0.968], [-1.155, 0.953]]
private let WINDSCREEN: Outline = [[-0.67, 0.9], [0.67, 0.9], [0.505, 1.29], [0.48, 1.302], [-0.48, 1.302], [-0.505, 1.29]]
private let REAR_SCREEN: Outline = [[-0.575, 1], [0.575, 1], [0.485, 1.225], [0.46, 1.243], [-0.46, 1.243], [-0.485, 1.225]]

let IMPREZA_LOOKS = [
  LiveryLook(rim: 0xc09a35, body: BLUE, line: YELLOW, ink: WHITE, banner: (YELLOW, BLUE), title: "SUBARU"),
  LiveryLook(rim: 0xe9ebed, body: "#cf101c", line: "#f0f1f2", ink: "#cf101c", banner: ("#cf101c", "#fff")),
  LiveryLook(rim: 0x1b1d20, body: "#121418", line: "#a4dc16", ink: "#121418", banner: ("#121418", "#a4dc16")),
  LiveryLook(rim: 0xdfe8ec, body: "#0a1024", line: "#d9f7ee", ink: "#d9f7ee", banner: ("#0a1024", "#3df0a4")),
]

/// A direction board arrow, as at a hairpin. It points along the first axis when `reach` is positive.
private func arrow(tip: Double, middle: Double, height: Double, thickness: Double, reach: Double) -> Outline {
  let back = reach < 0 ? -thickness : thickness
  return [[tip, middle], [tip - reach, middle + height / 2], [tip - reach - back, middle + height / 2], [tip - back, middle], [tip - reach - back, middle - height / 2], [tip - reach, middle - height / 2]]
}

private extension LiveryBrush {
  func trace(_ panel: ImprezaPanel, margin: Double) -> [Outline] {
    let points = panel.outline(margin: margin)
    if view == .left || view == .right { return [points.map { SIMD2($0.z, $0.y) }] }
    return SIDES.map { side in points.map { SIMD2(side * $0.x, $0.y) } }
  }

  func cutPanel(_ panel: ImprezaPanel, frame: String?) {
    if let frame { for outline in trace(panel, margin: 0.02) { fill(frame, outline) } }
    for outline in trace(panel, margin: 0) { cut(outline) }
  }

  func paintFlank() {
    fill(BLUE, box(-2.3, 0.1, 2.2, 1.46))
    let marks = [(0.3, 0.075), (0.12, 0.062), (-0.05, 0.05), (-0.21, 0.038), (-0.36, 0.027), (-0.5, 0.017)]
    for (tip, thickness) in marks { fill(YELLOW, arrow(tip: tip, middle: 0.585, height: 0.5, thickness: thickness, reach: 0.2)) }
    for (tip, thickness) in [(-1.68, 0.036), (-1.76, 0.026), (-1.83, 0.017)] { fill(YELLOW, arrow(tip: tip, middle: 0.825, height: 0.15, thickness: thickness, reach: 0.06)) }

    fill(WHITE, box(0.36, 0.38, 0.77, 0.82))
    fill(BLACK, box(0.36, 0.735, 0.77, 0.82))
    write("POWERSTAGE", at: [0.565, 0.777], size: 0.05, color: YELLOW, font: .helveticaBold)
    write("7", at: [0.565, 0.555], size: 0.32, color: BLACK, font: .helveticaBold)
    write("SUBARU", at: [1.32, 0.775], size: 0.062, color: YELLOW, font: .helveticaBold)
    write("NORRSKEN OIL", at: [-1.9, 0.5], size: 0.045, color: WHITE)
    write("FJELL", at: [1.78, 0.42], size: 0.055, color: YELLOW)
  }

  func paintFlankDetails(_ look: LiveryLook) {
    for pane in [DOOR_WINDOW, REAR_WINDOW] {
      fill(BLACK, grow(pane, 0.016))
      cut(pane)
    }
    fill(BLACK, [[0.665, 0.892], [0.5, 1.03], [0.5, 0.892]])
    line(SEAM, [[0.84, 0.87], [0.83, 0.62], [0.8, 0.36], [0.78, 0.275], [-0.29, 0.275], [-0.315, 0.93]], width: 0.006)
    line(SEAM, [[-0.29, 0.275], [-0.74, 0.275], [-0.86, 0.5], [-1.03, 0.68], [-1.17, 0.8], [-1.215, 0.94]], width: 0.006)
    line(SEAM, [[2.1, 0.557], [1.6, 0.545]], width: 0.006)
    line(SEAM, [[-2.2, 0.597], [-1.58, 0.585]], width: 0.006)
    line(BLACK, [[-1.05, 1.255], [-0.85, 1.285], [-0.5, 1.318], [-0.2, 1.33], [0.05, 1.32], [0.17, 1.29], [0.74, 0.88]], width: 0.009)
    for z in [-0.1, -0.93] {
      fill(look.body, smoothOutline(box(z - 0.095, 0.77, z + 0.085, 0.835), 4))
      fill(BLACK, smoothOutline(box(z - 0.07, 0.78, z + 0.06, 0.825), 4))
      fill(look.body, smoothOutline(box(z - 0.058, 0.797, z + 0.048, 0.817), 4))
    }
    fill("#e0700f", smoothOutline(box(0.95, 0.655, 1.03, 0.69), 4))
    if view == .right { line(SEAM, box(-1.6, 0.74, -1.45, 0.9) + [[-1.6, 0.74]], width: 0.004) }

    fill(BLACK, box(-0.9, 0.1, 0.9, 0.262))
    for slot in IMPREZA_SLOTS { for outline in trace(slot, margin: 0) { fill(BLACK, outline) } }
    for outline in trace(IMPREZA_INDICATOR, margin: 0.06) { fill(BLACK, outline) }
    cutPanel(IMPREZA_HEADLAMP, frame: BLACK)
    for outline in trace(IMPREZA_TAILLAMP, margin: 0.015) { fill(BLACK, outline) }
    for (z, y, radius) in IMPREZA_ARCHES {
      cut(circle([z, y], radius - 0.004))
      cut(box(z - radius + 0.004, 0.1, z + radius - 0.004, y))
    }
  }

  func paintTop() {
    fill(BLUE, box(-0.95, -2.3, 0.95, 2.2))
    for (tip, thickness) in [(1.93, 0.09), (1.79, 0.065), (1.68, 0.04)] {
      let arm = arrow(tip: tip, middle: 0, height: 0.8, thickness: thickness, reach: 0.2)
      fill(YELLOW, arm.map { SIMD2($0.y, $0.x) })
    }
    write("SUBARU", at: [0, 1.36], size: 0.1, color: YELLOW, font: .helveticaBold)
    for (tip, thickness) in [(-0.4, 0.06), (-0.5, 0.04)] {
      let arm = arrow(tip: tip, middle: 0, height: 0.86, thickness: thickness, reach: 0.17)
      fill(YELLOW, arm.map { SIMD2($0.y, $0.x) })
    }
    write("7", at: [0, -0.75], size: 0.24, color: WHITE, font: .helveticaBold, angle: .pi)
  }

  func paintTopDetails() {
    let vent: Outline = [[0.3, 1.38], [0.53, 1.42], [0.52, 1.53], [0.31, 1.49]]
    for vent in [vent, mirror(vent)] {
      fill(BLACK, vent)
      for step in range(0.14, 0.86, 4) {
        line("#34363c", [vent[0] + (vent[3] - vent[0]) * step, vent[1] + (vent[2] - vent[1]) * step], width: 0.007)
      }
    }
    let gaps: [Outline] = [[[0.735, 0.95], [0.7, 1.4], [0.63, 1.8], [0.58, 2.1]], [[0.61, -1.66], [0.61, -2.2]]]
    for gap in gaps + gaps.map(mirror) { line(SEAM, gap, width: 0.006) }
  }

  func paintFrontDetails(_ look: LiveryLook) {
    line(SEAM, [[-0.9, 0.557], [0.9, 0.557]], width: 0.007)
    for slot in IMPREZA_SLOTS { for outline in trace(slot, margin: 0) { fill(BLACK, outline) } }
    for outline in trace(IMPREZA_INDICATOR, margin: 0.06) { fill(BLACK, outline) }
    for side in SIDES {
      let middle = SIMD2(imprezaSkin(side * IMPREZA_FOG.along, IMPREZA_FOG.y, isFront: true).x, IMPREZA_FOG.y)
      fill(BLACK, circle(middle, IMPREZA_FOG.radius + 0.016))
      fill(look.line, circle(middle, IMPREZA_FOG.radius + 0.005))
      fill(look.body, circle(middle, IMPREZA_FOG.radius - 0.015))
      fill(look.line, arrow(tip: middle.x + side * 0.045, middle: middle.y, height: 0.095, thickness: 0.032, reach: side * 0.045))
    }
    cutPanel(IMPREZA_HEADLAMP, frame: BLACK)
    cutPanel(IMPREZA_GRILLE, frame: BLACK)
    cutPanel(IMPREZA_MOUTH, frame: nil)
    write("NORRSKEN", at: [0, 0.503], size: 0.052, color: look.ink)
    fill(BLACK, grow(WINDSCREEN, 0.02))
    fill(look.banner.ground, [[-0.525, 1.235], [0.525, 1.235], [0.505, 1.29], [0.48, 1.302], [-0.48, 1.302], [-0.505, 1.29]])
    cut([[-0.67, 0.9], [0.67, 0.9], [0.53, 1.232], [-0.53, 1.232]])
    write(look.title, at: [0, 1.268], size: 0.055, color: look.banner.ink, font: .helveticaBold)
  }

  func paintRear() {
    fill(BLUE, box(-0.95, 0.1, 0.95, 1.46))
    write("SUBARU", at: [0, 0.785], size: 0.12, color: YELLOW, font: .helveticaBold)
    write("IMPREZA", at: [0, 0.685], size: 0.045, color: WHITE)
  }

  func paintRearDetails(_ look: LiveryLook) {
    line(SEAM, [[-0.95, 0.595], [0.95, 0.595]], width: 0.007)
    line(SEAM, [[0.6, 0.98], [0.59, 0.82], [0.405, 0.81], [0.39, 0.62], [-0.39, 0.62], [-0.405, 0.81], [-0.59, 0.82], [-0.6, 0.98]], width: 0.006)
    for side in SIDES {
      line("#c6cace", [[side * 0.33, 0.655], [side * 0.33, 0.73]], width: 0.009)
      write(side > 0 ? "FJELL" : "NORRSKEN", at: [side * 0.52, 0.47], size: 0.05, color: look.line)
    }
    fill(BLACK, box(-0.275, 0.415, 0.275, 0.535))
    fill("#f1f1f1", box(-0.26, 0.427, 0.26, 0.523))
    write("PWR 007", at: [0, 0.475], size: 0.078, color: BLACK, font: .helveticaBold)
    fill(BLACK, box(-0.95, 0.1, 0.95, 0.345))
    for y in range(0.13, 0.28, 5) { line("#565b62", [[-0.4, y], [0.4, y]], width: 0.011) }
    for x in range(-0.36, 0.36, 60) { line("rgba(8,9,11,0.75)", [[x, 0.1], [x, 0.3]], width: 0.004) }
    for x in [-0.12, 0.12] { line(BLACK, [[x, 0.1], [x, 0.3]], width: 0.012) }
    for outline in trace(IMPREZA_TAILLAMP, margin: 0.015) { fill(BLACK, outline) }
    fill(BLACK, grow(REAR_SCREEN, 0.02))
    cut(REAR_SCREEN)
  }
}

func paintImprezaLivery(_ livery: Int) -> Texture {
  let look = IMPREZA_LOOKS[livery]
  return IMPREZA_SHEET.paint { brush in
    brush.paintImprezaDesign(livery)
    switch brush.view {
    case .left, .right:
      if livery == 0 { brush.paintFlank() }
      brush.paintFlankDetails(look)
    case .front:
      if livery == 0 { brush.fill(BLUE, box(-0.95, 0.1, 0.95, 1.46)) }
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
