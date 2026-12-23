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
// eye, look: x,y,z of a free camera. race=yes: with countdown and finish screen. title=yes: do not start. pad=no: as without a controller. pause=yes. finish=yes: go to the finish first. hud=yes: draw the HUD on top.
let arguments = CommandLine.arguments
guard arguments.count >= 4, let id = StageId(rawValue: arguments[2]), let steps = Int(arguments[3]), let device = MTLCreateSystemDefaultDevice() else {
  fatalError("usage: render-scene <png> <snow|sand|tarmac> <steps> [name=value ...]")
}
let options = Dictionary(uniqueKeysWithValues: arguments.dropFirst(4).map { argument in
  let parts = argument.split(separator: "=", maxSplits: 1).map(String.init)
  return (parts[0], parts[1])
})
let (width, height) = (1600, 900)
let delta = 1.0 / 60

func writePNG(_ texture: MTLTexture, hud: CGImage?, to url: URL) {
  var pixels = [UInt8](repeating: 0, count: width * height * 4)
  texture.getBytes(&pixels, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
  let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
  let image = CGImage(
    width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: info, provider: CGDataProvider(data: Data(pixels) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
  let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: image.colorSpace!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  let frame = CGRect(x: 0, y: 0, width: width, height: height)
  canvas.draw(image, in: frame)
  if let hud { canvas.draw(hud, in: frame) }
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
  defaults.set(parts[0], forKey: "powerstage.v4.best.\(id.rawValue)-full")
  try parts[1].write(to: folder.appendingPathComponent("powerstage-v4-ghost-\(id.rawValue)-full.txt"), atomically: true, encoding: .utf8)
}

var started = Date()
let renderer = try Renderer(device: device, outputFormat: .bgra8Unorm)
try renderer.resize(height: height)
let hud = Hud()
hud.hasPad = options["pad"] != "no"
let game = Game(
  renderer: renderer, hud: hud, aspect: Double(width) / Double(height), settings: Settings(defaults: defaults), results: Results(defaults: defaults, folder: folder),
  isTest: options["race"] == nil)
game.open(try game.build(id))
guard let stage = game.stage else { fatalError("No stage") }
print("loaded in", Date().timeIntervalSince(started))

if options["title"] == nil { game.start() }
if let view = CameraView.allCases.first(where: { String(describing: $0) == options["view"] }) { game.view = view }
if let z = options["z"].flatMap(Double.init) { game.place(at: z) }
if options["finish"] != nil { game.place(at: stage.road.zAtArc(stage.road.finishArc - 60)) }
for _ in 0..<steps {
  game.step(delta, controls: nil, lines: height)
  game.refreshHud(delta: delta)
}
if let back = options["back"].flatMap(Double.init) {
  game.place(at: stage.vehicle.state.z - back)
  game.step(delta, controls: nil, lines: height)
}
if options["pause"] != nil { game.pause() }
// The build queue runs in real time, the steps above do not.
started = Date()
stage.world.fill(stage.vehicle.state.z)
print("filled in", Date().timeIntervalSince(started))

if let eye = vector("eye"), let look = vector("look") {
  let (camera, target) = (stage.chase.camera, look - stage.origin)
  camera.position = eye - stage.origin
  camera.fov = 45
  camera.viewShift = SIMD2()
  camera.lookAt(target.x, target.y, target.z)
  camera.update()
}

let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
descriptor.usage = [.renderTarget, .shaderRead]
descriptor.storageMode = .shared
guard let target = device.makeTexture(descriptor: descriptor), let commands = renderer.queue.makeCommandBuffer() else { fatalError("No target") }
try renderer.render(scene: stage.scene, camera: stage.chase.camera, film: game.film(delta: delta), time: stage.world.time, commands: commands) { target }
commands.commit()
commands.waitUntilCompleted()
if let error = commands.error { fatalError("\(error)") }
let state = stage.vehicle.state
print("state", state.x, state.y, state.z, state.forwardSpeed, "time", stage.world.time, "race", game.race?.time ?? 0, hud.mode)
print("GPU", (commands.gpuEndTime - commands.gpuStartTime) * 1000, "ms", renderer.counts)
writePNG(target, hud: options["hud"] == nil ? nil : MainActor.assumeIsolated { hudImage(hud) }, to: URL(fileURLWithPath: arguments[1]))
defaults.removePersistentDomain(forName: suite)
try FileManager.default.removeItem(at: folder)
