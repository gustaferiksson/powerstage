import simd

public struct Grip {
  let road: Double
  let loose: Double
  let frontBite: Double
  let rearBite: Double
  let rearGrip: Double
  let brakeSlide: Double
  let slide: Double
  let keepsTraction: Bool
}

/// How a surface holds a tyre, after telemetry of rally cars and tyre measurements.
public struct Hold: Sendable {
  let road: Double
  let loose: Double
  /// The slip angles with the most grip, in radians.
  let peak: (front: Double, rear: Double)
  /// The grip of the rear tyres in shares of that of the front.
  var rear = 1.0
  /// The share of the grip that is left in a wide slide.
  let sliding: Double
  /// The share of the traction that spinning wheels lose.
  let spinning: Double
}

public struct Steering {
  public let speed: Double
  public let rate: Double
  public let recovery: Double
  public let lock: Double
}

public struct HandbrakeFeel {
  let strength: Double
  let widest: Double
}

public struct Sides {
  let hold: Double
  let stopping: Double
  let friction: Double
  let plough: Double
  let drag: Double
  let thud: Double
}

public struct SkyLook {
  /// Nil for a sky that is painted, as at night.
  let image: String?
  let sunElevation: Double
  let sunAzimuthInPanorama: Double
  let intensity: Double
  let ambient: Color
  let sun: Color
  let fog: Fog
  var azimuth = 0.32
  var night: NightLook?
  var hasLowHills = false
}

public struct SprayLook {
  let shade: Color
  let sunlit: Color
  let floating: Double
  let rolling: Double
  let bank: Double
  let clouds: Double
  let fromSlip: Double
}

public struct TrackLook {
  let color: Color
  let opacity: Double
  let fromSlip: Double
}

public struct StageDefinition {
  public let name: String
  public let place: String
  public let road: RoadPlan
  /// Of the browser version, which the golden tests lock.
  public let grip: Grip
  public let hold: Hold
  public let steering: Steering
  public let handbrake: HandbrakeFeel
  public let sides: Sides
  var verge: Sides?
  public let sky: SkyLook
  public let spray: SprayLook
  public let tracks: TrackLook
  public let isPaved: Bool

  static let snow = StageDefinition(
    name: "Winter Forest",
    place: "Lapland",
    road: RoadPlan(
      bends: [
        [35, 60, 40], [-70, 38, 30], [85, 24, 50], [-40, 70, 25], [-60, 30, 20], [105, 18, 60], [-35, 90, 95], [-60, 70, 40],
        [50, 50, 125], [45, 55, 20], [-110, 17, 45], [40, 80, 95], [30, 260, 60], [-40, 280, 70], [35, 300, 60], [-25, 260, 80],
        [-40, 60, 60], [115, 20, 30], [-50, 40, 10], [30, 70, 40], [-90, 22, 25], [40, 240, 60], [30, 300, 70], [-30, 280, 80],
        [-45, 48, 105], [60, 75, 20], [50, 26, 15], [-105, 19, 50], [95, 27, 20], [-35, 110, 100], [-60, 42, 20], [100, 21, 40],
        [-50, 45, 10], [40, 40, 10], [-85, 25, 30], [30, 100, 115], [55, 36, 12], [-60, 30, 12], [65, 34, 25], [-50, 80, 30],
      ],
      jumps: [(6, 28, 1.15), (11, 26, 1.05), (29, 28, 0.85)],
      chicanes: [(8, 42, -1), (24, 32, 1), (35, 36, 1)],
      widths: [(1, 3, 4.6), (7, 7, 3), (8, 9, 4.7), (12, 15, 4.3), (17, 20, 3), (21, 23, 4.3), (24, 25, 4.8), (30, 33, 3), (35, 36, 4.6)],
      rails: (valley: 0, hillside: 0),
      relief: Relief(climb: 1, bank: 0.72, cornerCut: 0.9, rolling: 1, hills: 60, dunes: 0, hillside: 0)
    ),
    grip: Grip(road: 0.97, loose: 0.6, frontBite: 9, rearBite: 7.5, rearGrip: 1, brakeSlide: 0, slide: 1, keepsTraction: false),
    hold: Hold(road: 0.96, loose: 0.6, peak: (0.18, 0.165), sliding: 1, spinning: 0.25),
    steering: Steering(speed: 6, rate: 7, recovery: 1, lock: 1),
    handbrake: HandbrakeFeel(strength: 1, widest: .infinity),
    sides: Sides(hold: 2500, stopping: 1200, friction: 0.2, plough: 700, drag: 130, thud: 0.4),
    sky: SkyLook(
      image: "sky.jpg", sunElevation: 18.4, sunAzimuthInPanorama: 0.6409, intensity: 3,
      ambient: Color(0.052, 0.082, 0.15), sun: Color(6, 5.16, 4.08),
      fog: Fog(color: Color(0.42, 0.56, 0.78), sunTint: Color(2.3, 2.1, 1.85), density: 0.0021)
    ),
    spray: SprayLook(shade: Color(0.72, 0.84, 1.04), sunlit: Color(1, 0.86, 0.68), floating: 1, rolling: 0.55, bank: 1, clouds: 0.36, fromSlip: 0),
    tracks: TrackLook(color: Color(0.347, 0.434, 0.565), opacity: 0.34, fromSlip: 0),
    isPaved: false
  )

  static let sand = StageDefinition(
    name: "Desert Dunes",
    place: "Sahara",
    road: RoadPlan(
      bends: [
        [-40, 90, 60], [75, 50, 40], [-90, 40, 30], [110, 22, 80], [-55, 120, 100], [-30, 260, 60], [45, 300, 70], [-35, 280, 60],
        [30, 260, 90], [45, 100, 150], [-115, 18, 40], [60, 70, 95], [55, 45, 60], [-80, 55, 20], [-35, 28, 25], [120, 20, 95],
        [-60, 140, 50], [35, 280, 70], [-50, 300, 70], [25, 260, 80], [45, 60, 30], [-60, 95, 30], [-50, 25, 20],
        [110, 24, 95], [-40, 60, 10], [-70, 38, 30], [55, 110, 115], [60, 30, 20], [-120, 16, 50], [60, 80, 40], [50, 28, 12],
        [-65, 34, 12], [-40, 70, 115], [100, 26, 30], [-45, 60, 40],
      ],
      jumps: [(4, 28, 1.05), (11, 26, 0.85), (26, 30, 1.3)],
      chicanes: [(9, 54, -1), (23, 26, -1), (32, 36, 1)],
      widths: [(5, 8, 4.3), (9, 10, 4.8), (15, 16, 4.6), (17, 19, 4.3), (21, 24, 4.7), (24, 25, 3.1), (26, 27, 5), (29, 31, 3), (32, 33, 4.6)],
      rails: (valley: 0, hillside: 0),
      relief: Relief(climb: 1.15, bank: 0.34, cornerCut: 0, rolling: 0.7, hills: 25, dunes: 17, hillside: 0)
    ),
    grip: Grip(road: 1.12, loose: 0.58, frontBite: 14.4, rearBite: 11, rearGrip: 1, brakeSlide: 0, slide: 1, keepsTraction: false),
    hold: Hold(road: 1.06, loose: 0.6, peak: (0.2, 0.18), sliding: 1, spinning: 0.28),
    steering: Steering(speed: 11, rate: 7, recovery: 1, lock: 1.3),
    handbrake: HandbrakeFeel(strength: 1, widest: .infinity),
    sides: Sides(hold: 2000, stopping: 900, friction: 0.15, plough: 550, drag: 110, thud: 0.3),
    verge: tarmac.sides,
    sky: SkyLook(
      image: "sand-sky.jpg", sunElevation: 46.5, sunAzimuthInPanorama: 0.6785, intensity: 5.5,
      ambient: Color(0.09, 0.08, 0.085), sun: Color(6.6, 5.9, 4.7),
      fog: Fog(color: Color(0.74, 0.66, 0.58), sunTint: Color(1.7, 1.45, 1.1), density: 0.0013)
    ),
    spray: SprayLook(shade: Color(0.62, 0.42, 0.26), sunlit: Color(0.62, 0.45, 0.28), floating: 0.16, rolling: 0.55, bank: 1, clouds: 0.36, fromSlip: 0),
    tracks: TrackLook(color: Color(0.2, 0.12, 0.065), opacity: 0.3, fromSlip: 0),
    isPaved: false
  )

  static let tarmac = StageDefinition(
    name: "Alpine Pass",
    place: "The Alps",
    road: RoadPlan(
      bends: [
        [30, 110, 40], [-60, 70, 50], [50, 90, 90], [-65, 45, 30], [100, 19, 60], [-50, 280, 60], [-30, 320, 70], [35, 300, 60],
        [40, 120, 120], [-105, 18, 50], [65, 50, 25], [-40, 90, 20], [70, 38, 30], [-30, 130, 90], [40, 100, 25], [-100, 22, 40],
        [55, 60, 30], [50, 75, 110], [-110, 17, 45], [60, 240, 60], [25, 320, 70], [-40, 300, 70], [-35, 280, 60], [95, 24, 40],
        [-60, 48, 25], [-45, 95, 110], [110, 18, 45], [-65, 55, 20], [45, 80, 20], [-35, 120, 40],
      ],
      jumps: [],
      chicanes: [],
      widths: [(4, 4, 4.3), (9, 9, 4.3), (15, 15, 4.3), (18, 18, 4.3), (26, 26, 4.3)],
      rails: (valley: 62, hillside: 30),
      relief: Relief(climb: 0.85, bank: 0.1, cornerCut: 0, rolling: 0.7, hills: 35, dunes: 0, hillside: 26)
    ),
    grip: Grip(road: 1.5, loose: 0.7, frontBite: 14, rearBite: 20, rearGrip: 1.2, brakeSlide: 0.8, slide: 0.35, keepsTraction: true),
    hold: Hold(road: 1.65, loose: 0.8, peak: (0.135, 0.12), rear: 1.27, sliding: 0.96, spinning: 0.2),
    steering: Steering(speed: 5, rate: 0.8, recovery: 3.5, lock: 0.8),
    handbrake: HandbrakeFeel(strength: 0.7, widest: 0.4),
    sides: Sides(hold: 300, stopping: 200, friction: 0.1, plough: 130, drag: 90, thud: 0.1),
    sky: SkyLook(
      image: "green-sky.jpg", sunElevation: 42.8, sunAzimuthInPanorama: 0.6274, intensity: 3.3,
      ambient: Color(0.075, 0.095, 0.12), sun: Color(6.4, 5.9, 5),
      fog: Fog(color: Color(0.27, 0.36, 0.42), sunTint: Color(1.6, 1.5, 1.4), density: 0.0008)
    ),
    spray: SprayLook(shade: Color(0.4, 0.42, 0.44), sunlit: Color(0.45, 0.44, 0.42), floating: 0, rolling: 0.03, bank: 0.35, clouds: 0.92, fromSlip: 0.55),
    tracks: TrackLook(color: Color(0.012, 0.012, 0.013), opacity: 0.5, fromSlip: 0.6),
    isPaved: true
  )

  static let vargasen = StageDefinition(
    name: "Colin's Crest",
    place: "Vargåsen, Sweden",
    road: RoadPlan(
      bends: [], jumps: [], chicanes: [], widths: [],
      rails: (valley: 0, hillside: 0),
      relief: Relief(climb: 0, bank: 0.72, cornerCut: 0.9, rolling: 0.8, hills: 40, dunes: 0, hillside: 0),
      woodland: 0.25,
      mapped: MappedRoad(
        survey: .vargasen,
        jumps: [(4371, 1.5)],
        widths: [(250, 1880, 3.3), (1960, 2240, 4.3), (3800, 3990, 4.2), (4240, 4480, 4.6), (4560, 4780, 3.4)],
        fields: [(1950, 2230), (3800, 3980), (4180, 4560)],
        crowds: [4354, 4394],
        half: (2225, 4945)
      )
    ),
    grip: snow.grip,
    hold: snow.hold,
    steering: snow.steering,
    handbrake: snow.handbrake,
    sides: snow.sides,
    sky: snow.sky,
    spray: snow.spray,
    tracks: snow.tracks,
    isPaved: false
  )

  static let ouninpohja = StageDefinition(
    name: "Ouninpohja",
    place: "Finland",
    road: RoadPlan(
      bends: [], jumps: [], chicanes: [], widths: [],
      rails: (valley: 0, hillside: 0),
      relief: Relief(climb: 0, bank: 0, cornerCut: 0.6, rolling: 0.7, hills: 25, dunes: 0, hillside: 0, ditch: 0.45),
      mapped: MappedRoad(
        survey: .ouninpohja,
        jumps: [(767, 1.25), (2010, 1.05), (5965, 1.15)],
        widths: [(20, 1800, 4.5), (2600, 3350, 4.2), (3960, 5480, 3.4), (5560, 7450, 4.5)],
        fields: [(715, 900), (2450, 2740), (5560, 5730)],
        crowds: [750, 790],
        yellowHouse: (790, -21),
        half: (0, 3870)
      )
    ),
    grip: Grip(road: 1.05, loose: 0.6, frontBite: 11.7, rearBite: 9.25, rearGrip: 1, brakeSlide: 0, slide: 1, keepsTraction: false),
    hold: Hold(road: 1.2, loose: 0.75, peak: (0.17, 0.155), sliding: 0.98, spinning: 0.25),
    steering: Steering(speed: 8.5, rate: 7, recovery: 1, lock: 1.15),
    handbrake: HandbrakeFeel(strength: 1, widest: .infinity),
    sides: tarmac.sides,
    sky: SkyLook(
      image: "green-sky.jpg", sunElevation: 36.2, sunAzimuthInPanorama: 0.6274, intensity: 3.3,
      ambient: tarmac.sky.ambient, sun: tarmac.sky.sun, fog: tarmac.sky.fog, hasLowHills: true
    ),
    spray: SprayLook(shade: Color(0.5, 0.43, 0.34), sunlit: Color(0.62, 0.54, 0.43), floating: 0.16, rolling: 0.55, bank: 1, clouds: 0.36, fromSlip: 0),
    tracks: TrackLook(color: Color(0.17, 0.115, 0.07), opacity: 0.3, fromSlip: 0),
    isPaved: false
  )

  static let turini = StageDefinition(
    name: "Col de Turini",
    place: "French Alps",
    road: RoadPlan(
      bends: [], jumps: [], chicanes: [], widths: [],
      rails: (valley: 0, hillside: 0),
      relief: Relief(climb: 0, bank: 0.1, cornerCut: 0, rolling: 0.12, hills: 0, dunes: 0, hillside: 0),
      woodland: 0.35,
      mapped: MappedRoad(
        survey: .turini,
        jumps: [],
        widths: [(0, 7670, 3.4)],
        fields: [],
        crowds: [6705, 6745, 6787, 6828],
        half: (3640, 7390),
        mountain: Mountain(
          landscape: .turini,
          stretch: (300, 7390),
          ice: [(5905, 5945, 0.35), (6225, 6285, 0.4), (6440, 6475, 0.4), (6595, 6640, 0.45), (6880, 6925, 0.45), (7060, 7105, 0.4), (7215, 7250, 0.35)],
          clearings: [(310, 12), (3650, 12), (6775, 14), (7400, 12)]
        )
      )
    ),
    grip: tarmac.grip,
    hold: tarmac.hold,
    steering: tarmac.steering,
    handbrake: tarmac.handbrake,
    sides: tarmac.sides,
    sky: SkyLook(
      image: "green-sky.jpg", sunElevation: 34, sunAzimuthInPanorama: 0.6274, intensity: 3.1,
      ambient: Color(0.075, 0.095, 0.125), sun: Color(6.3, 5.7, 4.7),
      fog: Fog(color: Color(0.13, 0.2, 0.29), sunTint: Color(1.5, 1.4, 1.3), density: 0.00024), azimuth: -0.95
    ),
    spray: tarmac.spray,
    tracks: tarmac.tracks,
    isPaved: true
  )

  static let frost = StageDefinition(
    name: "Ploughed Road",
    place: "Lapland",
    road: RoadPlan(
      bends: [
        [20, 89, 50], [-45, 111, 50], [45, 84, 20], [-40, 96, 55], [70, 37, 40], [-80, 31, 20], [70, 37, 25], [-75, 44, 50],
        [45, 307, 65], [-30, 317, 60], [45, 262, 80], [-45, 250, 85], [65, 19, 30], [-75, 32, 30], [75, 39, 40], [-95, 22, 45],
        [90, 107, 45], [-70, 98, 30], [60, 98, 50], [-75, 105, 40], [80, 36, 20], [-80, 44, 25], [80, 20, 30], [-80, 32, 35],
        [90, 109, 55], [-90, 97, 30], [80, 114, 45], [-65, 115, 20],
      ],
      jumps: [], chicanes: [], widths: [],
      rails: (valley: 0, hillside: 0),
      relief: Relief(climb: 0.85, bank: 0.55, cornerCut: 0.9, rolling: 0.8, hills: 45, dunes: 0, hillside: 0)
    ),
    grip: snow.grip,
    hold: Hold(road: 1.2, loose: 0.65, peak: (0.155, 0.14), sliding: 0.96, spinning: 0.25),
    steering: snow.steering,
    handbrake: snow.handbrake,
    sides: snow.sides,
    sky: snow.sky,
    spray: SprayLook(shade: snow.spray.shade, sunlit: snow.spray.sunlit, floating: 0.6, rolling: 0.25, bank: 1, clouds: 0.5, fromSlip: 0.2),
    tracks: TrackLook(color: snow.tracks.color, opacity: 0.12, fromSlip: 0.3),
    isPaved: false
  )

  static let pasture = StageDefinition(
    name: "Shepherd's Road",
    place: "The Alps",
    road: RoadPlan(
      bends: [
        [-35, 114, 20], [70, 71, 50], [-75, 62, 60], [70, 115, 25], [-40, 241, 55], [25, 299, 145], [-30, 234, 60], [45, 37, 40],
        [-65, 40, 35], [70, 22, 25], [-85, 22, 45], [45, 303, 75], [25, 295, 70], [-40, 308, 60], [40, 311, 75], [-40, 85, 50],
        [65, 104, 45], [-75, 92, 25], [75, 111, 55], [-40, 309, 55], [-15, 301, 145], [30, 258, 55], [-60, 35, 30], [90, 40, 20],
        [-100, 25, 20], [100, 42, 25],
      ],
      jumps: [(5, 34, 1), (20, 33, 1.1)], chicanes: [], widths: [],
      rails: (valley: 0, hillside: 0),
      relief: Relief(climb: 0.85, bank: 0, cornerCut: 0.9, rolling: 0.7, hills: 35, dunes: 0, hillside: 12, ditch: 0.4)
    ),
    grip: ouninpohja.grip,
    hold: ouninpohja.hold,
    steering: ouninpohja.steering,
    handbrake: ouninpohja.handbrake,
    sides: ouninpohja.sides,
    sky: tarmac.sky,
    spray: ouninpohja.spray,
    tracks: ouninpohja.tracks,
    isPaved: false
  )
}

public enum StageId: String, CaseIterable, Sendable {
  case snow, sand, tarmac, vargasen, ouninpohja, turini, frost, pasture

  var hasSnow: Bool { self == .snow || self == .vargasen || self == .frost }

  public var definition: StageDefinition {
    switch self {
    case .snow: .snow
    case .sand: .sand
    case .tarmac: .tarmac
    case .vargasen: .vargasen
    case .ouninpohja: .ouninpohja
    case .turini: .turini
    case .frost: .frost
    case .pasture: .pasture
    }
  }
}

public enum StageLength: String, CaseIterable, Sendable { case full, half }

public struct Course: Hashable, Sendable {
  public let stage: StageId
  public let length: StageLength
  public let isNight: Bool
  /// Of a stage of the day, in days since 1970-01-01.
  public let day: Int?

  public init(stage: StageId, length: StageLength, isNight: Bool = false, day: Int? = nil) {
    (self.stage, self.length, self.isNight, self.day) = (stage, length, isNight, day)
  }

  public var name: String { "\(stage.rawValue)-\(length.rawValue)\(isNight ? "-night" : "")\(day.map { "-day\($0)" } ?? "")" }

  /// The same road in daylight.
  public var byDay: Course { Course(stage: stage, length: length, day: day) }

  /// Every course lets a car cut the corners as on snow, only snow has banks and tarmac keeps the width of a real road.
  public var road: RoadPlan {
    var plan = browserRoad
    plan.relief.cornerCut = StageDefinition.snow.road.relief.cornerCut
    if stage == .sand { plan.relief.bank = 0.08 }
    plan.hasPoles = stage.hasSnow || stage.definition.isPaved
    if stage.definition.isPaved || stage == .frost { (plan.widths, plan.cornerWidening) = ([], 0.25) }
    return plan
  }

  var browserRoad: RoadPlan {
    if let day { return dailyRoad(day, stage) }
    let plan = stage.definition.road
    if length == .full { return plan }
    if let mapped = plan.mapped {
      return RoadPlan(
        bends: [], jumps: [], chicanes: [], widths: [],
        rails: plan.rails, relief: plan.relief, woodland: plan.woodland, mapped: mapped.halved
      )
    }
    let kept = (plan.bends.count + 1) / 2
    return RoadPlan(
      bends: Array(plan.bends.prefix(kept)),
      jumps: plan.jumps.filter { $0.afterBend < kept },
      chicanes: plan.chicanes.filter { $0.afterBend < kept },
      widths: plan.widths.filter { $0.fromBend < kept }.map { ($0.fromBend, min($0.toBend, kept - 1), $0.halfWidth) },
      rails: plan.rails, relief: plan.relief
    )
  }
}
