import Foundation

private func paintDigits() -> Texture {
  let canvas = Canvas(width: 640, height: 96)
  canvas.fillStyle = "#000"
  canvas.fillRect(0, 0, 640, 96)
  canvas.setFont(.helveticaBold, 100)
  canvas.fillStyle = "#fff"
  for digit in 0..<10 { canvas.fillText(String(digit), Double(digit * 64 + 32), 84, isMiddle: false) }
  return Texture(canvas.image)
}

public final class DisplayReadout {
  public fileprivate(set) var gear: Float = 1
  public fileprivate(set) var speed: Float = 0
  public fileprivate(set) var revs: Float = 0
  public fileprivate(set) var lights: Float = 0
}

struct CockpitDisplay {
  let mesh: Mesh
  let readout: DisplayReadout
  private let lights: (first: Double, shift: Double)

  init(maxRpm: Double) {
    lights = (maxRpm * 2 / 3, maxRpm - 300)
    let readout = DisplayReadout()
    self.readout = readout
    mesh = Mesh(createPlane(width: 0.182, height: 0.09).rotateY(.pi), StandardMaterial {
      $0.map = paintDigits()
      $0.isUnlit = true
      $0.variant = .cockpitDisplay(readout)
    })
  }

  func update(_ state: VehicleState, _ clock: Double) {
    let isFlashing = state.rpm > lights.shift && Int(floor(clock * 14)) % 2 == 0
    let lit = ceil(12 * (state.rpm - lights.first) / (lights.shift - lights.first))
    readout.gear = Float(state.gear)
    readout.speed = Float(jsRound(abs(state.forwardSpeed) * 3.6))
    readout.revs = Float(jsRound(state.rpm / 100) * 100)
    readout.lights = Float(isFlashing ? 0 : lit)
  }
}
