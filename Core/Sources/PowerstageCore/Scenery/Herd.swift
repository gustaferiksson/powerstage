import Foundation

private func leg(_ point: Vector3, _ joints: (Vector3, Vector3, Vector3), _ radii: (Double, Double, Double)) -> Double {
  smoothUnion(taperedCapsule(point, joints.0, joints.1, radii.0, radii.1), taperedCapsule(point, joints.1, joints.2, radii.1, radii.2), 0.03)
}

private func camelDistance(_ signed: Vector3) -> Double {
  let point = Vector3(abs(signed.x), signed.y, signed.z)
  let barrel = ellipsoid(point, Vector3(0, 1.38, -0.02), Vector3(0.33, 0.37, 0.82))
  let hump = ellipsoid(point, Vector3(0, 1.8, -0.08), Vector3(0.2, 0.33, 0.36))
  let body = smoothUnion(barrel, hump, 0.22)
  let lowNeck = taperedCapsule(point, Vector3(0, 1.38, 0.68), Vector3(0, 1.28, 1.12), 0.2, 0.135)
  let highNeck = taperedCapsule(point, Vector3(0, 1.28, 1.12), Vector3(0, 1.95, 1.42), 0.135, 0.09)
  let head = taperedCapsule(point, Vector3(0, 2.02, 1.42), Vector3(0, 1.92, 1.8), 0.115, 0.07)
  let ear = taperedCapsule(point, Vector3(0.07, 2.1, 1.36), Vector3(0.12, 2.19, 1.31), 0.03, 0.022)
  let neck = smoothUnion(smoothUnion(lowNeck, highNeck, 0.1), smoothUnion(head, ear, 0.03), 0.07)
  let front = leg(point, (Vector3(0.17, 1.2, 0.5), Vector3(0.17, 0.64, 0.55), Vector3(0.17, 0.08, 0.53)), (0.14, 0.072, 0.055))
  let back = leg(point, (Vector3(0.18, 1.24, -0.55), Vector3(0.18, 0.7, -0.66), Vector3(0.18, 0.08, -0.6)), (0.19, 0.075, 0.055))
  let feet = min(ellipsoid(point, Vector3(0.17, 0.05, 0.56), Vector3(0.095, 0.07, 0.12)), ellipsoid(point, Vector3(0.18, 0.05, -0.57), Vector3(0.095, 0.07, 0.12)))
  let tail = taperedCapsule(point, Vector3(0, 1.45, -0.82), Vector3(0, 0.95, -0.95), 0.035, 0.03)
  return smoothUnion(smoothUnion(smoothUnion(body, neck, 0.14), min(front, back), 0.1), min(feet, tail), 0.03)
}

private func reindeerDistance(_ signed: Vector3) -> Double {
  let point = Vector3(abs(signed.x), signed.y, signed.z)
  let barrel = ellipsoid(point, Vector3(0, 0.94, 0), Vector3(0.21, 0.255, 0.58))
  let shoulder = ellipsoid(point, Vector3(0, 1, 0.34), Vector3(0.17, 0.26, 0.24))
  let neck = taperedCapsule(point, Vector3(0, 1.02, 0.45), Vector3(0, 1.32, 0.76), 0.165, 0.105)
  let head = taperedCapsule(point, Vector3(0, 1.4, 0.8), Vector3(0, 1.27, 1.1), 0.088, 0.05)
  let ear = taperedCapsule(point, Vector3(0.07, 1.46, 0.75), Vector3(0.17, 1.49, 0.7), 0.028, 0.02)
  let front = leg(point, (Vector3(0.11, 0.82, 0.36), Vector3(0.11, 0.42, 0.38), Vector3(0.11, 0.04, 0.36)), (0.1, 0.045, 0.036))
  let back = leg(point, (Vector3(0.12, 0.86, -0.4), Vector3(0.12, 0.46, -0.5), Vector3(0.12, 0.04, -0.44)), (0.14, 0.045, 0.036))
  let beam = min(
    taperedCapsule(point, Vector3(0.05, 1.47, 0.76), Vector3(0.2, 1.72, 0.54), 0.03, 0.028),
    taperedCapsule(point, Vector3(0.2, 1.72, 0.54), Vector3(0.3, 2.02, 0.62), 0.028, 0.026),
    taperedCapsule(point, Vector3(0.3, 2.02, 0.62), Vector3(0.24, 2.2, 0.8), 0.026, 0.022)
  )
  let tines = min(
    taperedCapsule(point, Vector3(0.07, 1.5, 0.73), Vector3(0.1, 1.62, 0.98), 0.027, 0.022),
    taperedCapsule(point, Vector3(0.25, 1.86, 0.58), Vector3(0.3, 1.96, 0.38), 0.025, 0.021),
    taperedCapsule(point, Vector3(0.29, 2.04, 0.65), Vector3(0.38, 2.2, 0.62), 0.025, 0.021)
  )
  let body = smoothUnion(smoothUnion(barrel, shoulder, 0.12), smoothUnion(neck, smoothUnion(head, ear, 0.02), 0.06), 0.12)
  return smoothUnion(smoothUnion(body, min(front, back), 0.07), min(beam, tines), 0.015)
}

private func cowDistance(_ signed: Vector3) -> Double {
  let point = Vector3(abs(signed.x), signed.y, signed.z)
  let barrel = ellipsoid(point, Vector3(0, 1, -0.05), Vector3(0.33, 0.37, 0.82))
  let rump = ellipsoid(point, Vector3(0, 1.12, -0.58), Vector3(0.27, 0.27, 0.3))
  let shoulder = ellipsoid(point, Vector3(0, 1.06, 0.48), Vector3(0.24, 0.35, 0.3))
  let neck = taperedCapsule(point, Vector3(0, 1.12, 0.6), Vector3(0, 1.2, 1.02), 0.21, 0.14)
  let head = taperedCapsule(point, Vector3(0, 1.24, 1.06), Vector3(0, 0.98, 1.4), 0.13, 0.085)
  let ear = taperedCapsule(point, Vector3(0.1, 1.29, 1.02), Vector3(0.26, 1.25, 0.98), 0.035, 0.04)
  let horn = taperedCapsule(point, Vector3(0.08, 1.35, 1.03), Vector3(0.19, 1.47, 1.07), 0.03, 0.017)
  let front = leg(point, (Vector3(0.16, 0.85, 0.5), Vector3(0.16, 0.44, 0.53), Vector3(0.16, 0.06, 0.5)), (0.13, 0.066, 0.058))
  let back = leg(point, (Vector3(0.17, 0.95, -0.62), Vector3(0.17, 0.5, -0.76), Vector3(0.17, 0.06, -0.7)), (0.18, 0.07, 0.058))
  let udder = ellipsoid(point, Vector3(0, 0.66, -0.42), Vector3(0.15, 0.13, 0.19))
  let tail = taperedCapsule(point, Vector3(0, 1.25, -0.88), Vector3(0, 0.55, -0.94), 0.026, 0.036)
  let body = smoothUnion(smoothUnion(smoothUnion(barrel, rump, 0.12), shoulder, 0.14), smoothUnion(neck, smoothUnion(head, ear, 0.02), 0.08), 0.12)
  return min(smoothUnion(smoothUnion(body, min(front, back), 0.08), udder, 0.05), horn, tail)
}

final class Herd {
  private let stage: StageId
  private let geometry: Geometry
  private let material: StandardMaterial

  init(_ stage: StageId) {
    self.stage = stage
    let (shape, paint): (Sculpture, ShaderVariant.Painting) = switch stage {
    case .tarmac, .ouninpohja: (Sculpture(cell: 0.036, from: Vector3(-0.5, -0.08, -1.1), to: Vector3(0.5, 1.6, 1.6), distance: cowDistance), .cow)
    case .sand: (Sculpture(cell: 0.042, from: Vector3(-0.5, -0.1, -1.15), to: Vector3(0.5, 2.35, 2.05), distance: camelDistance), .camel)
    case .snow, .vargasen: (Sculpture(cell: 0.03, from: Vector3(-0.48, -0.08, -0.8), to: Vector3(0.48, 2.32, 1.24), distance: reindeerDistance), .reindeer)
    }
    geometry = sculpt(shape)
    material = StandardMaterial {
      $0.roughness = 0.95
      $0.variant = .painted(paint)
    }
  }

  func graze(_ site: Site, _ colliders: inout [Collider]) -> InstancedMesh {
    let random = randomFrom(site.index * 4337 + 19)
    var matrices: [Matrix4] = []
    if site.index < 2 || random() > 0.24 { return InstancedMesh(geometry, material, matrices: matrices) }

    let side = random() < 0.5 ? -1.0 : 1.0
    let centreZ = site.startZ + 8 + random() * 24
    let centreOffset = side * (17 + random() * 12)
    let facing = random() * .pi * 2
    let count = 3 + Int(random() * 4)
    for animal in 0..<count {
      let along = (Double(animal) - Double(count - 1) / 2) * 3.4
      let z = centreZ + along * cos(facing) + (random() - 0.5) * 2.4
      let offset = centreOffset + along * sin(facing) + (random() - 0.5) * 2.4
      var position = site.placeAt(z, offset)
      let isCrowded = stage != .sand && site.forestDensity(z, offset) > 0.02
      if isCrowded || site.clearance(position) < 6 { continue }
      let size = 0.86 + random() * 0.24
      position.y -= 0.03
      let turn = Quaternion(axis: Vector3(0, 1, 0), angle: facing + (random() - 0.5) * 0.9)
      matrices.append(Matrix4(position: position, rotation: turn, scale: Vector3(repeating: size)))
      colliders.append(Collider(x: position.x + site.originX, z: position.z + site.startZ, radius: 0.5))
    }
    return InstancedMesh(geometry, material, matrices: matrices, colors: matrices.map { _ in Color(1, 1, 1) })
  }
}
