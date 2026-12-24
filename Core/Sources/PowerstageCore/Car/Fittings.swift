import CoreGraphics
import Foundation

private let SIDES = [1.0, -1.0]

private func paintSignature() -> Texture {
  let canvas = Canvas(width: 1024, height: 96)
  canvas.fillStyle = "#0c0d10"
  canvas.fillRect(0, 0, 1024, 96)
  canvas.setFont(.helveticaBold, 74)
  canvas.fillStyle = "#eceef0"
  canvas.fillText("Panasonic", 512, 50)
  return Texture(canvas.image, TextureOptions(isSrgb: true, anisotropy: 8))
}

private func paintMesh() -> Texture {
  let canvas = Canvas(width: 1024, height: 512)
  canvas.fillStyle = "#030304"
  canvas.fillRect(0, 0, 1024, 512)
  canvas.strokeStyle = "#4a4e55"
  canvas.lineWidth = 3
  for row in 0..<34 {
    for column in 0..<58 {
      let x = Double(column * 18 + (row % 2) * 9)
      let y = Double(row) * 15.6
      canvas.beginPath()
      for corner in 0...6 {
        let angle = Double(corner) * .pi / 3
        canvas.lineTo(x + sin(angle) * 10, y + cos(angle) * 10)
      }
      canvas.stroke()
    }
  }
  return Texture(canvas.image, TextureOptions(isSrgb: true, anisotropy: 8))
}

private func buildBlade(front: Double, rear: Double, y: Double, rise: Double, span: Double, drop: Double) -> Geometry {
  let chord = front - rear
  let section: Outline = [[0, 0], [0.04, 0.016], [0.3, 0.022], [0.7, rise * 0.55 + 0.012], [1, rise + 0.004], [1, rise - 0.004], [0.7, rise * 0.5 - 0.006], [0.3, -0.014], [0.04, -0.012], [0, 0]]
  let corner = 0.13
  return createGrid((0...40).map { step in
    let across = Double(step) / 40 * 2 - 1
    let excess = max(0, abs(across) * span - (span - corner))
    let bend = excess / corner
    let dip = -drop * (1 - max(0, 1 - bend * bend).squareRoot())
    return section.map { Vector3(across * span, y + dip + $0.y, front - $0.x * chord) }
  })
}

private func buildExhaustRing(_ side: Double) -> Geometry {
  createTube((0..<17).map { step in
    let angle = Double(step) / 8 * .pi
    return Vector3(side * 0.17 + cos(angle) * 0.088, 0.332 + sin(angle) * 0.088, -1.56)
  }, 0.008)
}

private func buildCanard(_ side: Double) -> Geometry {
  let edge: Outline = [[2.4, 0.0], [2.26, 0.01], [2.13, 0.06], [2.04, 0.15]]
  return createGrid(edge.map { point in [0.76, 0.84, 0.925].map { x in Vector3(side * x, point.y, point.x - (x - 0.76) * 0.5) } })
}

private func buildCarbon() -> [Geometry] {
  let splitter: Outline = [[-0.92, 1.99], [-0.92, 2.13], [-0.88, 2.24], [-0.78, 2.36], [-0.6, 2.47], [-0.35, 2.51], [0, 2.52], [0.35, 2.51], [0.6, 2.47], [0.78, 2.36], [0.88, 2.24], [0.92, 2.13], [0.92, 1.99]]
  let endplate: Outline = [[-0.93, 1.1], [-1.1, 1.165], [-1.32, 1.19], [-1.37, 1.245], [-1.6, 1.25], [-1.655, 1.2], [-1.65, 1.02], [-1.6, 0.9], [-1.32, 0.89], [-1.15, 0.96]]
  let strut: Outline = [[-1.0, 1.1], [-1.22, 1.15], [-1.36, 1.24], [-1.5, 1.24], [-1.42, 1.1], [-1.3, 0.96], [-1.12, 1.0]]
  var parts = [
    createFloorPanel(splitter, y: -0.055, height: 0.03, bevel: 0.006),
    createFloorPanel([[-0.91, -1.36], [0.91, -1.36], [0.9, -1.5], [0.78, -1.64], [0.4, -1.7], [-0.4, -1.7], [-0.78, -1.64], [-0.9, -1.5]], y: 0.185, height: 0.014, bevel: 0.005),
    createFloorPanel([[-0.86, 1.1], [0.86, 1.1], [0.86, -0.55], [-0.86, -0.55]], y: -0.02, height: 0.03, bevel: 0.004),
    buildBlade(front: -1.27, rear: -1.66, y: 1.215, rise: 0.045, span: 0.795, drop: 0.12),
    buildBlade(front: -1.3, rear: -1.6, y: 0.965, rise: 0.075, span: 0.7, drop: 0),
    createBox(1.36, 0.095, 0.012).translate(0, 1.218, -1.655),
    createBox(1.2, 0.012, 0.16).translate(0, 0.432, -1.57),
    createBox(0.94, 0.012, 0.1).translate(0, 0.232, -1.57),
    createBox(0.03, 0.2, 0.12).translate(0, 0.33, -1.585),
  ]
  parts += SIDES.map(buildExhaustRing)
  parts += SIDES.map(buildCanard)
  for side in SIDES {
    parts += [
      createSidePanel(endplate, x: side * 0.79, width: 0.014, bevel: 0.004),
      createSidePanel(strut, x: side * 0.33, width: 0.016, bevel: 0.004),
      createSidePanel([[1.12, 0.045], [1.12, -0.02], [-0.55, -0.02], [-0.55, 0.045]], x: side * 0.87, width: 0.07, bevel: 0.012),
      createSidePanel([[1.05, 0.8], [1.07, 0.9], [1.05, 0.925], [0.99, 0.93], [0.975, 0.91], [0.975, 0.81], [1.0, 0.79]], x: side * 0.92, width: 0.085, bevel: 0.012),
      createTube([Vector3(side * 0.7, 0.79, 0.99), Vector3(side * 0.78, 0.83, 0.99), Vector3(side * 0.87, 0.86, 1.0)], 0.013),
    ]
  }
  parts += [-0.5, -0.25, 0, 0.25, 0.5].map { createSidePanel([[-1.25, 0.14], [-1.62, 0.2], [-1.6, 0.06], [-1.3, 0.04]], x: $0, width: 0.012, bevel: 0.003) }
  parts += [-0.17, 0.17].map { createBox(0.014, 0.25, 0.03).translate($0 * 2, 0.15, 2.36) }
  parts.append(createTube([Vector3(0, 1.24, -0.3), Vector3(0, 1.34, -0.33), Vector3(0, 1.44, -0.36)], 0.004))
  return parts
}

private func buildLiner(z: Double, y: Double, radius: Double, side: Double) -> Geometry {
  createGrid((0..<25).map { step in
    let angle = -0.35 + Double(step) / 24 * (.pi + 0.7)
    return [0.5, 0.925].map { Vector3(side * $0, y + sin(angle) * radius * 1.01, z + cos(angle) * radius * 1.01) }
  })
}

private func buildCabin() -> [Geometry] {
  let seat: Outline = [[0.1, 0.12], [0.1, 0.28], [-0.22, 0.24], [-0.42, 0.88], [-0.52, 0.88], [-0.4, 0.12]]
  let liners = WHEEL_ARCHES.flatMap { arch in SIDES.map { buildLiner(z: arch.z, y: arch.y, radius: arch.radius, side: $0) } }
  let walls = WHEEL_ARCHES.flatMap { arch in SIDES.map { createBox(0.02, 0.62, 0.82).translate($0 * 0.5, 0.28, arch.z) } }
  let interior = [
    createBox(1.6, 0.03, 2.6).translate(0, 0.04, 0.1),
    createBox(1.44, 0.2, 0.42).translate(0, 0.68, 0.95),
    createBox(1.3, 0.7, 0.03).translate(0, 0.42, -0.95),
  ]
  return liners + walls + interior + SIDES.map { createSidePanel(seat, x: $0 * 0.36, width: 0.46, bevel: 0.03) }
}

private func buildCage() -> [Geometry] {
  let hoops = SIDES.flatMap { side in
    [
      createTube([Vector3(side * 0.64, 0.1, 0.92), Vector3(side * 0.6, 0.74, 0.88), Vector3(side * 0.47, 1.06, 0.48), Vector3(side * 0.46, 1.12, -0.1), Vector3(side * 0.45, 1.07, -0.6), Vector3(side * 0.5, 0.6, -0.96)], 0.02),
      createTube([Vector3(side * 0.68, 0.1, -0.08), Vector3(side * 0.6, 0.8, -0.08), Vector3(side * 0.46, 1.12, -0.08)], 0.02),
      createTube([Vector3(side * 0.46, 1.1, -0.1), Vector3(side * -0.45, 0.4, -0.85)], 0.018),
    ]
  }
  return hoops + [
    createTube([Vector3(-0.46, 1.12, -0.08), Vector3(0.46, 1.12, -0.08)], 0.02),
    createTube([Vector3(-0.47, 1.06, 0.48), Vector3(0.47, 1.06, 0.48)], 0.018),
  ]
}

private func buildEmblemRing(_ radiusX: Double, _ radiusY: Double, lift: Double) -> Geometry {
  createTube((0..<13).map { step in
    let angle = Double(step) / 6 * .pi
    return Vector3(cos(angle) * radiusX, sin(angle) * radiusY + lift, 0)
  }, 0.006)
}

func createFittings() -> [Mesh] {
  let carbon = StandardMaterial {
    $0.color = Color(hex: 0x0e0f12)
    $0.roughness = 0.6
    $0.isDoubleSided = true
  }
  let cabin = StandardMaterial {
    $0.color = Color(hex: 0x0b0c0e)
    $0.roughness = 0.9
    $0.isDoubleSided = true
  }
  let cage = StandardMaterial {
    $0.color = Color(hex: 0x9ba0a6)
    $0.roughness = 0.5
  }
  let sign = StandardMaterial {
    $0.map = paintSignature()
    $0.roughness = 0.4
  }
  let mesh = StandardMaterial {
    $0.map = paintMesh()
    $0.roughness = 0.6
  }
  let chrome = StandardMaterial {
    $0.color = Color(hex: 0xb8bcc2)
    $0.roughness = 0.22
    $0.metalness = 1
    $0.isDoubleSided = true
  }
  let badge = mergeGeometries([buildEmblemRing(0.075, 0.05, lift: 0), buildEmblemRing(0.03, 0.048, lift: 0), buildEmblemRing(0.055, 0.02, lift: 0.02)])

  return [
    Mesh(mergeGeometries(buildCarbon()), carbon),
    Mesh(mergeGeometries(buildCabin()), cabin),
    Mesh(mergeGeometries(buildCage()), cage),
    Mesh(createPlane(width: 0.95, height: 0.089).rotateY(.pi).translate(0, 1.218, -1.663), sign),
    Mesh(createPlane(width: 1.12, height: 0.27).translate(0, 0.15, 2.34), mesh),
    Mesh(createPlane(width: 1.2, height: 0.24).rotateY(.pi).translate(0, 0.33, -1.53), mesh),
    Mesh(mergeGeometries([badge]).rotateX(-0.42).translate(0, 0.415, 2.395), chrome),
    Mesh(mergeGeometries([badge]).rotateY(.pi).translate(0, 0.795, -1.478), chrome),
    Mesh(createCylinder(top: 0.045, bottom: 0.045, height: 0.2, sides: 24, isOpen: true).rotateX(.pi / 2).translate(-0.52, 0.17, -1.58), chrome),
  ]
}
