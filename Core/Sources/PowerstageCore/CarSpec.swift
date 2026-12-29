import Foundation

public enum Drivetrain: Sendable { case front, rear, all }

/// The share of full power at 45, 75 and 100 % of the revs.
public struct PowerCurve: Sendable {
  public var low = 1.0
  public var middle = 1.0
  public var high = 1.0

  func at(_ revs: Double) -> Double {
    if revs < 0.75 { return low + (middle - low) * max(0, (revs - 0.45) / 0.3) }
    return middle + (high - middle) * min(1, (revs - 0.75) / 0.25)
  }
}

/// What the game adds to the tyres so that a slide can be held with a thumbstick.
public struct Assists: Sendable {
  var handbrakeKick = 3.0
  var driftAngle = 0.6
  var driftPull = 6.0
  var driftSteer = 2.2
  var driftScrub = 0.3
  var powerSlide = 0.35
  var brakeLoose = 1.0
  /// How fast countersteering stops the rotation.
  var catching = 0.0
  /// The share of a slide that the front wheels follow by themselves.
  var counter = 0.72
  /// How firmly a spin is held back beyond the drift angle.
  var spinGuard = 1.0
}

/// How the tyres share their grip between driving, braking and cornering.
public struct Traction: Sendable {
  /// 0 keeps a car on tarmac from spending its side grip on power and brakes, 1 lets it spend all.
  var spending = 0.0
  /// The most a driven tyre can pull, in shares of its grip.
  var most = Double.infinity
  /// 0 is an open differential, which gives both wheels what the light one can take, 1 is locked.
  var lock = 1.0
  /// Extra grip of the driven wheels on full throttle.
  var bonus = 0.0
  /// How much the driven front wheels tug at the steering.
  var tug = 0.0
}

/// Everything the physics knows about a car. The defaults are the Yaris, whose handling the golden tests lock.
public struct CarSpec: Sendable {
  public var drivetrain = Drivetrain.all
  public var mass = 1360.0
  var yawInertia = 1500.0
  var pitchInertia = 1900.0
  var rollInertia = 620.0
  var centreOfMass = 0.42
  /// The share of the load transfer under power and brakes that reaches the springs.
  var pitching = 0.55
  var spring = 46000.0
  var damper = 5200.0
  /// How much the car settles by itself in the air.
  var airCalm = 1.0
  /// The share of a landing's damage that the dampers take.
  var softLanding = 0.0
  /// Metres ahead of the middle of the car, which is where its position is.
  public var frontAxle = 1.315
  public var rearAxle = -1.315
  /// How far ahead of the middle the centre of mass is.
  var balance = 0.0
  public var halfTrack = 0.8
  public var wheelRadius = WHEEL_RADIUS
  var nose = 1.7
  var tail = -1.8

  public var power = 330000.0
  var peakDrive = 12500.0
  public var curve = PowerCurve()
  /// The share of the power that waits for the turbo, and the seconds it takes to build.
  public var turboShare = 0.0
  var lag = 0.0
  /// Newtons on the driven wheels off the throttle, at full revs in first gear.
  var engineBraking = 0.0
  public var idleRpm = 2200.0
  public var maxRpm = 8400.0
  /// Metres per second at the top of each gear.
  public var gearSpeeds = [15.0, 24, 34, 44, 57]
  public var shiftTime = 0.07
  /// The share of their grip that the driven wheels lose for a moment after a gear change.
  var shiftKick = 0.0
  var topSpeed = Double.infinity
  /// Below 1 the engine answers more to a small press of the trigger.
  var throttleCurve = 1.0

  /// Shares per wheel.
  var driveSplit = (front: 0.23, rear: 0.27)
  var brakeForce = 21000.0
  var brakeSplit = (front: 0.3, rear: 0.2)
  var brakingBite = 0.35
  /// The share of the braking bite that full throttle takes away.
  var biteFade = 0.0
  /// How firmly the brakes hold a car that hardly moves. With both pedals down it then stands still instead of driving off.
  var holding = 1.0
  var holdsWithThrottle = false
  var corneringGrip = (front: 0.14, rear: 0.12)
  public var grip = 1.0
  /// Newtons for every square metre per second squared.
  var downforce = 0.0
  /// False drives as in the browser, which the golden tests lock.
  var isRealistic = false
  /// The grip of the rear tyres in shares of that of the front. Below 1 the tail comes round more easily.
  var rearGrip = 1.0
  /// The extra grip of the rear tyres until the driver starts a slide, with the handbrake or with brake and throttle together.
  var poise = 0.0
  /// How firmly a slide that the driver started is kept from snapping straight.
  var slideHold = 0.0
  /// The load in newtons that the tyres are made for. A lighter car than that grips better for its weight.
  var restLoad = 0.0
  /// The share of the front grip that the brakes can use.
  var brakeUse: Double { min(1, 0.7 + 0.5 * brakingBite) }
  /// The share of the grip that good tyres lose in a slide, beyond what the surface takes.
  var tyreEdge = 0.0
  var pavedGrip = 1.0
  var looseGrip = 1.0
  /// The share of the front grip that is lost off the throttle.
  var entryPush = 0.0
  /// The angle at which a slide starts to grip again. A smaller one lets go later and more abruptly.
  var slideEdge = 0.3
  var traction = Traction()
  var steeringRate = 1.0
  /// The share of its rotation that the car loses every second.
  var yawDamping = 0.9
  var steeringPull = 0.0
  var assists = Assists()

  public init() {}

  public var wheelbase: Double { frontAxle - rearAxle }
  var staticCompression: Double { mass * GRAVITY / 4 / spring }
}
