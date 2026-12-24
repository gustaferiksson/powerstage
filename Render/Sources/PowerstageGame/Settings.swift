import Foundation
import PowerstageCore

public final class Settings {
  let defaults: UserDefaults
  public var length: StageLength { didSet { defaults.set(length.rawValue, forKey: "powerstage.length") } }
  /// The car of free play.
  public var car: CarId { didSet { defaults.set(car.rawValue, forKey: "powerstage.car") } }
  public var hasGhost: Bool { didSet { defaults.set(hasGhost ? "on" : "off", forKey: "powerstage.ghost") } }
  public var hasSound: Bool { didSet { defaults.set(hasSound ? "on" : "off", forKey: "powerstage.sound") } }

  public init(defaults: UserDefaults) {
    self.defaults = defaults
    length = defaults.string(forKey: "powerstage.length").flatMap(StageLength.init) ?? .full
    car = defaults.string(forKey: "powerstage.car").flatMap(CarId.init) ?? .yaris
    hasGhost = defaults.string(forKey: "powerstage.ghost") != "off"
    hasSound = defaults.string(forKey: "powerstage.sound") != "off"
  }
}
