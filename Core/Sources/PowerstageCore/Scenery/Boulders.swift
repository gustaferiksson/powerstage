import Foundation

private let SNOW_LINE = 0.24

final class Boulders {
  private let geometry: Geometry
  private let material: StandardMaterial

  init(_ stage: StageId) throws {
    let mesh = try loadModel("boulder.glb")[0].meshes[0]
    geometry = mesh.geometry
    material = mesh.material
    let (low, high) = geometry.boundingBox
    geometry.translate(-(low.x + high.x) / 2, -low.y, -(low.z + high.z) / 2)
    geometry.scale(1 / (high.z - low.z))
    material.variant = switch stage {
    case .snow, .vargasen, .frost: .frostedRock(snowLine: Float(SNOW_LINE))
    case .sand: .desertRock
    case .tarmac, .ouninpohja, .turini, .pasture: .mountainRock
    }
  }

  func scatter(_ site: Site, _ colliders: inout [Collider]) -> [Mesh] {
    let random = randomFrom(site.index * 5231 + 71)
    let count = Int(random() * 5)
    if count == 0 { return [] }

    var matrices: [Matrix4] = []
    for _ in 0..<count {
      let side = random() < 0.5 ? -1.0 : 1.0
      let offset = side * (7 + random() * 33)
      let size = 0.6 + pow(random(), 2) * 1.5
      var position = site.placeAt(site.startZ + random() * 40, offset)
      if site.clearance(position) < 2.3 + size * 0.5 { continue }
      let scale = Vector3(size * (1 + random() * 0.3), size * (0.85 + random() * 0.4), size)
      let spin = Quaternion(axis: Vector3(0, 1, 0), angle: random() * .pi * 2)
      position.y -= SNOW_LINE * scale.y
      matrices.append(Matrix4(position: position, rotation: spin, scale: scale))
      colliders.append(Collider(x: position.x + site.originX, z: position.z + site.originZ, radius: size * 0.42))
    }
    return [InstancedMesh(geometry, material, matrices: matrices)]
  }
}
