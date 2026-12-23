import CoreGraphics
import Foundation

private let PUFFS = 18
private let FLARES = [0xe0451f, 0xf0a81c, 0x2f6fd0, 0xd8322a]

private func paintSmokePuff(_ canvas: Canvas) {
  let random = randomFrom(17)
  for _ in 0..<200 {
    let angle = random() * .pi * 2
    let reach = pow(random(), 0.7) * 80
    let centre = CGPoint(x: 128 + cos(angle) * reach, y: 128 + sin(angle) * reach)
    let radius = 10 + random() * 34
    canvas.fillStyle = .radial(gradient([(0, "rgba(255,255,255,0.09)"), (1, "rgba(255,255,255,0)")]), from: centre, startRadius: 0, to: centre, endRadius: radius)
    canvas.fillRect(centre.x - radius, centre.y - radius, radius * 2, radius * 2)
  }
}

private func stackPuffs() -> Geometry {
  let random = randomFrom(5)
  return mergeGeometries((0..<PUFFS).map { puff in
    let share = Double(puff) / Double(PUFFS)
    let seed = [Float(share), Float(random()), Float(random())]
    return createPlane(width: 2, height: 2)
      .translate(1.5 * share, Double(6 * puff) / Double(PUFFS), 0)
      .setAttribute("normal", VertexAttribute((0..<12).map { seed[$0 % 3] }, itemSize: 3))
  })
}

final class Smoke {
  private struct Plume {
    let position: Vector3
    let color: Color
    let size: Double
  }

  private let geometry = stackPuffs()
  private let material = StandardMaterial {
    $0.map = paintTexture(width: 256, height: 256, isSrgb: true, paint: paintSmokePuff)
    $0.isUnlit = true
    $0.isTransparent = true
    $0.writesDepth = false
    $0.variant = .smoke
  }

  func rise(_ site: Site, from chimney: Vector3?) -> InstancedMesh {
    let road = site.road
    let arcs = [road.finishArc - 4] + road.jumps.map { $0.lip + 11 }
    var plumes = arcs.enumerated().compactMap { index, arc -> Plume? in
      let z = road.zAtArc(arc)
      if z < site.startZ || z >= site.endZ { return nil }
      let side = index % 2 == 0 ? 1.0 : -1.0
      let position = site.placeAt(z, side * (road.at(z).halfWidth + 5.4)) + Vector3(0, 1, 0)
      return Plume(position: position, color: Color(hex: FLARES[index % FLARES.count]), size: 1)
    }
    if let chimney { plumes.append(Plume(position: chimney, color: Color(hex: 0x8f98a8), size: 0.8)) }
    let matrices = plumes.map { Matrix4(position: $0.position, rotation: Quaternion(x: 0, y: 0, z: 0, w: 1), scale: Vector3(repeating: $0.size)) }
    return InstancedMesh(geometry, material, matrices: matrices, colors: plumes.map(\.color))
  }
}
