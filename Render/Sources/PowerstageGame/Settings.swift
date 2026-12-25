import Foundation
import PowerstageCore

public final class Settings {
  let defaults: UserDefaults
  public var length: StageLength { didSet { defaults.set(length.rawValue, forKey: "powerstage.length") } }
  /// Free play after dark. Enter the stage again after a change.
  public var isNight: Bool { didSet { defaults.set(isNight, forKey: "powerstage.night") } }
  /// The car of free play.
  public var car: CarId { didSet { defaults.set(car.rawValue, forKey: "powerstage.car") } }
  public var hasGhost: Bool { didSet { defaults.set(hasGhost ? "on" : "off", forKey: "powerstage.ghost") } }
  public var hasSound: Bool { didSet { defaults.set(hasSound ? "on" : "off", forKey: "powerstage.sound") } }

  public init(defaults: UserDefaults) {
    self.defaults = defaults
    length = defaults.string(forKey: "powerstage.length").flatMap(StageLength.init) ?? .full
    isNight = defaults.bool(forKey: "powerstage.night")
    car = defaults.string(forKey: "powerstage.car").flatMap(CarId.init) ?? .yaris
    hasGhost = defaults.string(forKey: "powerstage.ghost") != "off"
    hasSound = defaults.string(forKey: "powerstage.sound") != "off"
  }

  func reset() { (length, isNight, car, hasGhost, hasSound) = (.full, false, .yaris, true, true) }
}
