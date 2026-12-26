import CoreGraphics
import Foundation
import ImageIO
import Metal
import PowerstageCore
import PowerstageGame
import PowerstageRender
import SwiftUI
import UniformTypeIdentifiers

// render-scene <png> <stage> <steps of 1/60 s on autopilot> [name=value ...]
// z: start here. view: a camera. best: a file with "times;trail" as the browser version stores it. back: metres to fall behind at the end.
// car: golf, volvo, escort, delta, impreza, quattro or yaris. studio=yes: a sheet of the car standing still, from five sides and from the driver's seat. garage=yes: show the rally service garage, with livery=n: in that livery. screen=career, seasons, deals, daily or driver: that menu.
// eye, look: x,y,z of a free camera. race=yes: with countdown and finish screen. title=yes: do not start. pad=no: as without a controller. pause=yes. finish=yes: go to the finish first. hud=yes: draw the HUD on top.
// day=n: the road of that day, days since 1970, instead of the stage.
// trial=next,left,back: a test drive, with these buttons pressed a second apart. trial=no presses none.
// spray=no: without snow and dust, which fall differently every time. night=yes: after dark. brake=n: brake for n steps at the end. profile=n: the median GPU time of each pass over n frames.
let arguments = CommandLine.arguments
guard arguments.count >= 4, let id = StageId(rawValue: arguments[2]), let steps = Int(arguments[3]), let device = MTLCreateSystemDefaultDevice() else {
  fatalError("usage: render-scene <png> <snow|sand|tarmac|vargasen|ouninpohja|turini|frost|pasture> <steps> [name=value ...]")
}
let options = Dictionary(uniqueKeysWithValues: arguments.dropFirst(4).map { argument in
  let parts = argument.split(separator: "=", maxSplits: 1).map(String.init)
  return (parts[0], parts[1])
})
let (width, height) = (1600, 900)
let delta = 1.0 / 60

func readImage(_ texture: MTLTexture) -> CGImage {
  var pixels = [UInt8](repeating: 0, count: width * height * 4)
  texture.getBytes(&pixels, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
  let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
  return CGImage(
    width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: info, provider: CGDataProvider(data: Data(pixels) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
}

func writePNG(width: Int, height: Int, to url: URL, _ draw: (CGContext) -> Void) {
  let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  draw(canvas)
  let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
  CGImageDestinationAddImage(destination, canvas.makeImage()!, nil)
  CGImageDestinationFinalize(destination)
}

func vector(_ name: String) -> Vector3? {
  guard let parts = options[name]?.split(separator: ",").compactMap({ Double($0) }), parts.count == 3 else { return nil }
  return Vector3(parts[0], parts[1], parts[2])
}

@MainActor
func hudImage(_ hud: Hud) -> CGImage? {
  let renderer = ImageRenderer(content: HudView(hud: hud).padding(.horizontal, 80).padding(.vertical, 60).frame(width: 1920, height: 1080))
  renderer.scale = CGFloat(height) / 1080
  return renderer.cgImage
}

let suite = "render-scene-\(ProcessInfo.processInfo.processIdentifier)"
let defaults = UserDefaults(suiteName: suite)!
defaults.removePersistentDomain(forName: suite)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
if let best = options["best"] {
  let parts = try String(contentsOfFile: best, encoding: .utf8).split(separator: ";", maxSplits: 1).map(String.init)
  defaults.set(parts[0], forKey: "powerstage.v5.best.\(id.rawValue)-full")
  try parts[1].write(to: folder.appendingPathComponent("powerstage-v5-ghost-\(id.rawValue)-full.txt"), atomically: true, encoding: .utf8)
}

guard let car = CarId(rawValue: options["car"] ?? "yaris") else { fatalError("No such car") }
var started = Date()
let renderer = try Renderer(device: device, outputFormat: .bgra8Unorm)
try renderer.resize(height: height)
let hud = Hud()
hud.hasPad = options["pad"] != "no"
let settings = Settings(defaults: defaults)
let daily = options["day"].flatMap(Int.init).map(Course.daily)
settings.isNight = daily?.isNight ?? (options["night"] != nil)
if options["trial"] != nil { settings.length = .half }
let game = Game(
  renderer: renderer, hud: hud, aspect: Double(width) / Double(height), settings: settings, results: Results(defaults: defaults, folder: folder),
  car: car, isTest: options["race"] == nil)
if let daily { game.open(try game.build(daily)) } else { game.open(try game.build(id)) }
guard var stage = game.stage else { fatalError("No stage") }
print("loaded in", Date().timeIntervalSince(started))

let isGarage = options["garage"] == "yes"
if isGarage {
  game.openGarage()
  // The cars are measured in the background.
  for _ in 0..<20 { game.refreshHud(delta: delta); RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
} else if let screen = options["screen"] {
  switch screen {
  case "deals": game.openDeals()
  case "daily": game.openDaily()
  case "driver": game.openDriver()
  case "seasons": game.openSeasons()
  case "reset": game.openReset()
  default: game.openCareer()
  }
  // The road of the day is measured in the background.
  RunLoop.main.run(until: Date().addingTimeInterval(3))
} else if let presses = options["trial"] {
  let actions: [String: Action] = ["next": .next, "previous": .previous, "left": .left, "right": .right, "up": .up, "down": .down, "back": .back, "restart": .restart, "pause": .pause]
  game.openTrial()
  for press in [nil] + presses.split(separator: ",").compactMap({ actions[String($0)] }) {
    if let press { game.press(press) }
    // Cars and stages are built in the background.
    RunLoop.main.run(until: Date().addingTimeInterval(1))
    while hud.mode == .loading { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
    for _ in 0..<60 { game.step(delta, controls: nil, lines: height); game.refreshHud(delta: delta) }
    stage = game.stage!
    print("trial", press.map(String.init(describing:)) ?? "start", stage.id, "at", Int(game.arc), "m", Int(stage.vehicle.state.forwardSpeed * 3.6), "km/h", Int(stage.vehicle.spec.mass), "kg", hud.mode)
  }
} else if options["title"] == nil {
  game.start()
}
if let view = CameraView.allCases.first(where: { String(describing: $0) == options["view"] }) { game.view = view }
if !isGarage, let z = options["z"].flatMap(Double.init) ?? (options["studio"] == nil ? nil : 1500) { game.place(at: z) }
if !isGarage, options["finish"] != nil { game.place(at: stage.road.zAtArc(stage.road.finishArc - 60)) }
for _ in 0..<steps {
  game.step(delta, controls: nil, lines: height)
  game.refreshHud(delta: delta)
}
if !isGarage, let back = options["back"].flatMap(Double.init) {
  game.place(at: stage.road.stationNear(stage.vehicle.state.x, stage.vehicle.state.z) - back)
  game.step(delta, controls: nil, lines: height)
}
for _ in 0..<(options["slide"].flatMap(Int.init) ?? 0) { game.step(delta, controls: Controls(throttle: 0.6, steer: 1, handbrake: 1), lines: height) }
for _ in 0..<(options["brake"].flatMap(Int.init) ?? 0) { game.step(delta, controls: Controls(brake: 0.8), lines: height) }
if options["pause"] != nil { game.pause() }
// The build queue runs in real time, the steps above do not.
if !isGarage {
  started = Date()
  stage.world.fill(stage.road.stationNear(stage.vehicle.state.x, stage.vehicle.state.z))
  print("filled in", Date().timeIntervalSince(started))
}

let dressed = isGarage ? options["livery"].flatMap(Int.init).map { livery -> Garage in
  let (room, rig) = (createGarage(), CarRig(car, livery: livery))
  room.scene.add(rig.root)
  room.place(rig)
  return room
} : nil
let activeScene = dressed?.scene ?? game.shownScene ?? stage.scene
let activeCamera = dressed?.camera ?? game.shownCamera ?? stage.chase.camera
let activeOrigin = isGarage ? Vector3() : stage.origin

if isGarage {
  var garageMeshes: [Mesh] = []
  for child in activeScene.children where child.children.isEmpty {
    if let mesh = child as? Mesh { garageMeshes.append(mesh) }
  }
  let triangles = garageMeshes.reduce(0) { $0 + ($1.geometry.index?.count ?? $1.geometry.position.count) / 3 }
  print("garage", triangles, "triangles", garageMeshes.count, "meshes")
}

if let eye = vector("eye"), let look = vector("look") {
  let target = look - activeOrigin
  activeCamera.position = eye - activeOrigin
  activeCamera.fov = options["fov"].flatMap(Double.init) ?? 45
  activeCamera.viewShift = SIMD2()
  activeCamera.lookAt(target.x, target.y, target.z)
  activeCamera.update()
}

if options["spray"] == "no" { for points in stage.spray.objects { points.visible = false } }

let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
descriptor.usage = [.renderTarget, .shaderRead]
descriptor.storageMode = .shared
guard let target = device.makeTexture(descriptor: descriptor) else { fatalError("No target") }

if let rounds = options["profile"].flatMap(Int.init) {
  let measured = try (0..<rounds).map { _ in
    try renderer.profile(scene: stage.scene, camera: stage.chase.camera, film: game.film(delta: delta), time: stage.world.time, output: target)
  }
  for (pass, name) in measured[0].map(\.name).enumerated() { print("median", name, measured.map { $0[pass].milliseconds }.sorted()[rounds / 2]) }
}

func takePicture() throws -> CGImage {
  guard let commands = renderer.queue.makeCommandBuffer() else { fatalError("No commands") }
  try renderer.render(scene: activeScene, camera: activeCamera, film: game.film(delta: delta), time: stage.world.time, commands: commands) { target }
  commands.commit()
  commands.waitUntilCompleted()
  if let error = commands.error { fatalError("\(error)") }
  print("GPU", (commands.gpuEndTime - commands.gpuStartTime) * 1000, "ms", renderer.counts)
  return readImage(target)
}

func takeCarPictures() throws -> [CGImage] {
  for _ in 0..<90 { game.step(delta, controls: Controls(), lines: height) }
  let state = stage.vehicle.state
  let middle = Vector3(state.x, state.y + 0.62, state.z) - stage.origin
  let outside = try [(0.0, 0.75), (0.62, 1.5), (.pi / 2, 0.75), (.pi - 0.62, 1.5), (.pi, 0.75)].map { turn, eyeHeight in
    let camera = stage.chase.camera
    let angle = state.yaw + turn
    camera.position = middle + Vector3(sin(angle) * 8.5, eyeHeight - 0.62, cos(angle) * 8.5)
    camera.fov = 19
    camera.up = Vector3(0, 1, 0)
    camera.viewShift = SIMD2()
    camera.lookAt(middle.x, middle.y, middle.z)
    camera.update()
    return try takePicture()
  }
  game.view = .driver
  for _ in 0..<30 { game.step(delta, controls: Controls(), lines: height) }
  return try outside + [takePicture()]
}

let state = stage.vehicle.state
print("state", state.x, state.y, state.z, state.forwardSpeed, "time", stage.world.time, "race", game.race?.time ?? 0, hud.mode)
let output = URL(fileURLWithPath: arguments[1])
if options["studio"] != nil {
  let pictures = try takeCarPictures()
  var meshes: [Mesh] = []
  createCar(car).root.traverse { if let mesh = $0 as? Mesh { meshes.append(mesh) } }
  let triangles = meshes.reduce(0) { $0 + ($1.geometry.index?.count ?? $1.geometry.position.count) / 3 }
  print("car", car, triangles, "triangles", meshes.count, "meshes", Set(meshes.map { ObjectIdentifier($0.material) }).count, "materials")
  writePNG(width: width * 2, height: height * 3, to: output) { canvas in
    for (index, picture) in pictures.enumerated() {
      canvas.draw(picture, in: CGRect(x: index % 2 * width, y: (2 - index / 2) * height, width: width, height: height))
    }
  }
} else {
  let picture = try takePicture()
  let overlay = options["hud"] == nil ? nil : MainActor.assumeIsolated { hudImage(hud) }
  let frame = CGRect(x: 0, y: 0, width: width, height: height)
  writePNG(width: width, height: height, to: output) { canvas in
    canvas.draw(picture, in: frame)
    if let overlay { canvas.draw(overlay, in: frame) }
  }
}
defaults.removePersistentDomain(forName: suite)
try FileManager.default.removeItem(at: folder)
