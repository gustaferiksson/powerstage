import GameController
import PowerstageGame

/// The pad used last, or the remote when there is no pad: it can work the menus but not the car.
func readPad() -> (reading: PadReading, canDrive: Bool) {
  let controllers = [GCController.current].compactMap { $0 } + GCController.controllers()
  if let pad = controllers.lazy.compactMap(\.extendedGamepad).first {
    // The system keeps these for its own menus unless told otherwise.
    for button in [pad.buttonMenu, pad.buttonOptions].compactMap({ $0 }) where button.preferredSystemGestureState != .disabled {
      button.preferredSystemGestureState = .disabled
    }
    let buttons: [(PadButton, GCControllerButtonInput?)] = [
      (.a, pad.buttonA), (.b, pad.buttonB), (.x, pad.buttonX), (.y, pad.buttonY), (.menu, pad.buttonMenu), (.options, pad.buttonOptions),
      (.leftShoulder, pad.leftShoulder), (.rightShoulder, pad.rightShoulder),
      (.up, pad.dpad.up), (.down, pad.dpad.down), (.left, pad.dpad.left), (.right, pad.dpad.right),
    ]
    let stick = SIMD2(pad.leftThumbstick.xAxis.value, pad.leftThumbstick.yAxis.value)
    return (PadReading(stick: stick, throttle: pad.rightTrigger.value, brake: pad.leftTrigger.value, buttons: pressed(buttons)), true)
  }
  if let remote = controllers.lazy.compactMap(\.microGamepad).first {
    let stick = SIMD2(remote.dpad.xAxis.value, remote.dpad.yAxis.value)
    return (PadReading(stick: stick, buttons: pressed([(.a, remote.buttonA), (.menu, remote.buttonX), (.b, remote.buttonMenu)])), false)
  }
  return (PadReading(), false)
}

private func pressed(_ buttons: [(PadButton, GCControllerButtonInput?)]) -> Set<PadButton> {
  Set(buttons.filter { $0.1?.isPressed == true }.map(\.0))
}
