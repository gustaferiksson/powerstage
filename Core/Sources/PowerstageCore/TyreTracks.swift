import CoreGraphics
import Foundation

private let SEGMENTS = 700
private let SPACING = 0.3
private let HALF_WIDTH = 0.105

private func paintTread() -> Texture {
  let canvas = Canvas(width: 128, height: 128)
  let edges = gradient([(0, "rgba(255,255,255,0)"), (0.16, "rgba(255,255,255,0.75)"), (0.84, "rgba(255,255,255,0.75)"), (1, "rgba(255,255,255,0)")])
  canvas.fillStyle = .linear(edges, from: CGPoint(x: 0, y: 0), to: CGPoint(x: 128, y: 0))
  canvas.fillRect(0, 0, 128, 128)
  canvas.blendMode = .sourceAtop
  canvas.fillStyle = "rgba(105,125,150,0.8)"
  for row in 0..<8 {
    for block in 0..<4 { canvas.fillRect(Double(20 + block * 24), Double(row * 16 + (block % 2) * 7), 17, 9) }
  }
  return Texture(canvas.image, TextureOptions(isRepeating: true, anisotropy: 8))
}

private final class Ribbon {
  let mesh: Mesh
  let position = VertexAttribute([Float](repeating: 0, count: SEGMENTS * 12), itemSize: 3, isDynamic: true)
  var last = (x: 0.0, z: 0.0, isDown: false)
  var edge: [Float] = [0, 0, 0, 0, 0, 0]
  var next = 0

  init(_ material: StandardMaterial) {
    let geometry = Geometry()
    geometry.setAttribute("position", position)
    geometry.setAttribute("normal", VertexAttribute((0..<SEGMENTS * 4).flatMap { _ -> [Float] in [0, 1, 0] }, itemSize: 3))
    geometry.setAttribute("uv", VertexAttribute((0..<SEGMENTS).flatMap { _ -> [Float] in [0, 0, 1, 0, 0, 1.2, 1, 1.2] }, itemSize: 2))
    geometry.index = IndexAttribute((0..<UInt32(SEGMENTS)).flatMap { segment -> [UInt32] in
      let base = segment * 4
      return [base, base + 1, base + 2, base + 1, base + 3, base + 2]
    }, itemSize: 1)
    mesh = Mesh(geometry, material)
    mesh.frustumCulled = false
    mesh.receiveShadow = true
    mesh.renderOrder = 1
  }
}

public final class TyreTracks {
  private let road: Road
  private let fromSlip: Double
  private let ribbons: [Ribbon]

  public var objects: [Mesh] { ribbons.map(\.mesh) }

  init(_ road: Road, _ look: TrackLook) {
    self.road = road
    fromSlip = look.fromSlip
    let material = StandardMaterial {
      $0.map = paintTread()
      $0.color = look.color
      $0.isTransparent = true
      $0.opacity = Float(look.opacity)
      $0.writesDepth = false
      $0.roughness = 0.55
      $0.polygonOffset = -4
    }
    ribbons = (0..<4).map { _ in Ribbon(material) }
  }

  public func update(_ state: VehicleState, origin: Vector3) {
    for (wheel, ribbon) in zip(state.wheels, ribbons) {
      if wheel.load <= 0 || wheel.slip < fromSlip {
        ribbon.last.isDown = false
        continue
      }
      let moveX = wheel.x - ribbon.last.x
      let moveZ = wheel.z - ribbon.last.z
      let distance = hypot(moveX, moveZ)
      if ribbon.last.isDown && distance < SPACING { continue }

      let height = Float(road.heightAt(wheel.x, wheel.z) - origin.y + 0.018)
      let length = distance == 0 ? 1 : distance
      let sideX = moveZ / length * HALF_WIDTH
      let sideZ = -moveX / length * HALF_WIDTH
      let x = wheel.x - origin.x
      let z = wheel.z - origin.z
      let edge = [Float(x + sideX), height, Float(z + sideZ), Float(x - sideX), height, Float(z - sideZ)]
      if ribbon.last.isDown && distance < 3 {
        let base = ribbon.next * 12
        ribbon.position.array.replaceSubrange(base..<base + 6, with: ribbon.edge)
        ribbon.position.array.replaceSubrange(base + 6..<base + 12, with: edge)
        ribbon.position.updateRanges.append(base..<base + 12)
        ribbon.position.markChanged()
        ribbon.next = (ribbon.next + 1) % SEGMENTS
      }
      ribbon.edge = edge
      ribbon.last = (wheel.x, wheel.z, true)
    }
  }

  public func shift(_ offset: Vector3) {
    for ribbon in ribbons {
      ribbon.mesh.geometry.translate(offset.x, offset.y, offset.z)
      ribbon.position.updateRanges.removeAll()
      ribbon.last.isDown = false
    }
  }
}
