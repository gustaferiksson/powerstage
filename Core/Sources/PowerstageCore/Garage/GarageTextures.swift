import CoreGraphics
import Foundation
import simd

struct LightFixture {
  let centre: Vector3
  let size: SIMD2<Double>
  let warmth: Double
}

let GARAGE_BOUNDS = (left: -7.8, right: 5.2, back: -5.2, front: 7.8, height: 4.35)

let GARAGE_FIXTURES: [LightFixture] = [
  LightFixture(centre: Vector3(1.3, 3.68, -1.65), size: SIMD2(0.28, 2.2), warmth: 0.12),
  LightFixture(centre: Vector3(1.3, 3.68, 1.55), size: SIMD2(0.28, 2.2), warmth: 0.12),
  LightFixture(centre: Vector3(-1.3, 3.68, -1.65), size: SIMD2(0.28, 2.2), warmth: 0.12),
  LightFixture(centre: Vector3(-1.3, 3.68, 1.55), size: SIMD2(0.28, 2.2), warmth: 0.12),
  LightFixture(centre: Vector3(-4.85, 3.68, -1.55), size: SIMD2(0.28, 2.2), warmth: 0.15),
  LightFixture(centre: Vector3(-4.85, 3.68, 1.65), size: SIMD2(0.28, 2.2), warmth: 0.15),
  LightFixture(centre: Vector3(-1.6, 3.68, -4.28), size: SIMD2(2.3, 0.28), warmth: 0.25),
  LightFixture(centre: Vector3(-5.2, 3.68, -4.28), size: SIMD2(2.2, 0.28), warmth: 0.15),
  LightFixture(centre: Vector3(-2.45, 2.08, -4.96), size: SIMD2(1.85, 0.1), warmth: 0.72),
]

private func srgbByte(_ linear: Double) -> UInt8 {
  let clamped = max(0, min(1, linear))
  let encoded = clamped <= 0.0031308 ? clamped * 12.92 : 1.055 * pow(clamped, 1 / 2.4) - 0.055
  return UInt8(max(0, min(255, (encoded * 255).rounded())))
}

func paintGaragePanorama() -> Texture {
  let (width, height) = (512, 256)
  let origin = Vector3(0, 0.9, 0)
  var rgba = [UInt8](repeating: 255, count: width * height * 4)

  for row in 0..<height {
    let v = (Double(row) + 0.5) / Double(height)
    let pitch = (0.5 - v) * .pi
    let cosPitch = cos(pitch)
    let dy = sin(pitch)

    for column in 0..<width {
      let u = (Double(column) + 0.5) / Double(width)
      let yaw = (u - 0.5) * .pi * 2
      let dx = cos(yaw) * cosPitch
      let dz = sin(yaw) * cosPitch

      var hitT = Double.infinity
      var face = 0
      if dx < -1e-6 {
        let t = (GARAGE_BOUNDS.left - origin.x) / dx
        if t > 0 && t < hitT { (hitT, face) = (t, 1) }
      } else if dx > 1e-6 {
        let t = (GARAGE_BOUNDS.right - origin.x) / dx
        if t > 0 && t < hitT { (hitT, face) = (t, 2) }
      }
      if dz < -1e-6 {
        let t = (GARAGE_BOUNDS.back - origin.z) / dz
        if t > 0 && t < hitT { (hitT, face) = (t, 3) }
      } else if dz > 1e-6 {
        let t = (GARAGE_BOUNDS.front - origin.z) / dz
        if t > 0 && t < hitT { (hitT, face) = (t, 4) }
      }
      if dy < -1e-6 {
        let t = (0 - origin.y) / dy
        if t > 0 && t < hitT { (hitT, face) = (t, 5) }
      } else if dy > 1e-6 {
        let t = (GARAGE_BOUNDS.height - origin.y) / dy
        if t > 0 && t < hitT { (hitT, face) = (t, 6) }
      }

      let hit = origin + Vector3(dx, dy, dz) * hitT
      var r = 0.011
      var g = 0.01
      var b = 0.009

      if face == 5 {
        let bay = abs(hit.x) < 1.75 && abs(hit.z) < 2.75 ? 0.018 : 0.012
        let pool = exp(-((hit.x * hit.x + hit.z * hit.z) / 18)) * 0.016
        (r, g, b) = ((bay + pool) * 1.1, (bay + pool) * 0.98, (bay + pool) * 0.84)
      } else if face == 6 {
        let beam = abs((hit.z + 5.0).truncatingRemainder(dividingBy: 3.8)) < 0.22 ? 0.55 : 1.0
        (r, g, b) = (0.016 * beam, 0.014 * beam, 0.013 * beam)
      } else {
        let y = hit.y
        if y > 2.48 && y < 3.04 && !(face == 3 && hit.x > -7.4 && hit.x < -4.4) {
          (r, g, b) = (0.11, 0.014, 0.015)
        } else if y > 3.06 {
          (r, g, b) = (0.017, 0.016, 0.016)
        } else if y > 1.38 {
          let lit = 0.032 + 0.022 * exp(-abs(y - 2.15) * 0.9)
          (r, g, b) = (lit * 1.12, lit * 0.97, lit * 0.78)
        } else {
          (r, g, b) = (0.019, 0.018, 0.016)
        }
        if face == 3 && hit.x > -7.4 && hit.x < -4.4 && y < 3.08 {
          let slat = 0.85 + 0.15 * sin(y * 55)
          (r, g, b) = (0.022 * slat, 0.022 * slat, 0.023 * slat)
        }
      }

      if dy > 1e-4 {
        for fixture in GARAGE_FIXTURES {
          let t = (fixture.centre.y - origin.y) / dy
          if t <= 0 || t > hitT + 0.1 { continue }
          let point = origin + Vector3(dx, dy, dz) * t
          let ax = abs(point.x - fixture.centre.x) - fixture.size.x * 0.5
          let az = abs(point.z - fixture.centre.z) - fixture.size.y * 0.5
          let edge = hypot(max(0, ax), max(0, az))
          let core = exp(-pow(edge / 0.16, 2))
          let halo = exp(-pow(edge / 0.6, 2)) * 0.18
          let boost = core + halo
          let warmth = fixture.warmth
          r += boost * (1.0 + 0.04 * warmth)
          g += boost * (0.9 - 0.16 * warmth)
          b += boost * (0.74 - 0.34 * warmth)
        }
      }

      let offset = (row * width + column) * 4
      rgba[offset] = srgbByte(r)
      rgba[offset + 1] = srgbByte(g)
      rgba[offset + 2] = srgbByte(b)
    }
  }

  return Texture(imageFrom(rgba: rgba, width: width, height: height), TextureOptions(isSrgb: true, isRepeating: true))
}

func paintGarageFloor() -> (map: Texture, roughness: Texture, bump: Texture) {
  let size = 1024
  let spanX = GARAGE_BOUNDS.right - GARAGE_BOUNDS.left
  let spanZ = GARAGE_BOUNDS.front - GARAGE_BOUNDS.back
  func toX(_ wx: Double) -> Double { (wx - GARAGE_BOUNDS.left) / spanX * Double(size) }
  func toY(_ wz: Double) -> Double { (wz - GARAGE_BOUNDS.back) / spanZ * Double(size) }
  func px(_ metres: Double) -> Double { metres / spanX * Double(size) }

  let mapCanvas = Canvas(width: size, height: size)
  let roughCanvas = Canvas(width: 512, height: 512)
  let bumpCanvas = Canvas(width: 512, height: 512)

  var concrete = [UInt8](repeating: 255, count: size * size * 4)
  var roughPixels = [UInt8](repeating: 255, count: 512 * 512 * 4)
  var bumpPixels = [UInt8](repeating: 255, count: 512 * 512 * 4)
  let random = randomFrom(401)

  for y in 0..<size {
    let wz = GARAGE_BOUNDS.back + (Double(y) + 0.5) / Double(size) * spanZ
    for x in 0..<size {
      let wx = GARAGE_BOUNDS.left + (Double(x) + 0.5) / Double(size) * spanX
      let broad = noise(wx * 0.42 + 3.1, wz * 0.42 - 1.7)
      let medium = noise(wx * 1.8 - 5.2, wz * 1.8 + 4.3)
      let fine = noise(wx * 7.5 + 1.4, wz * 7.5 - 2.9)
      let grit = (random() - 0.5) * 0.055
      let insideBay = abs(wx) < 1.76 && abs(wz) < 2.78
      let wallEdge = min(min(wx - GARAGE_BOUNDS.left, GARAGE_BOUNDS.right - wx), min(wz - GARAGE_BOUNDS.back, GARAGE_BOUNDS.front - wz))
      let cornerAO = 0.56 + 0.44 * smoothstep(0.0, 1.5, wallEdge)
      let oilSpot = exp(-((wx - 0.08) * (wx - 0.08) / 0.75 + (wz - 0.85) * (wz - 0.85) / 1.05)) * 0.1
        + exp(-((wx + 2.45) * (wx + 2.45) / 1.4 + (wz + 4.25) * (wz + 4.25) / 0.6)) * 0.09
      let base = (insideBay ? 0.255 : 0.295) + broad * 0.04 + medium * 0.022 + fine * 0.012 + grit - oilSpot
      let shaded = max(0.06, min(0.58, base * cornerAO))

      let offset = (y * size + x) * 4
      concrete[offset] = UInt8(min(255, max(0, (shaded * 255 * 1.04).rounded())))
      concrete[offset + 1] = UInt8(min(255, max(0, (shaded * 255 * 1.0).rounded())))
      concrete[offset + 2] = UInt8(min(255, max(0, (shaded * 255 * 0.93).rounded())))

      if x % 2 == 0 && y % 2 == 0 {
        let halfOffset = ((y / 2) * 512 + (x / 2)) * 4
        let roughBase = insideBay ? 0.34 : 0.52
        let roughVal = max(0.2, min(0.88, roughBase + broad * 0.1 + medium * 0.075 - oilSpot * 1.1))
        let rByte = UInt8((roughVal * 255).rounded())
        roughPixels[halfOffset] = rByte
        roughPixels[halfOffset + 1] = rByte
        roughPixels[halfOffset + 2] = rByte

        let bumpVal = max(0, min(255, Int((128 + medium * 30 + fine * 42 + grit * 85).rounded())))
        let bByte = UInt8(bumpVal)
        bumpPixels[halfOffset] = bByte
        bumpPixels[halfOffset + 1] = bByte
        bumpPixels[halfOffset + 2] = bByte
      }
    }
  }

  let full = CGRect(x: 0, y: 0, width: size, height: size)
  let half = CGRect(x: 0, y: 0, width: 512, height: 512)
  mapCanvas.drawImage(imageFrom(rgba: concrete, width: size, height: size), source: full, in: full)
  roughCanvas.drawImage(imageFrom(rgba: roughPixels, width: 512, height: 512), source: half, in: half)
  bumpCanvas.drawImage(imageFrom(rgba: bumpPixels, width: 512, height: 512), source: half, in: half)

  for seamX in stride(from: -5.2, through: 2.6, by: 2.6) {
    let x = toX(seamX)
    mapCanvas.strokeStyle = "rgba(18,17,16,0.34)"
    mapCanvas.lineWidth = 1.8
    mapCanvas.beginPath()
    mapCanvas.moveTo(x, 0)
    mapCanvas.lineTo(x, Double(size))
    mapCanvas.stroke()
    bumpCanvas.strokeStyle = "rgba(48,48,48,0.72)"
    bumpCanvas.lineWidth = 1.6
    bumpCanvas.beginPath()
    bumpCanvas.moveTo(x / 2, 0)
    bumpCanvas.lineTo(x / 2, 512)
    bumpCanvas.stroke()
  }
  for seamZ in stride(from: -2.6, through: 5.2, by: 2.6) {
    let y = toY(seamZ)
    mapCanvas.strokeStyle = "rgba(18,17,16,0.34)"
    mapCanvas.lineWidth = 1.8
    mapCanvas.beginPath()
    mapCanvas.moveTo(0, y)
    mapCanvas.lineTo(Double(size), y)
    mapCanvas.stroke()
    bumpCanvas.strokeStyle = "rgba(48,48,48,0.72)"
    bumpCanvas.lineWidth = 1.6
    bumpCanvas.beginPath()
    bumpCanvas.moveTo(0, y / 2)
    bumpCanvas.lineTo(512, y / 2)
    bumpCanvas.stroke()
  }

  for side in [-0.76, 0.76] {
    mapCanvas.strokeStyle = "rgba(14,13,12,0.22)"
    mapCanvas.lineWidth = px(0.24)
    mapCanvas.lineCap = .round
    mapCanvas.beginPath()
    mapCanvas.moveTo(toX(side), toY(6.4))
    mapCanvas.lineTo(toX(side), toY(-1.8))
    mapCanvas.stroke()

    mapCanvas.strokeStyle = "rgba(14,13,12,0.16)"
    mapCanvas.lineWidth = px(0.22)
    mapCanvas.beginPath()
    mapCanvas.moveTo(toX(-5.9 + side), toY(-5.1))
    mapCanvas.bezierCurveTo(toX(-5.6 + side), toY(-1.4), toX(-1.5 + side), toY(0.9), toX(side), toY(3.4))
    mapCanvas.stroke()

    roughCanvas.strokeStyle = "rgba(74,74,74,0.38)"
    roughCanvas.lineWidth = px(0.22) * 0.5
    roughCanvas.beginPath()
    roughCanvas.moveTo(toX(side) * 0.5, toY(6.4) * 0.5)
    roughCanvas.lineTo(toX(side) * 0.5, toY(-1.8) * 0.5)
    roughCanvas.stroke()
  }

  let (bayL, bayR, bayB, bayF) = (toX(-1.76), toX(1.76), toY(-2.78), toY(2.78))
  mapCanvas.strokeStyle = "rgba(206,198,180,0.62)"
  mapCanvas.lineWidth = px(0.075)
  mapCanvas.beginPath()
  mapCanvas.moveTo(bayL, bayB)
  mapCanvas.lineTo(bayR, bayB)
  mapCanvas.lineTo(bayR, bayF)
  mapCanvas.lineTo(bayL, bayF)
  mapCanvas.closePath()
  mapCanvas.stroke()

  mapCanvas.strokeStyle = "rgba(168,26,38,0.72)"
  mapCanvas.lineWidth = px(0.088)
  let tick = px(0.48)
  for (cx, sx) in [(bayL, 1.0), (bayR, -1.0)] {
    for (cy, sy) in [(bayB, 1.0), (bayF, -1.0)] {
      mapCanvas.beginPath()
      mapCanvas.moveTo(cx + sx * tick, cy)
      mapCanvas.lineTo(cx, cy)
      mapCanvas.lineTo(cx, cy + sy * tick)
      mapCanvas.stroke()
    }
  }

  for _ in 0..<240 {
    let sx = bayL - 10 + random() * (bayR - bayL + 20)
    let sy = bayB - 10 + random() * (bayF - bayB + 20)
    let nearX = abs(sx - bayL) < 12 || abs(sx - bayR) < 12
    let nearY = abs(sy - bayB) < 12 || abs(sy - bayF) < 12
    if !nearX && !nearY { continue }
    mapCanvas.fillStyle = "rgba(62,59,54,0.6)"
    mapCanvas.fillRect(sx, sy, 2 + random() * 11, 2 + random() * 8)
  }

  let shadows: [(Double, Double, Double, Double, Double)] = [
    (-2.45, -4.78, 2.25, 0.95, 0.45),
    (-0.96, -4.22, 0.95, 0.68, 0.42),
    (0.24, -4.84, 1.9, 0.8, 0.44),
    (1.15, -3.05, 1.25, 1.15, 0.45),
    (-4.05, -3.72, 1.05, 0.75, 0.4),
    (-7.25, 1.55, 0.75, 1.4, 0.4),
    (4.65, -1.8, 0.85, 2.1, 0.38),
  ]
  for (wx, wz, ww, wd, alpha) in shadows {
    let centre = CGPoint(x: toX(wx), y: toY(wz))
    let halo = gradient([(0, "rgba(8,8,8,\(alpha))"), (1, "rgba(8,8,8,0)")])
    mapCanvas.fillStyle = .radial(halo, from: centre, startRadius: px(min(ww, wd) * 0.25), to: centre, endRadius: px(max(ww, wd) * 0.72))
    mapCanvas.fillRect(toX(wx - ww), toY(wz - wd), px(ww * 2), px(wd * 2))
  }

  return (
    Texture(mapCanvas.image, TextureOptions(isSrgb: true, anisotropy: 8)),
    Texture(roughCanvas.image, TextureOptions(anisotropy: 4)),
    Texture(bumpCanvas.image, TextureOptions(anisotropy: 4))
  )
}

private func paintWallZones(_ canvas: Canvas, bump: Canvas, width: Int, height: Int, seed: Int) {
  let (w, h) = (Double(width), Double(height))
  let wallHeight = GARAGE_BOUNDS.height
  func yAt(_ metres: Double) -> Double { (wallHeight - metres) / wallHeight * h }

  let random = randomFrom(seed)
  let upperBottom = yAt(3.04)
  let midTop = yAt(2.48)
  let dadoTop = yAt(1.38)
  let skirtTop = yAt(0.14)

  var pixels = [UInt8](repeating: 255, count: width * height * 4)
  var bumpPixels = [UInt8](repeating: 255, count: width * height * 4)
  let repeatScale = Double(width) / 512.0 * 4.0

  for py in 0..<height {
    let wy = wallHeight * (1 - (Double(py) + 0.5) / h)
    let yf = Double(py)
    for px in 0..<width {
      let wx = Double(px) / w * repeatScale
      let n1 = noise(wx * 1.1 + Double(seed) * 0.13, wy * 1.1)
      let n2 = noise(wx * 4.2 - 2.3, wy * 4.2 + 1.7)
      let n3 = noise(wx * 13.0 + 4.1, wy * 13.0 - 3.4)
      let streak = noise(wx * 2.8 + 7.1, wy * 0.35)
      let grain = (random() - 0.5) * 0.024

      var r = 0.0
      var g = 0.0
      var b = 0.0
      var bumpVal = 128.0

      if yf < upperBottom {
        let phase = (Double(px) / w * Double(width / 16)).truncatingRemainder(dividingBy: 1.0)
        let rib = sin(phase * .pi * 2)
        let shade = 0.175 + rib * 0.022 + n1 * 0.015 + grain
        (r, g, b) = (shade, shade * 1.01, shade * 1.04)
        bumpVal = 128 + rib * 58
      } else if yf < midTop {
        let mottle = n1 * 0.025 + n2 * 0.015 + grain
        (r, g, b) = (0.71 + mottle, 0.08 + mottle * 0.3, 0.14 + mottle * 0.3)
        bumpVal = 128 + n2 * 14 + n3 * 12
      } else if yf < dadoTop {
        let grime = max(0, streak) * 0.035
        let base = 0.55 + n1 * 0.042 + n2 * 0.024 + n3 * 0.012 - grime + grain
        (r, g, b) = (base * 1.02, base * 0.99, base * 0.93)
        bumpVal = 128 + n2 * 18 + n3 * 24
      } else if yf < skirtTop {
        let course = (yf - dadoTop) / ((h - dadoTop) / 7.0)
        let rowIdx = Int(floor(course))
        let colStep = w / Double(max(6, width / 64))
        let shifted = (Double(px) + (rowIdx % 2 == 1 ? colStep * 0.5 : 0)) / colStep
        let mortarY = min(course - floor(course), ceil(course) - course)
        let mortarX = min(shifted - floor(shifted), ceil(shifted) - shifted)
        let isMortar = mortarY < 0.055 || mortarX < 0.032
        let blockTint = noise(floor(shifted) * 1.7 + Double(seed), Double(rowIdx) * 2.3) * 0.035
        let base = (isMortar ? 0.18 : 0.28 + blockTint) + n2 * 0.018 + n3 * 0.01 + grain
        (r, g, b) = (base * 1.01, base, base * 0.97)
        bumpVal = isMortar ? 74 : 136 + n3 * 22
      } else {
        let base = 0.125 + n2 * 0.012 + grain
        (r, g, b) = (base, base * 1.01, base * 1.03)
        bumpVal = 124
      }

      let offset = (py * width + px) * 4
      pixels[offset] = UInt8(max(0, min(255, (r * 255).rounded())))
      pixels[offset + 1] = UInt8(max(0, min(255, (g * 255).rounded())))
      pixels[offset + 2] = UInt8(max(0, min(255, (b * 255).rounded())))
      let bByte = UInt8(max(0, min(255, bumpVal.rounded())))
      bumpPixels[offset] = bByte
      bumpPixels[offset + 1] = bByte
      bumpPixels[offset + 2] = bByte
    }
  }

  let rect = CGRect(x: 0, y: 0, width: width, height: height)
  canvas.drawImage(imageFrom(rgba: pixels, width: width, height: height), source: rect, in: rect)
  bump.drawImage(imageFrom(rgba: bumpPixels, width: width, height: height), source: rect, in: rect)

  canvas.fillStyle = "#22252a"
  canvas.fillRect(0, upperBottom - 4, w, 4)
  canvas.fillRect(0, midTop, w, 4)
  canvas.fillStyle = "#d4cfc2"
  canvas.fillRect(0, upperBottom, w, 3)
  canvas.fillRect(0, midTop - 3, w, 3)
  canvas.fillStyle = "rgba(0,0,0,0.2)"
  canvas.fillRect(0, midTop - 9, w, 6)

  canvas.fillStyle = "#2e3136"
  canvas.fillRect(0, dadoTop - 4, w, 6)

  let floorGrime = gradient([(0, "rgba(10,9,8,0)"), (1, "rgba(10,9,8,0.52)")])
  canvas.fillStyle = .linear(floorGrime, from: CGPoint(x: 0, y: yAt(0.7)), to: CGPoint(x: 0, y: h))
  canvas.fillRect(0, yAt(0.7), w, h - yAt(0.7))
  let roofShade = gradient([(0, "rgba(8,8,10,0.62)"), (1, "rgba(8,8,10,0)")])
  canvas.fillStyle = .linear(roofShade, from: CGPoint(x: 0, y: 0), to: CGPoint(x: 0, y: yAt(3.4)))
  canvas.fillRect(0, 0, w, yAt(3.4))
}

func paintBackWall() -> (map: Texture, bump: Texture) {
  let (width, height) = (2048, 512)
  let canvas = Canvas(width: width, height: height)
  let bump = Canvas(width: width, height: height)
  paintWallZones(canvas, bump: bump, width: width, height: height, seed: 503)

  let spanX = GARAGE_BOUNDS.right - GARAGE_BOUNDS.left
  let wallHeight = GARAGE_BOUNDS.height
  func toX(_ wx: Double) -> Double { (wx - GARAGE_BOUNDS.left) / spanX * Double(width) }
  func toY(_ wy: Double) -> Double { (wallHeight - wy) / wallHeight * Double(height) }

  let logoX = toX(-2.15)
  let logoY = toY(2.76)
  canvas.setFont(.avenirCondensedHeavyItalic, 52)
  canvas.fillStyle = "rgba(16,6,8,0.5)"
  canvas.fillText("POWERSTAGE", logoX + 3, logoY + 3)
  canvas.fillStyle = "#f2f1ec"
  canvas.fillText("POWERSTAGE", logoX, logoY)

  canvas.setFont(.avenirCondensedBold, 17)
  canvas.fillStyle = "rgba(232,226,214,0.74)"
  canvas.fillText("RALLY SERVICE  /  BAY 01", toX(-2.15), toY(2.33))

  let benchShadow = gradient([(0, "rgba(10,10,12,0.48)"), (1, "rgba(10,10,12,0)")])
  canvas.fillStyle = .linear(benchShadow, from: CGPoint(x: 0, y: toY(0.0)), to: CGPoint(x: 0, y: toY(1.25)))
  canvas.fillRect(toX(-3.55), toY(1.25), toX(-1.35) - toX(-3.55), toY(0.0) - toY(1.25))
  canvas.fillRect(toX(-0.42), toY(2.3), toX(1.42) - toX(-0.42), toY(0.0) - toY(2.3))

  let leftCorner = gradient([(0, "rgba(8,8,10,0.48)"), (1, "rgba(8,8,10,0)")])
  canvas.fillStyle = .linear(leftCorner, from: CGPoint(x: 0, y: 0), to: CGPoint(x: 120, y: 0))
  canvas.fillRect(0, 0, 120, Double(height))
  let rightCorner = gradient([(0, "rgba(8,8,10,0)"), (1, "rgba(8,8,10,0.48)")])
  canvas.fillStyle = .linear(rightCorner, from: CGPoint(x: Double(width) - 120, y: 0), to: CGPoint(x: Double(width), y: 0))
  canvas.fillRect(Double(width) - 120, 0, 120, Double(height))

  return (
    Texture(canvas.image, TextureOptions(isSrgb: true, anisotropy: 8)),
    Texture(bump.image, TextureOptions(anisotropy: 4))
  )
}

func paintSideWall() -> (map: Texture, bump: Texture) {
  let canvas = Canvas(width: 512, height: 512)
  let bump = Canvas(width: 512, height: 512)
  paintWallZones(canvas, bump: bump, width: 512, height: 512, seed: 617)
  return (
    Texture(canvas.image, TextureOptions(isSrgb: true, isRepeating: true, anisotropy: 8, repeats: SIMD2(3, 1))),
    Texture(bump.image, TextureOptions(isRepeating: true, anisotropy: 4, repeats: SIMD2(3, 1)))
  )
}

func paintRollerDoor() -> (map: Texture, bump: Texture) {
  let (width, height) = (512, 512)
  let canvas = Canvas(width: width, height: height)
  let bump = Canvas(width: width, height: height)
  let random = randomFrom(709)

  canvas.fillStyle = "#52575e"
  canvas.fillRect(0, 0, Double(width), Double(height))
  bump.fillStyle = "#808080"
  bump.fillRect(0, 0, Double(width), Double(height))

  let slats = 26
  let slatH = Double(height) / Double(slats)
  for index in 0..<slats {
    let y = Double(index) * slatH
    let tone = 0.94 + random() * 0.12
    let slatGrad = gradient([
      (0.0, "rgb(\(44 * tone),\(48 * tone),\(52 * tone))"),
      (0.2, "rgb(\(96 * tone),\(100 * tone),\(106 * tone))"),
      (0.55, "rgb(\(80 * tone),\(84 * tone),\(90 * tone))"),
      (0.88, "rgb(\(58 * tone),\(62 * tone),\(66 * tone))"),
      (1.0, "rgb(\(22 * tone),\(24 * tone),\(27 * tone))"),
    ])
    canvas.fillStyle = .linear(slatGrad, from: CGPoint(x: 0, y: y), to: CGPoint(x: 0, y: y + slatH))
    canvas.fillRect(0, y, Double(width), slatH)

    let bumpGrad = gradient([(0, "#303030"), (0.25, "#dcdcdc"), (0.75, "#9a9a9a"), (1, "#222222")])
    bump.fillStyle = .linear(bumpGrad, from: CGPoint(x: 0, y: y), to: CGPoint(x: 0, y: y + slatH))
    bump.fillRect(0, y, Double(width), slatH)
  }

  for _ in 0..<90 {
    canvas.fillStyle = random() < 0.5 ? "rgba(255,255,255,0.03)" : "rgba(18,20,24,0.08)"
    canvas.fillRect(random() * Double(width), random() * Double(height), 12 + random() * 80, 2 + random() * 4)
  }

  let grime = gradient([(0, "rgba(16,15,14,0)"), (1, "rgba(16,15,14,0.48)")])
  canvas.fillStyle = .linear(grime, from: CGPoint(x: 0, y: 390), to: CGPoint(x: 0, y: 500))
  canvas.fillRect(0, 390, Double(width), 110)
  canvas.fillStyle = "#141618"
  canvas.fillRect(0, 496, Double(width), 16)

  canvas.save()
  canvas.beginPath()
  canvas.moveTo(24, 466)
  canvas.lineTo(488, 466)
  canvas.lineTo(488, 482)
  canvas.lineTo(24, 482)
  canvas.closePath()
  canvas.clip()
  canvas.fillStyle = "#c99816"
  canvas.fillRect(24, 466, 464, 16)
  canvas.fillStyle = "#191b1e"
  for stripe in stride(from: 0.0, to: 520, by: 28) {
    canvas.beginPath()
    canvas.moveTo(stripe, 466)
    canvas.lineTo(stripe + 14, 466)
    canvas.lineTo(stripe + 4, 482)
    canvas.lineTo(stripe - 10, 482)
    canvas.closePath()
    canvas.fill()
  }
  canvas.restore()

  return (
    Texture(canvas.image, TextureOptions(isSrgb: true, anisotropy: 8)),
    Texture(bump.image, TextureOptions(anisotropy: 4))
  )
}

func paintToolBoard() -> Texture {
  let (width, height) = (512, 256)
  let canvas = Canvas(width: width, height: height)
  canvas.fillStyle = "#22262c"
  canvas.fillRect(0, 0, Double(width), Double(height))

  canvas.fillStyle = "#0e1014"
  for y in stride(from: 10.0, to: 248, by: 10) {
    for x in stride(from: 10.0, to: 504, by: 10) {
      canvas.fillRect(x - 1.2, y - 1.2, 2.4, 2.4)
    }
  }

  canvas.fillStyle = "rgba(6,8,10,0.6)"
  for index in 0..<8 {
    let x = 44.0 + Double(index) * 20
    let len = 116.0 - Double(index) * 7
    canvas.fillRect(x - 3, 38, 9, len)
  }
  for index in 0..<5 {
    let x = 228.0 + Double(index) * 18
    canvas.fillRect(x - 2, 42, 6, 95)
  }

  canvas.fillStyle = "#929aa4"
  canvas.fillRect(218, 178, 134, 7)
  for index in 0..<9 {
    let sx = 224.0 + Double(index) * 14.0
    let sh = 24.0 - Double(index) * 1.1
    canvas.fillStyle = "#bec6ce"
    canvas.fillRect(sx, 178 - sh, 9, sh)
    canvas.fillStyle = "#5c646e"
    canvas.fillRect(sx + 6, 178 - sh, 3, sh)
  }

  canvas.strokeStyle = "#8a929c"
  canvas.lineWidth = 4
  for offset in [0.0, 24.0] {
    canvas.beginPath()
    canvas.moveTo(324 + offset, 64)
    canvas.lineTo(324 + offset, 126)
    canvas.stroke()
  }

  canvas.fillStyle = "#cbc5b6"
  canvas.fillRect(386, 36, 92, 118)
  canvas.fillStyle = "#a81828"
  canvas.fillRect(386, 36, 92, 20)
  canvas.setFont(.avenirCondensedBold, 12)
  canvas.fillStyle = "#f2f0ea"
  canvas.fillText("TORQUE SPEC", 432, 46)
  canvas.fillStyle = "#32363c"
  for row in 0..<7 {
    let ry = 66.0 + Double(row) * 12
    canvas.fillRect(394, ry, 46, 2.5)
    canvas.fillRect(450, ry, 20, 2.5)
  }

  canvas.strokeStyle = "#14161a"
  canvas.lineWidth = 8
  canvas.beginPath()
  canvas.moveTo(4, 4)
  canvas.lineTo(508, 4)
  canvas.lineTo(508, 252)
  canvas.lineTo(4, 252)
  canvas.closePath()
  canvas.stroke()

  return Texture(canvas.image, TextureOptions(isSrgb: true, anisotropy: 8))
}

func paintBenchWood() -> Texture {
  let (width, height) = (512, 256)
  let canvas = Canvas(width: width, height: height)
  let random = randomFrom(811)
  let strips = 10
  let stripH = Double(height) / Double(strips)

  for strip in 0..<strips {
    let y = Double(strip) * stripH
    let tone = 0.82 + random() * 0.28
    canvas.fillStyle = "rgb(\(130 * tone),\(88 * tone),\(52 * tone))"
    canvas.fillRect(0, y, Double(width), stripH)
    for _ in 0..<28 {
      canvas.fillStyle = random() < 0.6 ? "rgba(56,34,16,0.18)" : "rgba(182,138,92,0.12)"
      canvas.fillRect(random() * Double(width), y + random() * stripH, 30 + random() * 140, 1 + random() * 2)
    }
    canvas.fillStyle = "rgba(38,22,10,0.45)"
    canvas.fillRect(0, y, Double(width), 1.5)
  }

  for _ in 0..<24 {
    let centre = CGPoint(x: random() * Double(width), y: random() * Double(height))
    let stain = gradient([(0, "rgba(24,18,12,0.3)"), (1, "rgba(24,18,12,0)")])
    canvas.fillStyle = .radial(stain, from: centre, startRadius: 4, to: centre, endRadius: 18 + random() * 34)
    canvas.fillRect(centre.x - 60, centre.y - 60, 120, 120)
  }
  return Texture(canvas.image, TextureOptions(isSrgb: true, isRepeating: true, anisotropy: 8))
}

func paintPartsBoxes() -> Texture {
  let (width, height) = (256, 256)
  let canvas = Canvas(width: width, height: height)
  let random = randomFrom(907)
  canvas.fillStyle = "#846848"
  canvas.fillRect(0, 0, Double(width), Double(height))
  for _ in 0..<180 {
    canvas.fillStyle = random() < 0.5 ? "rgba(52,38,24,0.12)" : "rgba(170,142,106,0.1)"
    canvas.fillRect(random() * 256, random() * 256, 6 + random() * 30, 2 + random() * 6)
  }
  canvas.fillStyle = "rgba(176,148,104,0.65)"
  canvas.fillRect(0, 118, 256, 20)
  canvas.fillStyle = "#dcd8cc"
  canvas.fillRect(26, 28, 92, 54)
  canvas.fillStyle = "#b41828"
  canvas.fillRect(26, 28, 92, 14)
  canvas.setFont(.avenirCondensedBold, 11)
  canvas.fillStyle = "#f4f2ec"
  canvas.fillText("RALLY PARTS", 72, 35)
  canvas.fillStyle = "#1a1c20"
  for line in 0..<3 { canvas.fillRect(34, 50 + Double(line) * 9, 64 - Double(line) * 12, 3) }
  return Texture(canvas.image, TextureOptions(isSrgb: true, anisotropy: 4))
}

func paintGaugeAndSigns() -> Texture {
  let (width, height) = (256, 256)
  let canvas = Canvas(width: width, height: height)
  canvas.fillStyle = "#181a1e"
  canvas.fillRect(0, 0, 256, 256)

  let dial = CGPoint(x: 64, y: 128)
  canvas.fillStyle = "#e6e2d8"
  canvas.beginPath()
  canvas.ellipse(dial.x, dial.y, 56, 56, 0)
  canvas.fill()
  canvas.strokeStyle = "#181a1e"
  canvas.lineWidth = 4
  canvas.stroke()

  for step in 0...10 {
    let angle = -Double.pi * 1.25 + Double(step) / 10 * Double.pi * 1.5
    canvas.strokeStyle = step >= 8 ? "#c4122c" : "#1a1c20"
    canvas.lineWidth = step % 2 == 0 ? 3 : 1.5
    canvas.beginPath()
    canvas.moveTo(dial.x + cos(angle) * 38, dial.y + sin(angle) * 38)
    canvas.lineTo(dial.x + cos(angle) * 49, dial.y + sin(angle) * 49)
    canvas.stroke()
  }
  canvas.strokeStyle = "#c4122c"
  canvas.lineWidth = 3.5
  canvas.beginPath()
  canvas.moveTo(dial.x, dial.y)
  canvas.lineTo(dial.x + 26, dial.y - 24)
  canvas.stroke()

  canvas.fillStyle = "#cf9816"
  canvas.fillRect(140, 20, 100, 216)
  canvas.fillStyle = "#17191c"
  canvas.fillRect(148, 28, 84, 200)
  canvas.fillStyle = "#22a84a"
  canvas.beginPath()
  canvas.ellipse(190, 92, 18, 18, 0)
  canvas.fill()
  canvas.fillStyle = "#c4122c"
  canvas.beginPath()
  canvas.ellipse(190, 164, 18, 18, 0)
  canvas.fill()

  return Texture(canvas.image, TextureOptions(isSrgb: true, anisotropy: 4))
}
