import Foundation

private let SHARP_RADIUS = 30.0
private let SPACING = 1.16
private let PIECES = 9
private let LAYERS = 2
private let THICKNESS = 0.4

private func paintStraw(_ canvas: Canvas) {
  let random = randomFrom(21)
  canvas.fillStyle = "#a8863f"
  canvas.fillRect(0, 0, 512, 512)
  canvas.lineCap = .round
  for _ in 0..<5200 {
    let x = random() * 512
    let y = random() * 512
    let angle = (random() - 0.5) * 1.1
    let length = 14 + random() * 40
    let tone = 0.55 + random() * 0.65
    canvas.strokeStyle = "rgb(\(214 * tone),\(176 * tone),\(92 * tone))"
    canvas.lineWidth = 1 + random() * 2
    canvas.beginPath()
    canvas.moveTo(x, y)
    canvas.lineTo(x + cos(angle) * length, y + sin(angle) * length)
    canvas.stroke()
  }
}

private func buildBale() -> Geometry {
  let bale = extrude([[-0.52, -0.21], [0.52, -0.21], [0.52, 0.21], [-0.52, 0.21]], depth: 0.36, steps: 1, bevelSize: 0.06, bevelDepth: 0.06, bevelOffset: -0.06)
  return projectMetreUvs(creaseNormals(bale.translate(0, 0, -0.18).rotateY(.pi / 2), 0.9))
}

final class Barriers {
  private let geometry = buildBale()
  private let material: StandardMaterial

  init() {
    let straw = paintTexture(width: 512, height: 512, isSrgb: true, paint: paintStraw)
    material = StandardMaterial {
      $0.map = straw
      $0.bumpMap = straw
      $0.bumpScale = 2.5
      $0.roughness = 1
    }
  }

  func stack(_ site: Site, _ colliders: inout [Collider]) -> InstancedMesh {
    let road = site.road
    var matrices: [Matrix4] = []
    var colors: [Color] = []
    for bend in road.bends {
      let middleZ = road.zAtArc(bend.middle)
      if bend.radius > SHARP_RADIUS || middleZ < site.startZ || middleZ >= site.endZ { continue }
      let random = randomFrom(Int(jsRound(bend.middle)))
      for piece in 0..<PIECES {
        let z = road.zAtArc(bend.middle + (Double(piece) - Double(PIECES - 1) / 2) * SPACING * (1 - 4 / bend.radius))
        let row = road.at(z)
        let offset = -bend.sign * (row.halfWidth + 1.35)
        let ground = site.settleAt(z, offset, row.heading + (random() - 0.5) * 0.12)
        for layer in 0..<LAYERS {
          let isGap = layer == LAYERS - 1 && (piece % 2 == 1 || random() < 0.3)
          if isGap { continue }
          var matrix = ground
          matrix.columns.3.x += (random() - 0.5) * 0.08
          matrix.columns.3.y += (Double(layer) + 0.32) * THICKNESS
          matrices.append(matrix)
          colors.append(Color(repeating: Float(0.85 + random() * 0.3)))
        }
        let place = road.place(row.arc, offset)
        colliders.append(Collider(x: place.x, z: place.z, radius: 0.3))
      }
    }
    return InstancedMesh(geometry, material, matrices: matrices, colors: colors)
  }
}
