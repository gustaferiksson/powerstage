import CoreGraphics
import Foundation

private let SPRAY_COUNT = 6000
private let FLAKE_COUNT = 1400
private let FLAKE_BOX = 36.0

func paintPuff(_ random: () -> Double) -> Texture {
  let canvas = Canvas(width: 256, height: 256)
  for _ in 0..<260 {
    let angle = random() * .pi * 2
    let reach = pow(random(), 0.8) * 88
    let centre = CGPoint(x: 128 + cos(angle) * reach, y: 128 + sin(angle) * reach)
    let radius = 5 + random() * 34
    let fade = gradient([(0, "rgba(255,255,255,\(0.04 + 2.2 / (radius + 8)))"), (1, "rgba(255,255,255,0)")])
    canvas.fillStyle = .radial(fade, from: centre, startRadius: 0, to: centre, endRadius: radius)
    canvas.fillRect(0, 0, 256, 256)
  }
  return Texture(canvas.image)
}
private let puff = paintPuff { .random(in: 0..<1) }

private struct Particles {
  let points: Points
  let position: VertexAttribute
  let size: VertexAttribute
  let opacity: VertexAttribute
  let ground: VertexAttribute

  init(_ count: Int, sunDirection: SIMD3<Float>, look: SprayLook) {
    position = VertexAttribute([Float](repeating: 0, count: count * 3), itemSize: 3, isDynamic: true)
    size = VertexAttribute([Float](repeating: 0, count: count), itemSize: 1, isDynamic: true)
    opacity = VertexAttribute([Float](repeating: 0, count: count), itemSize: 1, isDynamic: true)
    ground = VertexAttribute([Float](repeating: -1e6, count: count), itemSize: 1, isDynamic: true)
    let geometry = Geometry()
    geometry.setAttribute("ground", ground)
    geometry.setAttribute("position", position)
    geometry.setAttribute("size", size)
    geometry.setAttribute("opacity", opacity)
    points = Points(geometry, PointsMaterial(sunDirection: sunDirection, shade: look.shade, sunlit: look.sunlit, puff: puff))
  }
}

public final class Spray {
  private let spray: Particles
  private let flakes: Particles
  private var velocities = [Float](repeating: 0, count: SPRAY_COUNT * 3)
  private var ages = [Float](repeating: 1, count: SPRAY_COUNT)
  private var lifetimes = [Float](repeating: 1, count: SPRAY_COUNT)
  private var startSizes = [Float](repeating: 0, count: SPRAY_COUNT)
  private var strengths = [Float](repeating: 0, count: SPRAY_COUNT)
  private let look: SprayLook
  private let random: () -> Double
  private var debts = [0.0, 0, 0, 0]
  private var next = 0

  public var objects: [Points] { [spray.points, flakes.points] }

  init(sunDirection: SIMD3<Float>, look: SprayLook, random: @escaping () -> Double = { .random(in: 0..<1) }) {
    (self.look, self.random) = (look, random)
    spray = Particles(SPRAY_COUNT, sunDirection: sunDirection, look: look)
    flakes = Particles(FLAKE_COUNT, sunDirection: sunDirection, look: look)
    for flake in 0..<FLAKE_COUNT {
      flakes.position.set(flake, Vector3((random() - 0.5) * FLAKE_BOX, (random() - 0.5) * FLAKE_BOX, (random() - 0.5) * FLAKE_BOX))
      flakes.size.array[flake] = Float(0.018 + random() * 0.03)
      flakes.opacity.array[flake] = Float((0.35 + random() * 0.5) * look.floating)
    }
  }

  private func emit(_ state: VehicleState, _ delta: Double, _ origin: Vector3, _ halfWidth: Double) {
    let speed = hypot(state.velocityX, state.velocityZ)
    let isInBank = abs(state.offset) > halfWidth - 0.6
    for (index, wheel) in state.wheels.enumerated() {
      if wheel.load <= 0 || (speed < 1.5 && wheel.slip < 0.2) { continue }
      let bank = isInBank ? min(1.2, speed / 14) * look.bank : 0
      let amount = min(1, speed / 32) * look.rolling + max(0, wheel.slip - look.fromSlip) * 1.1 + bank
      debts[index] += amount * delta * (wheel.isFront ? 420 : 900)
      while debts[index] >= 1 {
        debts[index] -= 1
        let particle = next
        next = (next + 1) % SPRAY_COUNT
        let isCloud = random() < look.clouds
        let outward = jsSign(wheel.left) * (0.4 + random() * 1.5) * (0.5 + amount)
        let throwBack = 0.12 + random() * 0.5
        spray.position.set(particle, Vector3(
          wheel.x - origin.x + (random() - 0.5) * 0.4,
          wheel.ground - origin.y + 0.06,
          wheel.z - origin.z + (random() - 0.5) * 0.3
        ))
        spray.ground.array[particle] = Float(wheel.ground - origin.y)
        velocities[particle * 3] = Float(state.velocityX * throwBack + cos(state.yaw) * outward)
        velocities[particle * 3 + 1] = Float((0.5 + random() * (isCloud ? 1.9 : 3.6)) * (0.45 + amount * 0.75))
        velocities[particle * 3 + 2] = Float(state.velocityZ * throwBack - sin(state.yaw) * outward)
        ages[particle] = 0
        lifetimes[particle] = Float(isCloud ? 1.1 + random() * 1.5 : 0.35 + random() * 0.5)
        startSizes[particle] = Float(isCloud ? 0.7 + random() * 0.8 : 0.018 + pow(random(), 2) * 0.05)
        strengths[particle] = Float((isCloud ? 0.21 : 0.7) * min(1, 0.35 + amount * 0.6))
      }
    }
  }

  private func moveSpray(_ delta: Float) {
    let (cloudDrag, chunkDrag) = (exp(-delta * 2.6), exp(-delta * 0.9))
    for particle in 0..<SPRAY_COUNT {
      let life = lifetimes[particle]
      if ages[particle] >= life {
        spray.opacity.array[particle] = 0
        continue
      }
      ages[particle] += delta
      let progress = min(1, ages[particle] / life)
      let isCloud = life > 1
      let drag = isCloud ? cloudDrag : chunkDrag
      let base = particle * 3
      velocities[base] *= drag
      velocities[base + 1] = velocities[base + 1] * drag - (isCloud ? 1.1 : 8) * delta
      velocities[base + 2] *= drag
      for axis in base..<base + 3 { spray.position.array[axis] += velocities[axis] * delta }
      spray.size.array[particle] = startSizes[particle] * (isCloud ? 1 + progress * 4.2 : 1)
      spray.opacity.array[particle] = strengths[particle] * pow(1 - progress, 1.4)
    }
  }

  private func moveFlakes(_ delta: Double, _ camera: Vector3) {
    let corner = camera - Vector3(repeating: FLAKE_BOX / 2)
    for flake in 0..<FLAKE_COUNT {
      let phase = Double(flake)
      let drift = Vector3(0.5 + sin(phase) * 0.3, -(0.7 + Double(flake % 7) * 0.07), cos(phase * 1.7) * 0.35)
      let inBox = flakes.position.vector(flake) + drift * delta - corner
      flakes.position.set(flake, corner + inBox - (inBox / FLAKE_BOX).rounded(.down) * FLAKE_BOX)
    }
  }

  public func update(state: VehicleState, delta: Double, origin: Vector3, halfWidth: Double, camera: Vector3, pixelScale: Double) {
    emit(state, delta, origin, halfWidth)
    moveSpray(Float(delta))
    moveFlakes(delta, camera)
    spray.ground.markChanged()
    for particles in [spray, flakes] {
      particles.position.markChanged()
      particles.size.markChanged()
      particles.opacity.markChanged()
      particles.points.material.pixelScale = Float(pixelScale)
    }
  }

  public func shift(_ offset: Vector3) {
    spray.points.geometry.translate(offset.x, offset.y, offset.z)
    for particle in 0..<SPRAY_COUNT { spray.ground.array[particle] += Float(offset.y) }
    flakes.points.geometry.translate(offset.x, offset.y, offset.z)
  }
}
