import Foundation

private let SPOKES = 12
private let TREAD_ROWS = [-0.105, -0.063, -0.021, 0.021, 0.063, 0.105]
private let TREAD_BLOCKS = 52

private func paintSidewall() -> Texture {
  let canvas = Canvas(width: 1024, height: 1024)
  canvas.setFont(.helveticaBoldItalic, 74)
  canvas.fillStyle = "#e0b400"
  for (text, start) in [("P ZERO", 0), ("PIRELLI", Double.pi)] {
    for (index, letter) in text.enumerated() {
      canvas.save()
      canvas.translate(512, 512)
      canvas.rotate(start + (Double(index) - Double(text.count - 1) / 2) * 0.125)
      canvas.fillText(String(letter), 0, -440)
      canvas.restore()
    }
  }
  return Texture(canvas.image, TextureOptions(isSrgb: true, anisotropy: 4))
}

private func buildTyre() -> Geometry {
  let profile: Outline = [[0.215, -0.1], [0.232, -0.132], [0.27, -0.146], [0.31, -0.14], [0.331, -0.122], [0.335, 0], [0.331, 0.122], [0.31, 0.14], [0.27, 0.146], [0.232, 0.132], [0.215, 0.1]]
  let blocks = TREAD_ROWS.enumerated().flatMap { row, x in
    (0..<TREAD_BLOCKS).map { block in
      let isShoulder = row == 0 || row == TREAD_ROWS.count - 1
      let geometry = createBox(0.035, 0.012, 0.03)
      geometry.rotateY(row < 3 ? 0.3 : -0.3).translate(x, isShoulder ? 0.331 : 0.335, 0)
      return geometry.rotateX((Double(block) + Double(row % 2) / 2) / Double(TREAD_BLOCKS) * .pi * 2)
    }
  }
  return mergeGeometries([createRevolved(profile.reversed(), 72)] + blocks)
}

private func buildRim() -> Geometry {
  let barrel: Outline = [[0.222, 0.128], [0.228, 0.118], [0.214, 0.1], [0.2, 0.04], [0.196, -0.11], [0.222, -0.128]]
  let spokeOutline: Outline = [[-0.013, 0.05], [0.013, 0.05], [0.009, 0.12], [0.014, 0.212], [-0.014, 0.212], [-0.009, 0.12]]
  let spokes = (0..<SPOKES).map { index in
    createSidePanel(spokeOutline, x: 0.088, width: 0.024, bevel: 0.004).rotateX(Double(index) / Double(SPOKES) * .pi * 2)
  }
  let hub: Outline = [[0, 0.112], [0.028, 0.11], [0.034, 0.1], [0.062, 0.096], [0.068, 0.07], [0.068, -0.05]]
  return mergeGeometries([createRevolved(barrel.reversed(), 64), createRevolved(hub, 32)] + spokes)
}

struct WheelParts {
  let spinning: [Mesh]
  let fixed: [Mesh]
}

func createWheels() -> (Double) -> WheelParts {
  let rubber = StandardMaterial {
    $0.color = Color(hex: 0x0d0e10)
    $0.roughness = 0.92
  }
  let alloy = StandardMaterial {
    $0.color = Color(hex: 0x17181b)
    $0.roughness = 0.42
    $0.metalness = 0.5
    $0.isDoubleSided = true
  }
  let steel = StandardMaterial {
    $0.color = Color(hex: 0x8d8a86)
    $0.roughness = 0.35
    $0.metalness = 0.9
  }
  let caliper = StandardMaterial {
    $0.color = Color(hex: 0x6a0c10)
    $0.roughness = 0.6
  }
  let label = StandardMaterial {
    $0.map = paintSidewall()
    $0.isTransparent = true
    $0.writesDepth = false
    $0.roughness = 0.8
    $0.polygonOffset = -2
  }

  let tyre = buildTyre()
  let rim = buildRim()
  let disc = createCylinder(top: 0.165, bottom: 0.165, height: 0.024, sides: 48).rotateX(.pi / 2).rotateY(.pi / 2).translate(0.03, 0, 0)
  let grip = createSidePanel(smoothOutline([[-0.05, 0.09], [0.05, 0.09], [0.075, 0.17], [-0.075, 0.17]], 6), x: 0.032, width: 0.07, bevel: 0.008)
  let lettering = createPlane(width: 0.66, height: 0.66).rotateY(.pi / 2).translate(0.149, 0, 0)

  return { side in
    let face = { (geometry: Geometry) in side > 0 ? geometry : mergeGeometries([geometry]).rotateY(.pi) }
    let spinning = [Mesh(tyre, rubber), Mesh(face(rim), alloy), Mesh(face(disc), steel), Mesh(face(lettering), label)]
    let fixed = [Mesh(face(grip), caliper)]
    for mesh in spinning + fixed {
      mesh.receiveShadow = true
      mesh.castShadow = mesh.material === rubber
    }
    return WheelParts(spinning: spinning, fixed: fixed)
  }
}
