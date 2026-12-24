import CoreGraphics
import Foundation

private let FACE = (width: 0.26, height: 0.115)
private let PIXELS_PER_METRE = 4000.0
private let RADIUS = 0.05
private let SWEEP = 4.4
private let TOP_SPEED = 240.0

private func paintDial(_ canvas: Canvas, x: Double, marks: [String], redFrom: Double) {
  canvas.save()
  canvas.translate(x * PIXELS_PER_METRE + Double(canvas.width) / 2, Double(canvas.height) / 2)
  let radius = RADIUS * PIXELS_PER_METRE
  canvas.strokeStyle = "#c9ccd0"
  canvas.lineWidth = 5
  canvas.beginPath()
  canvas.ellipse(0, 0, radius, radius, 0)
  canvas.stroke()
  let ticks = (marks.count - 1) * 2
  for tick in 0...ticks {
    let share = Double(tick) / Double(ticks)
    let angle = SWEEP * (share - 0.5)
    let isMark = tick % 2 == 0
    let direction = SIMD2(sin(angle), -cos(angle))
    canvas.strokeStyle = share >= redFrom ? "#ff2a1a" : "#f0f1f2"
    canvas.lineWidth = isMark ? 7 : 4
    canvas.beginPath()
    for reach in [isMark ? 0.8 : 0.87, 0.95] { canvas.lineTo(direction.x * radius * reach, direction.y * radius * reach) }
    canvas.stroke()
    if !isMark { continue }
    canvas.setFont(.helveticaBold, 34)
    canvas.fillStyle = "#f0f1f2"
    canvas.fillText(marks[tick / 2], direction.x * radius * 0.6, direction.y * radius * 0.6)
  }
  canvas.restore()
}

private func paintFaces(maxRpm: Double) -> Texture {
  let canvas = Canvas(width: Int(FACE.width * PIXELS_PER_METRE), height: Int(FACE.height * PIXELS_PER_METRE))
  canvas.fillStyle = "#0b0c0e"
  canvas.fillRect(0, 0, Double(canvas.width), Double(canvas.height))
  paintDial(canvas, x: -0.062, marks: (0...Int(topOfDial(maxRpm) / 1000)).map(String.init), redFrom: maxRpm / topOfDial(maxRpm) - 0.02)
  paintDial(canvas, x: 0.062, marks: stride(from: 0, through: 240, by: 40).map(String.init), redFrom: 2)
  return Texture(canvas.image, TextureOptions(isSrgb: true, anisotropy: 8))
}

private func topOfDial(_ maxRpm: Double) -> Double { (maxRpm / 1000 + 0.6).rounded(.up) * 1000 }

/// Rev counter on the left and speedometer on the right.
struct DialCluster {
  let node = Node()
  private let topRpm: Double
  private let needles = [Node(), Node()]

  init(maxRpm: Double) {
    topRpm = topOfDial(maxRpm)
    let faces = StandardMaterial {
      $0.map = paintFaces(maxRpm: maxRpm)
      $0.roughness = 0.6
      $0.variant = .cabin
      $0.nightGlow = 0.7
    }
    let orange = StandardMaterial {
      $0.color = Color(hex: 0xff5a1e)
      $0.isUnlit = true
    }
    node.add(Mesh(createPlane(width: FACE.width, height: FACE.height).rotateY(.pi), faces))
    // The driver looks along z, so the left dial is on the positive side.
    for (needle, x) in zip(needles, [0.062, -0.062]) {
      needle.position = Vector3(x, 0, -0.003)
      needle.add(Mesh(createBox(0.0022, 0.05, 0.001).translate(0, 0.017, 0), orange))
      node.add(needle)
    }
  }

  func update(_ state: VehicleState) {
    let shares = [state.rpm / topRpm, abs(state.forwardSpeed) * 3.6 / TOP_SPEED]
    for (needle, share) in zip(needles, shares) { needle.rotation.z = SWEEP * (min(1, share) - 0.5) }
  }
}

enum Instruments {
  case screen(CockpitDisplay)
  case dials(DialCluster)

  var node: Node {
    switch self {
    case .screen(let display): display.mesh
    case .dials(let cluster): cluster.node
    }
  }

  func update(_ state: VehicleState, _ clock: Double) {
    switch self {
    case .screen(let display): display.update(state, clock)
    case .dials(let cluster): cluster.update(state)
    }
  }
}
