import Foundation

private let TREAD_ROWS = [-0.105, -0.063, -0.021, 0.021, 0.063, 0.105]
private let TREAD_BLOCKS = 52
/// The tyre and rim below are drawn at this size, a WheelLook stretches them.
private let DRAWN = (rim: 0.215, tyre: 0.335, width: 0.292)

struct WheelLook {
  /// Hub to road, filled in from the CarSpec. The tread is drawn 1 cm further out.
  var radius = WHEEL_RADIUS
  /// Half the rim size: 15 inch is 0.19, 17 inch 0.215.
  var rimRadius = DRAWN.rim
  var width = DRAWN.width
  var spokes = 12
  /// One spoke as [across, out from the hub], drawn for a rim radius of 0.215. It should reach 0.212.
  var spoke: Outline = [[-0.013, 0.05], [0.013, 0.05], [0.009, 0.12], [0.014, 0.212], [-0.014, 0.212], [-0.009, 0.12]]
  /// How far the spokes lie outside the middle of the wheel, and how thick they are.
  var spokeFace = (x: 0.088, depth: 0.024)
  /// How much further in a spoke lies at the middle of the wheel than at the rim.
  var dish = 0.0
  /// Raised edges on each spoke, drawn like `spoke`.
  var ribs: [Outline] = []
  /// Radians each spoke leans to both sides, for a cross-spoke or mesh rim. 0 is a plain spoke.
  var crossing = 0.0
  /// The rim from the outer edge inwards and the hub from its middle, as [out from the axle, outside the middle of the wheel].
  var barrel: Outline = [[0.222, 0.128], [0.228, 0.118], [0.214, 0.1], [0.2, 0.04], [0.196, -0.11], [0.222, -0.128]]
  var hub: Outline = [[0, 0.112], [0.028, 0.11], [0.034, 0.1], [0.062, 0.096], [0.068, 0.07], [0.068, -0.05]]
  /// A polished lip in a colour of its own: the first points of the barrel. The bolts and the brake disc share its metal.
  var lip: (color: Int, points: Int)?
  /// Rings of wheel nuts or rim bolts. `out` and `x` are measured like the barrel.
  var bolts: [(count: Int, out: Double, x: Double, size: Double)] = []
  /// Where the brake disc sits and how wide the caliper is. It must stay inside the spokes.
  var brake = (x: 0.03, width: 0.07)
  var color = 0x17181b
  var roughness: Float = 0.42
  var metalness: Float = 0.5
  var caliper = 0x6a0c10
  /// Sidewall text at the top and the bottom.
  var lettering = ["P ZERO", "PIRELLI"]
  var letteringColor = "#e0b400"
}

private func paintSidewall(_ look: WheelLook) -> Texture {
  let canvas = Canvas(width: 1024, height: 1024)
  canvas.setFont(.helveticaBoldItalic, 74)
  canvas.fillStyle = Canvas.Style(stringLiteral: look.letteringColor)
  for (text, start) in zip(look.lettering, [0, Double.pi]) {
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

private func buildTyre(_ look: WheelLook) -> Geometry {
  let outer = look.radius + 0.01
  let wide = look.width / DRAWN.width
  let stretch = { (radius: Double) in look.rimRadius + (radius - DRAWN.rim) * (outer - look.rimRadius) / (DRAWN.tyre - DRAWN.rim) }
  let profile: Outline = [[0.215, -0.1], [0.232, -0.132], [0.27, -0.146], [0.31, -0.14], [0.331, -0.122], [0.335, 0], [0.331, 0.122], [0.31, 0.14], [0.27, 0.146], [0.232, 0.132], [0.215, 0.1]]
  let blocks = TREAD_ROWS.enumerated().flatMap { row, x in
    (0..<TREAD_BLOCKS).map { block in
      let isShoulder = row == 0 || row == TREAD_ROWS.count - 1
      let geometry = createBox(0.035 * wide, 0.012, 0.03)
      geometry.rotateY(row < 3 ? 0.3 : -0.3).translate(x * wide, isShoulder ? outer - 0.004 : outer, 0)
      return geometry.rotateX((Double(block) + Double(row % 2) / 2) / Double(TREAD_BLOCKS) * .pi * 2)
    }
  }
  return mergeGeometries([createRevolved(profile.reversed().map { SIMD2(stretch($0.x), $0.y * wide) }, 72)] + blocks)
}

private func buildRim(_ look: WheelLook) -> Geometry {
  let (scale, wide) = (look.rimRadius / DRAWN.rim, look.width / DRAWN.width)
  let barrel = look.barrel.dropFirst(look.lip.map { $0.points - 1 } ?? 0)
  func panel(_ drawn: Outline, turn index: Int, lean: Double, x: Double, width: Double) -> Geometry {
    let outline = drawn.map { point -> SIMD2<Double> in
      let turn = lean * (point.y - 0.13) / 0.08
      return SIMD2(point.x * cos(turn) - point.y * sin(turn), point.x * sin(turn) + point.y * cos(turn)) * scale
    }
    let geometry = createSidePanel(outline, x: x, width: width, bevel: 0.004)
    if look.dish != 0 {
      let position = geometry.position.array
      for corner in stride(from: 0, to: position.count, by: 3) {
        geometry.position.array[corner] -= Float(look.dish * wide) * (1 - position[corner + 1] / Float(look.rimRadius))
      }
    }
    return geometry.rotateX(Double(index) / Double(look.spokes) * .pi * 2)
  }
  let leans = look.crossing == 0 ? [0] : [look.crossing, -look.crossing]
  let spokes = (0..<look.spokes).flatMap { index in
    leans.flatMap { lean in
      [panel(look.spoke, turn: index, lean: lean, x: look.spokeFace.x * wide, width: look.spokeFace.depth)]
        + look.ribs.map { panel($0, turn: index, lean: lean, x: look.spokeFace.x * wide + look.spokeFace.depth / 2, width: 0.012) }
    }
  }
  return mergeGeometries([createRevolved(barrel.reversed().map { SIMD2($0.x * scale, $0.y * wide) }, 64), createRevolved(look.hub.map { SIMD2($0.x * scale, $0.y * wide) }, 32)] + spokes)
}

/// Everything in bare metal: the brake disc, and the lip and bolts of a rim that has them.
private func buildMetal(_ look: WheelLook) -> Geometry {
  let (scale, wide) = (look.rimRadius / DRAWN.rim, look.width / DRAWN.width)
  let lip = look.lip.map { createRevolved(look.barrel.prefix($0.points).reversed().map { SIMD2($0.x * scale, $0.y * wide) }, 64) }
  let bolts = look.bolts.flatMap { ring in
    (0..<ring.count).map { index in
      createCylinder(top: ring.size, bottom: ring.size, height: 0.014, sides: 6).rotateX(.pi / 2).rotateY(.pi / 2)
        .translate(ring.x * wide, ring.out * scale, 0).rotateX((Double(index) + 0.5) / Double(ring.count) * .pi * 2)
    }
  }
  let disc = createCylinder(top: 0.165 * scale, bottom: 0.165 * scale, height: 0.024, sides: 48).rotateX(.pi / 2).rotateY(.pi / 2).translate(look.brake.x, 0, 0)
  if lip == nil && bolts.isEmpty { return disc }
  return mergeGeometries([disc] + (lip.map { [creaseNormals($0, 0.6)] } ?? []) + bolts)
}

struct WheelParts {
  let spinning: [Mesh]
  let fixed: [Mesh]
}

func createWheels(_ look: WheelLook) -> (Double) -> WheelParts {
  let rubber = StandardMaterial {
    $0.color = Color(hex: 0x0d0e10)
    $0.roughness = 0.92
  }
  let alloy = StandardMaterial {
    $0.color = Color(hex: look.color)
    $0.roughness = look.roughness
    $0.metalness = look.metalness
    $0.isDoubleSided = true
  }
  let steel = StandardMaterial {
    $0.color = Color(hex: look.lip?.color ?? 0x8d8a86)
    $0.roughness = 0.35
    $0.metalness = 0.9
    $0.isDoubleSided = look.lip != nil
  }
  let caliper = StandardMaterial {
    $0.color = Color(hex: look.caliper)
    $0.roughness = 0.6
  }
  let label = StandardMaterial {
    $0.map = paintSidewall(look)
    $0.isTransparent = true
    $0.writesDepth = false
    $0.roughness = 0.8
    $0.polygonOffset = -2
  }

  let scale = look.rimRadius / DRAWN.rim
  let tyre = buildTyre(look)
  let rim = buildRim(look)
  let metal = buildMetal(look)
  let grip = createSidePanel(smoothOutline([[-0.05, 0.09], [0.05, 0.09], [0.075, 0.17], [-0.075, 0.17]], 6).map { $0 * scale }, x: look.brake.x + 0.002, width: look.brake.width, bevel: 0.008)
  let lettering = createPlane(width: (look.radius + 0.005) * 2, height: (look.radius + 0.005) * 2).rotateY(.pi / 2).translate(look.width / 2 + 0.003, 0, 0)

  return { side in
    let face = { (geometry: Geometry) in side > 0 ? geometry : mergeGeometries([geometry]).rotateY(.pi) }
    let spinning = [Mesh(tyre, rubber), Mesh(face(rim), alloy), Mesh(face(metal), steel), Mesh(face(lettering), label)]
    let fixed = [Mesh(face(grip), caliper)]
    for mesh in spinning + fixed {
      mesh.receiveShadow = true
      mesh.castShadow = mesh.material === rubber
    }
    return WheelParts(spinning: spinning, fixed: fixed)
  }
}
