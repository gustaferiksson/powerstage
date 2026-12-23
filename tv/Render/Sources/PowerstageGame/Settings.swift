import Foundation
import PowerstageCore

public final class Settings {
  private let defaults: UserDefaults
  public var length: StageLength { didSet { defaults.set(length.rawValue, forKey: "powerstage.length") } }
  public var hasGhost: Bool { didSet { defaults.set(hasGhost ? "on" : "off", forKey: "powerstage.ghost") } }
  public var hasSound: Bool { didSet { defaults.set(hasSound ? "on" : "off", forKey: "powerstage.sound") } }

  public init(defaults: UserDefaults) {
    self.defaults = defaults
    length = defaults.string(forKey: "powerstage.length").flatMap(StageLength.init) ?? .full
    hasGhost = defaults.string(forKey: "powerstage.ghost") != "off"
    hasSound = defaults.string(forKey: "powerstage.sound") != "off"
  }
}
