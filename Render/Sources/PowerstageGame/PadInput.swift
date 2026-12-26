import Foundation
import PowerstageCore

public enum Action { case up, down, left, right, previous, next, confirm, back, pause, restart, recover, camera }

public enum PadButton: Hashable { case a, b, x, y, menu, options, leftShoulder, rightShoulder, up, down, left, right }

/// One reading of a pad. The stick is -1 to 1, right and up positive.
public struct PadReading {
  public var stick: SIMD2<Float>
  public var throttle: Float
  public var brake: Float
  public var buttons: Set<PadButton>

  public init(stick: SIMD2<Float> = SIMD2(), throttle: Float = 0, brake: Float = 0, buttons: Set<PadButton> = []) {
    (self.stick, self.throttle, self.brake, self.buttons) = (stick, throttle, brake, buttons)
  }
}

private let deadzone: Float = 0.12
private let repeatDelay = 0.4
private let repeatInterval = 0.14
private let driveButtons: [PadButton: Action] = [
  .b: .back, .x: .recover, .y: .camera, .options: .restart, .menu: .pause, .leftShoulder: .previous, .rightShoulder: .next,
  .up: .up, .down: .down, .left: .left, .right: .right,
]
private let menuButtons: [PadButton: Action] = [.a: .confirm, .b: .back, .y: .camera, .menu: .pause, .up: .up, .down: .down, .left: .left, .right: .right]
private let directions: Set<PadButton> = [.up, .down, .left, .right]

/// The pad part of input.ts: turns readings into actions, with key repeat in menus.
public struct PadInput {
  private var pressed: Set<PadButton> = []
  /// Without the stick, which counts as the arrows only in menus.
  private var buttons: Set<PadButton> = []
  /// Buttons pressed in a menu, which must not reach the car until they are let go.
  private var latched: Set<PadButton> = []
  private var repeating: (button: PadButton, at: Double)?

  public init() {}

  public mutating func poll(_ reading: PadReading, now: Double, isMenu: Bool) -> [Action] {
    let (before, buttonsBefore) = (pressed, buttons)
    (pressed, buttons) = (reading.buttons, reading.buttons)
    for (button, reach) in [(PadButton.up, reading.stick.y), (.down, -reading.stick.y), (.left, -reading.stick.x), (.right, reading.stick.x)] {
      if reach > (before.contains(button) ? 0.4 : 0.6) { pressed.insert(button) }
    }
    latched.formIntersection(pressed)

    var actions: [Action] = []
    if let held = repeating, !isMenu || !pressed.contains(held.button) { repeating = nil }
    if let held = repeating, now >= held.at, let action = menuButtons[held.button] {
      repeating = (held.button, now + repeatInterval)
      actions.append(action)
    }
    for button in isMenu ? pressed.subtracting(before) : buttons.subtracting(buttonsBefore) {
      guard let action = (isMenu ? menuButtons : driveButtons)[button] else { continue }
      if isMenu { latched.insert(button) }
      if isMenu && directions.contains(button) { repeating = (button, now + repeatDelay) }
      actions.append(action)
    }
    return actions
  }

  public func controls(_ reading: PadReading) -> Controls {
    let reach = max(0, (abs(reading.stick.x) - deadzone) / (1 - deadzone))
    let isPulled = reading.buttons.contains(.a) && !latched.contains(.a)
    return Controls(
      throttle: Double(reading.throttle), brake: Double(reading.brake),
      steer: Double(pow(reach, 1.4) * (reading.stick.x > 0 ? -1 : 1)), handbrake: isPulled ? 1 : 0)
  }
}
