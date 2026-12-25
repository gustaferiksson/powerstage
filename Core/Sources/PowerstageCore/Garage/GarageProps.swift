import Foundation
import simd

struct GarageBuckets {
  var overheadSteel: [Geometry] = []
  var darkSteel: [Geometry] = []
  var rollerDoor: [Geometry] = []
  var tubes: [Geometry] = []
  var wood: [Geometry] = []
  var toolBoard: [Geometry] = []
  var rallyRed: [Geometry] = []
  var chrome: [Geometry] = []
  var rubber: [Geometry] = []
  var alloyRim: [Geometry] = []
  var safetyYellow: [Geometry] = []
  var darkRubber: [Geometry] = []
  var workshopBlue: [Geometry] = []
  var partsBoxes: [Geometry] = []
  var gaugeSign: [Geometry] = []
}

private func placed(_ geometry: Geometry, at position: Vector3, yaw: Double = 0, pitch: Double = 0, roll: Double = 0) -> Geometry {
  if pitch != 0 { geometry.rotateX(pitch) }
  if roll != 0 { geometry.rotateY(.pi / 2).rotateX(roll).rotateY(-.pi / 2) }
  if yaw != 0 { geometry.rotateY(yaw) }
  return geometry.translate(position.x, position.y, position.z)
}

private func buildRallyTyre(radius: Double = 0.325, width: Double = 0.245, rimRadius: Double = 0.195) -> Geometry {
  let half = width * 0.5
  let profile: Outline = [
    [rimRadius, -half * 0.72], [rimRadius + 0.015, -half * 0.92], [rimRadius + 0.055, -half],
    [radius - 0.025, -half * 0.96], [radius - 0.005, -half * 0.8], [radius, -half * 0.45],
    [radius - 0.004, -half * 0.38], [radius, -half * 0.3], [radius, half * 0.3],
    [radius - 0.004, half * 0.38], [radius, half * 0.45], [radius - 0.005, half * 0.8],
    [radius - 0.025, half * 0.96], [rimRadius + 0.055, half], [rimRadius + 0.015, half * 0.92],
    [rimRadius, half * 0.72],
  ]
  let carcass = createRevolved(profile.reversed(), 30)
  let blockCount = 22
  var parts = [carcass]
  for side in [-1.0, 1.0] {
    for index in 0..<blockCount {
      let angle = (Double(index) + (side > 0 ? 0.5 : 0)) / Double(blockCount) * .pi * 2
      let block = createBox(0.055, 0.014, 0.036)
        .translate(side * (half * 0.58), radius + 0.003, 0)
        .rotateX(angle)
      parts.append(block)
    }
  }
  return mergeGeometries(parts)
}

private func buildRallyRim(rimRadius: Double = 0.195, width: Double = 0.21) -> Geometry {
  let barrel: Outline = [
    [rimRadius + 0.004, width * 0.48], [rimRadius - 0.012, width * 0.4],
    [rimRadius - 0.016, -width * 0.42], [rimRadius + 0.004, -width * 0.48],
  ]
  let hub: Outline = [
    [0, width * 0.36], [0.058, width * 0.34], [0.064, width * 0.2], [0.064, -width * 0.25],
  ]
  var parts = [createRevolved(barrel.reversed(), 24), createRevolved(hub, 14)]
  for spoke in 0..<6 {
    let angle = Double(spoke) / 6 * .pi * 2
    let arm = createBox(0.024, rimRadius - 0.038, 0.032)
      .translate(width * 0.31, (rimRadius + 0.04) * 0.5, 0)
      .rotateX(angle)
    parts.append(arm)
  }
  return mergeGeometries(parts)
}

private func buildStructure(into b: inout GarageBuckets) {
  let (left, right, back, front, height) = GARAGE_BOUNDS

  let backColumns = [left + 0.16, -4.24, 1.54, right - 0.16]
  for x in backColumns {
    b.overheadSteel.append(createBox(0.18, height, 0.04).translate(x, height * 0.5, back + 0.02))
    b.overheadSteel.append(createBox(0.18, height, 0.04).translate(x, height * 0.5, back + 0.2))
    b.overheadSteel.append(createBox(0.035, height, 0.16).translate(x, height * 0.5, back + 0.11))
  }
  for z in [-1.2, 2.8, 6.6] {
    for (x, inward) in [(left + 0.11, 1.0), (right - 0.11, -1.0)] {
      b.overheadSteel.append(createBox(0.2, height, 0.18).translate(x, height * 0.5, z))
      b.overheadSteel.append(createBox(0.26, 0.08, 0.26).translate(x + inward * 0.02, 0.04, z))
    }
  }

  let spanX = right - left
  let midX = (left + right) * 0.5
  let spanZ = front - back
  let midZ = (back + front) * 0.5
  for z in [back + 0.14, -1.2, 2.8, 6.6] {
    b.overheadSteel.append(createBox(spanX, 0.26, 0.045).translate(midX, height - 0.18, z))
    b.overheadSteel.append(createBox(spanX, 0.035, 0.18).translate(midX, height - 0.31, z))
    b.overheadSteel.append(createBox(spanX, 0.035, 0.18).translate(midX, height - 0.04, z))
  }
  for x in stride(from: left + 1.4, through: right - 1.2, by: 2.2) {
    b.overheadSteel.append(createBox(0.08, 0.11, spanZ).translate(x, height - 0.08, midZ))
  }

  for fixture in GARAGE_FIXTURES.dropLast() {
    let isAlongZ = fixture.size.y > fixture.size.x
    let (fx, fy, fz) = (fixture.centre.x, fixture.centre.y, fixture.centre.z)
    let (w, d) = (fixture.size.x, fixture.size.y)
    let rodLen = height - 0.12 - (fy + 0.09)
    b.overheadSteel.append(createBox(w + 0.06, 0.05, d + 0.06).translate(fx, fy + 0.075, fz))
    b.overheadSteel.append(createBox(isAlongZ ? 0.02 : w + 0.06, 0.06, isAlongZ ? d + 0.06 : 0.02).translate(fx - (isAlongZ ? w * 0.5 + 0.02 : 0), fy + 0.03, fz - (isAlongZ ? 0 : d * 0.5 + 0.02)))
    b.overheadSteel.append(createBox(isAlongZ ? 0.02 : w + 0.06, 0.06, isAlongZ ? d + 0.06 : 0.02).translate(fx + (isAlongZ ? w * 0.5 + 0.02 : 0), fy + 0.03, fz + (isAlongZ ? 0 : d * 0.5 + 0.02)))
    for end in [-0.72, 0.72] {
      let rx = fx + (isAlongZ ? 0 : end)
      let rz = fz + (isAlongZ ? end : 0)
      b.overheadSteel.append(createCylinder(top: 0.008, bottom: 0.008, height: rodLen, sides: 6).translate(rx, fy + 0.09 + rodLen * 0.5, rz))
    }
    for offset in [-0.065, 0.065] {
      let tube = createCylinder(top: 0.02, bottom: 0.02, height: max(w, d) - 0.06, sides: 10)
      if isAlongZ {
        b.tubes.append(tube.rotateX(.pi / 2).translate(fx + offset, fy, fz))
      } else {
        b.tubes.append(tube.rotateX(.pi / 2).rotateY(.pi / 2).translate(fx, fy, fz + offset))
      }
    }
  }
}

private func buildRollerDoor(into b: inout GarageBuckets) {
  let (doorLeft, doorRight, doorTop) = (-7.4, -4.4, 3.08)
  let doorWidth = doorRight - doorLeft
  let doorCentreX = (doorLeft + doorRight) * 0.5
  let wallZ = GARAGE_BOUNDS.back

  b.overheadSteel.append(createBox(0.1, doorTop + 0.06, 0.14).translate(doorLeft - 0.05, doorTop * 0.5, wallZ + 0.08))
  b.overheadSteel.append(createBox(0.1, doorTop + 0.06, 0.14).translate(doorRight + 0.05, doorTop * 0.5, wallZ + 0.08))
  b.overheadSteel.append(createBox(doorWidth + 0.28, 0.42, 0.42).translate(doorCentreX, doorTop + 0.21, wallZ + 0.21))
  b.darkSteel.append(createBox(doorWidth + 0.16, 0.05, 0.06).translate(doorCentreX, 0.06, wallZ + 0.13))
  b.darkRubber.append(createBox(doorWidth, 0.045, 0.04).translate(doorCentreX, 0.022, wallZ + 0.11))
  b.chrome.append(createBox(0.22, 0.022, 0.045).translate(doorCentreX, 0.28, wallZ + 0.145))

  let curtain = createPlane(width: doorWidth, height: doorTop, columns: 1, rows: 52)
  let pos = curtain.position
  for vertex in 0..<pos.count {
    var pt = pos.vector(vertex)
    let rib = sin((pt.y + doorTop * 0.5) / doorTop * 26 * .pi * 2)
    pt.z += rib * 0.011
    pos.set(vertex, pt)
  }
  curtain.computeVertexNormals()
  b.rollerDoor.append(curtain.translate(doorCentreX, doorTop * 0.5, wallZ + 0.085))

  b.darkSteel.append(createBox(0.12, 0.24, 0.08).translate(doorRight + 0.2, 1.38, wallZ + 0.24))
  b.overheadSteel.append(createCylinder(top: 0.012, bottom: 0.012, height: 2.75, sides: 6).translate(doorRight + 0.2, 2.86, wallZ + 0.22))
  let panel = createPlane(width: 0.09, height: 0.19)
  let uv = panel.uv
  for index in 0..<uv.count { uv.array[index * 2] = 0.54 + uv.array[index * 2] * 0.42 }
  b.gaugeSign.append(panel.translate(doorRight + 0.2, 1.38, wallZ + 0.282))

  for bx in [doorLeft - 0.14, doorRight + 0.14] {
    b.darkSteel.append(createBox(0.22, 0.02, 0.22).translate(bx, 0.01, wallZ + 0.34))
    b.safetyYellow.append(createCylinder(top: 0.062, bottom: 0.062, height: 0.84, sides: 14).translate(bx, 0.44, wallZ + 0.34))
    b.darkRubber.append(createCylinder(top: 0.065, bottom: 0.065, height: 0.09, sides: 14).translate(bx, 0.68, wallZ + 0.34))
    b.darkRubber.append(createCylinder(top: 0.065, bottom: 0.065, height: 0.09, sides: 14).translate(bx, 0.38, wallZ + 0.34))
  }
}

private func buildWorkbench(into b: inout GarageBuckets) {
  let (cx, wallZ) = (-2.45, GARAGE_BOUNDS.back)
  let (width, depth, topY) = (2.06, 0.74, 0.9)
  let cz = wallZ + depth * 0.5 + 0.04

  for sx in [-1.0, 1.0] {
    let lx = cx + sx * (width * 0.5 - 0.06)
    for sz in [-1.0, 1.0] {
      let lz = cz + sz * (depth * 0.5 - 0.06)
      b.darkSteel.append(createBox(0.055, topY - 0.05, 0.055).translate(lx, (topY - 0.05) * 0.5, lz))
    }
    b.darkSteel.append(createBox(0.05, 0.05, depth - 0.12).translate(lx, 0.22, cz))
    b.darkSteel.append(createBox(0.05, 0.05, depth - 0.12).translate(lx, topY - 0.08, cz))
  }
  b.darkSteel.append(createBox(width - 0.12, 0.05, 0.05).translate(cx, 0.22, cz - depth * 0.5 + 0.06))
  b.darkSteel.append(createBox(width - 0.12, 0.05, 0.05).translate(cx, 0.22, cz + depth * 0.5 - 0.06))
  b.darkSteel.append(createBox(width - 0.12, 0.055, 0.05).translate(cx, topY - 0.08, cz + depth * 0.5 - 0.06))
  b.rallyRed.append(createBox(0.76, 0.13, depth - 0.14).translate(cx - 0.45, topY - 0.13, cz))
  b.chrome.append(createBox(0.28, 0.016, 0.02).translate(cx - 0.45, topY - 0.11, cz + depth * 0.5 - 0.05))

  b.wood.append(createBox(width, 0.058, depth).translate(cx, topY - 0.029, cz))
  b.wood.append(createBox(width - 0.14, 0.03, depth - 0.14).translate(cx, 0.255, cz))

  let (vx, vz) = (cx + 0.8, cz + 0.26)
  b.workshopBlue.append(createBox(0.14, 0.12, 0.22).translate(vx, topY + 0.06, vz))
  b.workshopBlue.append(createBox(0.14, 0.11, 0.06).translate(vx, topY + 0.095, vz + 0.14))
  b.darkRubber.append(createBox(0.145, 0.03, 0.025).translate(vx, topY + 0.13, vz + 0.105))
  b.darkRubber.append(createBox(0.145, 0.03, 0.025).translate(vx, topY + 0.13, vz + 0.06))
  b.chrome.append(createCylinder(top: 0.012, bottom: 0.012, height: 0.24, sides: 8).rotateX(.pi / 2).rotateY(.pi / 2).translate(vx, topY + 0.055, vz + 0.21))

  b.chrome.append(createCylinder(top: 0.16, bottom: 0.16, height: 0.028, sides: 24).translate(cx - 0.42, topY + 0.014, cz + 0.06))
  b.darkSteel.append(createCylinder(top: 0.075, bottom: 0.075, height: 0.048, sides: 18).translate(cx - 0.42, topY + 0.024, cz + 0.06))
  b.rallyRed.append(createBox(0.11, 0.065, 0.09).translate(cx - 0.2, topY + 0.032, cz + 0.12))
  b.safetyYellow.append(createBox(0.09, 0.22, 0.06).translate(cx - 0.82, topY + 0.11, cz - 0.14))
  b.workshopBlue.append(createBox(0.09, 0.2, 0.06).translate(cx - 0.7, topY + 0.1, cz - 0.16))
  b.rallyRed.append(createBox(0.46, 0.19, 0.22).translate(cx + 0.28, topY + 0.095, cz - 0.15))
  b.darkSteel.append(createBox(0.465, 0.022, 0.225).translate(cx + 0.28, topY + 0.15, cz - 0.15))
  b.chrome.append(createBox(0.18, 0.018, 0.02).translate(cx + 0.28, topY + 0.21, cz - 0.15))
  b.darkRubber.append(createCylinder(top: 0.24, bottom: 0.2, height: 0.11, sides: 20).translate(cx - 0.52, 0.325, cz))
  b.partsBoxes.append(createBox(0.42, 0.28, 0.34).translate(cx + 0.32, 0.41, cz))

  let boardZ = wallZ + 0.04
  b.darkSteel.append(createBox(2.0, 0.98, 0.032).translate(cx, 1.56, boardZ - 0.008))
  b.toolBoard.append(createPlane(width: 1.94, height: 0.92).translate(cx, 1.56, boardZ + 0.01))

  for index in 0..<8 {
    let wx = cx - 0.79 + Double(index) * 0.078
    let len = 0.38 - Double(index) * 0.024
    b.chrome.append(createBox(0.016, len, 0.008).translate(wx, 1.88 - len * 0.5, boardZ + 0.024))
    b.chrome.append(createCylinder(top: 0.02 - Double(index) * 0.001, bottom: 0.02 - Double(index) * 0.001, height: 0.01, sides: 10).rotateX(.pi / 2).translate(wx, 1.88, boardZ + 0.024))
  }
  for index in 0..<5 {
    let sx = cx - 0.08 + Double(index) * 0.07
    let handle = createCylinder(top: 0.014, bottom: 0.012, height: 0.1, sides: 8).translate(sx, 1.82, boardZ + 0.026)
    if index % 2 == 0 { b.rallyRed.append(handle) } else { b.safetyYellow.append(handle) }
    b.chrome.append(createCylinder(top: 0.004, bottom: 0.003, height: 0.2, sides: 6).translate(sx, 1.67, boardZ + 0.026))
  }
  b.wood.append(createCylinder(top: 0.013, bottom: 0.011, height: 0.26, sides: 8).translate(cx + 0.32, 1.72, boardZ + 0.026))
  b.darkRubber.append(createCylinder(top: 0.032, bottom: 0.032, height: 0.09, sides: 10).rotateX(.pi / 2).rotateY(.pi / 2).translate(cx + 0.32, 1.86, boardZ + 0.03))
  b.chrome.append(createCylinder(top: 0.011, bottom: 0.011, height: 0.52, sides: 8).rotateX(.pi / 2).rotateY(.pi / 2).translate(cx - 0.44, 1.24, boardZ + 0.028))
  b.darkRubber.append(createCylinder(top: 0.016, bottom: 0.016, height: 0.14, sides: 8).rotateX(.pi / 2).rotateY(.pi / 2).translate(cx - 0.64, 1.24, boardZ + 0.028))

  b.overheadSteel.append(createBox(1.96, 0.05, 0.24).translate(cx, 2.13, wallZ + 0.14))
  b.tubes.append(createCylinder(top: 0.016, bottom: 0.016, height: 1.8, sides: 10).rotateX(.pi / 2).rotateY(.pi / 2).translate(cx, 2.08, wallZ + 0.22))
}

private func buildToolTrolley(into b: inout GarageBuckets) {
  let (width, depth, bodyH, casterH) = (0.76, 0.48, 0.84, 0.12)
  let base = Vector3(-0.96, 0, -4.08)
  let yaw = 0.26
  func add(_ geom: Geometry) -> Geometry { placed(geom, at: base, yaw: yaw) }

  for sx in [-1.0, 1.0] {
    for sz in [-1.0, 1.0] {
      let (wx, wz) = (sx * (width * 0.5 - 0.08), sz * (depth * 0.5 - 0.08))
      b.darkRubber.append(add(createCylinder(top: 0.055, bottom: 0.055, height: 0.036, sides: 14).rotateX(.pi / 2).rotateY(.pi / 2).translate(wx, 0.055, wz)))
      b.darkSteel.append(add(createBox(0.05, 0.065, 0.065).translate(wx, 0.09, wz)))
    }
  }

  b.rallyRed.append(add(createBox(width, bodyH, depth).translate(0, casterH + bodyH * 0.5, 0)))

  let drawers: [(y: Double, h: Double)] = [
    (0.17, 0.085), (0.27, 0.085), (0.37, 0.085), (0.485, 0.115), (0.615, 0.115), (0.77, 0.16),
  ]
  for drawer in drawers {
    let dy = casterH + bodyH - drawer.y + 0.04
    b.rallyRed.append(add(createBox(width - 0.08, drawer.h - 0.012, 0.022).translate(0, dy, depth * 0.5 + 0.011)))
    b.chrome.append(add(createBox(width - 0.12, 0.018, 0.02).translate(0, dy + drawer.h * 0.28, depth * 0.5 + 0.026)))
  }

  b.darkRubber.append(add(createBox(width + 0.01, 0.024, depth + 0.01).translate(0, casterH + bodyH + 0.012, 0)))
  b.chrome.append(add(createCylinder(top: 0.014, bottom: 0.014, height: depth - 0.1, sides: 8).rotateX(.pi / 2).translate(-width * 0.5 - 0.065, casterH + bodyH - 0.08, 0)))
  for sz in [-1.0, 1.0] {
    b.chrome.append(add(createBox(0.07, 0.022, 0.022).translate(-width * 0.5 - 0.032, casterH + bodyH - 0.08, sz * (depth * 0.5 - 0.07))))
  }
  b.chrome.append(add(createBox(0.28, 0.016, 0.022).rotateY(0.35).translate(-0.1, casterH + bodyH + 0.032, 0.04)))
  b.workshopBlue.append(add(createBox(0.24, 0.032, 0.14).translate(0.18, casterH + bodyH + 0.04, -0.05)))
}

private func buildAirCompressor(into b: inout GarageBuckets) {
  let base = Vector3(-4.18, 0, -3.82)
  let yaw = 0.48
  func add(_ geom: Geometry) -> Geometry { placed(geom, at: base, yaw: yaw) }

  let tankY = 0.27
  let dome: Outline = (0...12).map { step in
    let t = Double(step) / 12 * .pi
    let r = sin(t) * 0.145
    let halfLen = 0.3
    let x = cos(t) > 0 ? halfLen + cos(t) * 0.08 : -halfLen + cos(t) * 0.08
    return SIMD2(max(0.002, r), x)
  }
  b.rallyRed.append(add(createRevolved(dome, 20).translate(0, tankY, 0)))

  for sz in [-0.17, 0.17] {
    b.darkRubber.append(add(createCylinder(top: 0.105, bottom: 0.105, height: 0.04, sides: 16).rotateX(.pi / 2).translate(-0.22, 0.105, sz)))
    b.safetyYellow.append(add(createCylinder(top: 0.042, bottom: 0.042, height: 0.044, sides: 12).rotateX(.pi / 2).translate(-0.22, 0.105, sz)))
  }
  b.darkSteel.append(add(createCylinder(top: 0.012, bottom: 0.012, height: 0.38, sides: 8).rotateX(.pi / 2).translate(-0.22, 0.105, 0)))
  b.darkSteel.append(add(createBox(0.08, 0.06, 0.22).translate(-0.22, 0.13, 0)))
  b.darkRubber.append(add(createCylinder(top: 0.025, bottom: 0.03, height: 0.125, sides: 10).translate(0.24, 0.062, -0.1)))
  b.darkRubber.append(add(createCylinder(top: 0.025, bottom: 0.03, height: 0.125, sides: 10).translate(0.24, 0.062, 0.1)))

  b.darkSteel.append(add(createBox(0.46, 0.025, 0.22).translate(-0.02, tankY + 0.155, 0)))
  b.workshopBlue.append(add(createCylinder(top: 0.088, bottom: 0.088, height: 0.24, sides: 16).rotateX(.pi / 2).rotateY(.pi / 2).translate(-0.12, tankY + 0.255, 0)))
  b.chrome.append(add(createBox(0.11, 0.18, 0.12).translate(0.1, tankY + 0.255, 0)))
  for fin in 0..<5 {
    b.chrome.append(add(createBox(0.14, 0.012, 0.145).translate(0.1, tankY + 0.2 + Double(fin) * 0.03, 0)))
  }
  b.darkRubber.append(add(createCylinder(top: 0.042, bottom: 0.042, height: 0.06, sides: 12).translate(0.1, tankY + 0.375, 0)))
  b.darkSteel.append(add(createBox(0.08, 0.11, 0.08).translate(0.24, tankY + 0.21, 0)))

  b.chrome.append(add(createCylinder(top: 0.04, bottom: 0.04, height: 0.03, sides: 14).rotateX(.pi / 2).translate(0.24, tankY + 0.29, 0.032)))
  let dial = createPlane(width: 0.072, height: 0.072)
  let uv = dial.uv
  for index in 0..<uv.count { uv.array[index * 2] *= 0.48 }
  b.gaugeSign.append(add(dial.translate(0.24, tankY + 0.29, 0.049)))

  b.darkSteel.append(add(createTube([
    Vector3(0.32, tankY + 0.05, -0.1), Vector3(0.48, tankY + 0.18, -0.1),
    Vector3(0.48, tankY + 0.18, 0.1), Vector3(0.32, tankY + 0.05, 0.1),
  ], 0.013)))

  let hosePoints: [Vector3] = (0...44).map { step in
    let angle = Double(step) / 44 * .pi * 6.5
    let radius = 0.16 + 0.045 * Double(step) / 44
    return Vector3(0.36 + cos(angle) * radius, 0.015 + Double(step) * 0.0018, 0.36 + sin(angle) * radius)
  }
  b.safetyYellow.append(add(createTube(hosePoints, 0.009)))
}

private func buildJerryCan(into b: inout GarageBuckets, at position: Vector3, yaw: Double, isBlue: Bool = false) {
  let (w, h, d) = (0.34, 0.46, 0.165)
  func add(_ geom: Geometry) -> Geometry { placed(geom, at: position, yaw: yaw) }
  var body = [
    createBox(w, h - 0.07, d).translate(0, (h - 0.07) * 0.5, 0),
    createBox(w * 0.9, 0.03, d * 0.9).translate(0, h - 0.055, 0),
    createBox(w * 0.68, 0.022, 0.022).translate(-0.02, h - 0.012, 0),
    createBox(w * 0.68, 0.022, 0.022).translate(-0.02, h - 0.012, -0.052),
    createBox(w * 0.68, 0.022, 0.022).translate(-0.02, h - 0.012, 0.052),
    createBox(0.024, 0.055, d * 0.78).translate(-w * 0.35, h - 0.032, 0),
    createBox(0.024, 0.055, d * 0.78).translate(w * 0.31, h - 0.032, 0),
  ]
  for sz in [-1.0, 1.0] {
    for tilt in [-0.72, 0.72] {
      body.append(createBox(0.24, 0.022, 0.014).rotateX(.pi / 2).rotateY(tilt).rotateX(-.pi / 2).translate(0, 0.19, sz * (d * 0.5 + 0.004)))
    }
  }
  let merged = add(mergeGeometries(body))
  if isBlue { b.workshopBlue.append(merged) } else { b.rallyRed.append(merged) }
  b.darkRubber.append(add(createCylinder(top: 0.026, bottom: 0.03, height: 0.075, sides: 10).rotateX(0.35).translate(w * 0.34, h - 0.015, 0)))
  b.safetyYellow.append(add(createCylinder(top: 0.028, bottom: 0.028, height: 0.022, sides: 10).rotateX(0.35).translate(w * 0.34, h + 0.022, 0.015)))
}

private func buildShelvingRack(into b: inout GarageBuckets, at position: Vector3, yaw: Double, tyre: Geometry, rim: Geometry) {
  let (width, depth, height) = (1.72, 0.56, 2.22)
  func add(_ geom: Geometry) -> Geometry { placed(geom, at: position, yaw: yaw) }

  for sx in [-1.0, 1.0] {
    for sz in [-1.0, 1.0] {
      b.darkSteel.append(add(createBox(0.045, height, 0.045).translate(sx * (width * 0.5 - 0.022), height * 0.5, sz * (depth * 0.5 - 0.022))))
    }
    b.darkSteel.append(add(createBox(0.03, 0.035, depth).translate(sx * (width * 0.5 - 0.022), 0.5, 0)))
    b.darkSteel.append(add(createBox(0.03, 0.035, depth).translate(sx * (width * 0.5 - 0.022), 1.45, 0)))
  }

  let shelfYs = [0.16, 0.82, 1.48, 2.08]
  for y in shelfYs {
    b.darkSteel.append(add(createBox(width, 0.045, 0.032).translate(0, y, depth * 0.5 - 0.016)))
    b.darkSteel.append(add(createBox(width, 0.045, 0.032).translate(0, y, -depth * 0.5 + 0.016)))
    b.wood.append(add(createBox(width - 0.06, 0.026, depth - 0.05).translate(0, y + 0.012, 0)))
  }

  b.partsBoxes.append(add(createBox(0.46, 0.34, 0.4).translate(-0.5, 0.36, 0)))
  b.partsBoxes.append(add(createBox(0.38, 0.28, 0.36).translate(-0.02, 0.33, 0.02)))
  b.workshopBlue.append(add(createBox(0.24, 0.32, 0.16).translate(0.38, 0.35, 0.06)))
  b.safetyYellow.append(add(createBox(0.2, 0.3, 0.14).translate(0.62, 0.34, 0.04)))

  for (index, wx) in [-0.54, -0.24, 0.06].enumerated() {
    let rollSpin = Double(index) * 0.45
    let wheelYaw = index == 2 ? -0.35 : 0.0
    b.rubber.append(add(mergeGeometries([tyre]).rotateX(rollSpin).rotateY(wheelYaw).translate(wx, 0.845 + 0.31, 0.02)))
    b.alloyRim.append(add(mergeGeometries([rim]).rotateX(rollSpin).rotateY(wheelYaw).translate(wx, 0.845 + 0.31, 0.02)))
  }
  b.rallyRed.append(add(createBox(0.44, 0.21, 0.3).translate(0.54, 0.955, 0.02)))
  b.darkSteel.append(add(createBox(0.445, 0.024, 0.305).translate(0.54, 1.01, 0.02)))
  b.chrome.append(add(createBox(0.18, 0.018, 0.022).translate(0.54, 1.07, 0.02)))

  for sx in [-0.6, -0.42] {
    b.chrome.append(add(createCylinder(top: 0.016, bottom: 0.016, height: 0.48, sides: 10).translate(sx, 1.74, 0.04)))
    for coil in 0..<7 {
      b.safetyYellow.append(add(createCylinder(top: 0.044, bottom: 0.044, height: 0.016, sides: 12).translate(sx, 1.62 + Double(coil) * 0.036, 0.04)))
    }
  }
  for stack in 0..<3 {
    b.chrome.append(add(createCylinder(top: 0.145, bottom: 0.145, height: 0.026, sides: 20).translate(-0.1, 1.518 + Double(stack) * 0.03, 0.1)))
  }
  b.chrome.append(add(createCylinder(top: 0.065, bottom: 0.065, height: 0.36, sides: 16).rotateX(.pi / 2).rotateY(.pi / 2).translate(-0.1, 1.568, -0.14)))
  b.chrome.append(add(createCylinder(top: 0.024, bottom: 0.024, height: 0.16, sides: 12).rotateX(.pi / 2).rotateY(.pi / 2).translate(0.14, 1.568, -0.14)))
  for bx in [0.3, 0.58] {
    b.workshopBlue.append(add(createBox(0.23, 0.17, 0.24).translate(bx, 1.595, -0.02)))
    b.workshopBlue.append(add(createBox(0.23, 0.09, 0.12).translate(bx, 1.555, 0.14)))
    b.darkRubber.append(add(createBox(0.19, 0.075, 0.12).translate(bx, 1.635, 0.08)))
  }

  b.partsBoxes.append(add(createBox(0.5, 0.34, 0.42).translate(-0.46, 2.28, 0)))
  b.partsBoxes.append(add(createBox(0.44, 0.28, 0.38).translate(0.08, 2.25, 0.02)))
  b.darkRubber.append(add(createBox(0.46, 0.22, 0.36).translate(0.56, 2.22, 0)))
}

private func buildTyreStacksAndJack(into b: inout GarageBuckets, tyre: Geometry, rim: Geometry) {
  let stackBase = Vector3(1.24, 0, -3.28)
  let jitter: [(Double, Double, Double)] = [(0, 0, 0.2), (0.014, -0.008, 1.1), (-0.012, 0.01, 2.3), (0.018, 0.012, 0.7)]
  for (index, offset) in jitter.enumerated() {
    let flat = mergeGeometries([tyre])
      .rotateX(offset.2)
      .rotateY(.pi / 2)
      .rotateX(.pi / 2)
      .rotateY(.pi / 2)
    b.rubber.append(flat.translate(stackBase.x + offset.0, 0.125 + Double(index) * 0.246, stackBase.z + offset.1))
  }

  let leanPos = Vector3(0.84, 0.312, -3.08)
  b.rubber.append(placed(mergeGeometries([tyre]), at: leanPos, yaw: -1.18, pitch: 0, roll: 0.22))
  b.alloyRim.append(placed(mergeGeometries([rim]), at: leanPos, yaw: -1.18, pitch: 0, roll: 0.22))

  for index in 0..<3 {
    let flat = mergeGeometries([tyre]).rotateY(.pi / 2).rotateX(.pi / 2).rotateY(.pi / 2)
    b.rubber.append(flat.translate(-7.15 + Double(index % 2) * 0.015, 0.125 + Double(index) * 0.246, -1.1))
  }

  for (dz, isBlue) in [(1.22, true), (1.92, false)] {
    let drum = createCylinder(top: 0.29, bottom: 0.29, height: 0.88, sides: 20).translate(-7.26, 0.44, dz)
    if isBlue { b.workshopBlue.append(drum) } else { b.rallyRed.append(drum) }
    for ribY in [0.28, 0.6] {
      b.darkSteel.append(createCylinder(top: 0.298, bottom: 0.298, height: 0.025, sides: 20).translate(-7.26, ribY, dz))
    }
    b.chrome.append(createCylinder(top: 0.028, bottom: 0.028, height: 0.03, sides: 10).translate(-7.15, 0.895, dz + 0.08))
  }

  let jackPos = Vector3(-1.62, 0, -3.52)
  let jackYaw = 0.55
  b.rallyRed.append(placed(createBox(0.32, 0.09, 0.68).translate(0, 0.075, 0), at: jackPos, yaw: jackYaw))
  b.darkRubber.append(placed(createCylinder(top: 0.06, bottom: 0.06, height: 0.025, sides: 14).translate(0, 0.13, 0.18), at: jackPos, yaw: jackYaw))
  for (wx, wz) in [(-0.17, 0.24), (0.17, 0.24), (-0.14, -0.26), (0.14, -0.26)] {
    b.darkSteel.append(placed(createCylinder(top: 0.036, bottom: 0.036, height: 0.03, sides: 12).rotateX(.pi / 2).rotateY(.pi / 2).translate(wx, 0.036, wz), at: jackPos, yaw: jackYaw))
  }
  b.chrome.append(placed(createCylinder(top: 0.014, bottom: 0.014, height: 1.05, sides: 8).rotateX(-0.22).translate(0, 0.58, -0.34), at: jackPos, yaw: jackYaw))
}

func buildGarageProps() -> [Mesh] {
  var b = GarageBuckets()
  let tyre = buildRallyTyre()
  let rim = buildRallyRim()

  buildStructure(into: &b)
  buildRollerDoor(into: &b)
  buildWorkbench(into: &b)
  buildToolTrolley(into: &b)
  buildAirCompressor(into: &b)

  buildJerryCan(into: &b, at: Vector3(-3.08, 0, -3.92), yaw: 0.42)
  buildJerryCan(into: &b, at: Vector3(-2.78, 0, -4.08), yaw: 0.18, isBlue: true)
  buildJerryCan(into: &b, at: Vector3(0.36, 0, -3.22), yaw: -0.45)
  buildJerryCan(into: &b, at: Vector3(1.58, 0, -3.14), yaw: -0.22)

  buildShelvingRack(into: &b, at: Vector3(0.24, 0, -4.84), yaw: 0, tyre: tyre, rim: rim)
  buildShelvingRack(into: &b, at: Vector3(4.84, 0, -1.8), yaw: -.pi / 2, tyre: tyre, rim: rim)

  buildTyreStacksAndJack(into: &b, tyre: tyre, rim: rim)

  let extX = 1.54
  let extZ = GARAGE_BOUNDS.back + 0.28
  b.rallyRed.append(createCylinder(top: 0.072, bottom: 0.072, height: 0.46, sides: 14).translate(extX, 1.15, extZ))
  b.darkSteel.append(createCylinder(top: 0.025, bottom: 0.04, height: 0.07, sides: 12).translate(extX, 1.41, extZ))
  b.chrome.append(createBox(0.11, 0.016, 0.022).translate(extX - 0.04, 1.45, extZ))
  b.darkRubber.append(createCylinder(top: 0.028, bottom: 0.012, height: 0.16, sides: 10).rotateX(0.4).translate(extX + 0.06, 1.32, extZ + 0.04))

  let rollerMaps = paintRollerDoor()
  let darkSteelMat = StandardMaterial {
    $0.color = Color(hex: 0x202429)
    $0.roughness = 0.46
    $0.metalness = 0.72
  }
  let rollerDoorMat = StandardMaterial {
    $0.map = rollerMaps.map
    $0.bumpMap = rollerMaps.bump
    $0.bumpScale = 2.4
    $0.roughness = 0.42
    $0.metalness = 0.58
  }
  let tubeMat = StandardMaterial {
    $0.color = Color(hex: 0xffffff)
    $0.emissive = Color(1.0, 0.9, 0.75)
    $0.emissiveIntensity = 4.8
    $0.roughness = 0.2
  }
  let woodMat = StandardMaterial {
    $0.map = paintBenchWood()
    $0.roughness = 0.72
  }
  let toolBoardMat = StandardMaterial {
    $0.map = paintToolBoard()
    $0.roughness = 0.54
    $0.metalness = 0.28
  }
  let rallyRedMat = StandardMaterial {
    $0.color = Color(hex: 0xc21226)
    $0.roughness = 0.28
    $0.metalness = 0.22
    $0.clearcoat = 0.48
    $0.clearcoatRoughness = 0.14
  }
  let chromeMat = StandardMaterial {
    $0.color = Color(hex: 0xc6ccd2)
    $0.roughness = 0.26
    $0.metalness = 0.9
  }
  let rubberMat = StandardMaterial {
    $0.color = Color(hex: 0x101215)
    $0.roughness = 0.9
  }
  let alloyRimMat = StandardMaterial {
    $0.color = Color(hex: 0xd8dce0)
    $0.roughness = 0.32
    $0.metalness = 0.65
  }
  let safetyYellowMat = StandardMaterial {
    $0.color = Color(hex: 0xdca014)
    $0.roughness = 0.38
    $0.metalness = 0.08
  }
  let darkRubberMat = StandardMaterial {
    $0.color = Color(hex: 0x181b20)
    $0.roughness = 0.78
  }
  let workshopBlueMat = StandardMaterial {
    $0.color = Color(hex: 0x1b4682)
    $0.roughness = 0.4
    $0.metalness = 0.24
  }
  let partsBoxMat = StandardMaterial {
    $0.map = paintPartsBoxes()
    $0.roughness = 0.86
  }
  let gaugeSignMat = StandardMaterial {
    $0.map = paintGaugeAndSigns()
    $0.roughness = 0.32
  }

  let pairs: [([Geometry], StandardMaterial, Bool)] = [
    (b.overheadSteel, darkSteelMat, false),
    (b.darkSteel, darkSteelMat, true),
    (b.rollerDoor, rollerDoorMat, false),
    (b.tubes, tubeMat, false),
    (b.wood, woodMat, true),
    (b.toolBoard, toolBoardMat, false),
    (b.rallyRed, rallyRedMat, true),
    (b.chrome, chromeMat, true),
    (b.rubber, rubberMat, true),
    (b.alloyRim, alloyRimMat, true),
    (b.safetyYellow, safetyYellowMat, true),
    (b.darkRubber, darkRubberMat, true),
    (b.workshopBlue, workshopBlueMat, true),
    (b.partsBoxes, partsBoxMat, true),
    (b.gaugeSign, gaugeSignMat, false),
  ]

  return pairs.compactMap { parts, material, casts in
    guard !parts.isEmpty else { return nil }
    let mesh = Mesh(mergeGeometries(parts), material)
    mesh.castShadow = casts
    mesh.receiveShadow = true
    return mesh
  }
}
