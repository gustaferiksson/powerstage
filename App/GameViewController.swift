import GameController
import Metal
import PowerstageCore
import PowerstageGame
import PowerstageRender
import QuartzCore
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

private let framesInFlight = 2

#if os(macOS)
final class MetalView: NSView {
  let metalLayer = CAMetalLayer()

  override func makeBackingLayer() -> CALayer { metalLayer }
}
#else
final class MetalView: UIView {
  override class var layerClass: AnyClass { CAMetalLayer.self }
  var metalLayer: CAMetalLayer { layer as! CAMetalLayer }
}
#endif

/// Launch arguments for tests: -stage snow|sand|tarmac, -height 1080, -autopilot YES, -hold YES, -view driver, -z metres, -bench YES, -fixed YES (no resolution scaling), -nohud YES, -seconds n.
final class GameViewController: GCEventViewController {
  private let metalView = MetalView(frame: .zero)
  private let hud = Hud()
  private let inFlight = DispatchSemaphore(value: framesInFlight)
  private let stats = FrameStats()
  private let options = UserDefaults.standard
  private var link: CADisplayLink?
  private var renderer: Renderer?
  private var game: Game?
  private var input = PadInput()
  private var lastTick = 0.0
  private var resolution = ResolutionScale()
  private var height = 1080
  private var needsSync = true

  override func loadView() {
    #if os(macOS)
    metalView.wantsLayer = true
    #endif
    view = metalView
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    controllerUserInteractionEnabled = false
    #if !os(macOS)
    UIApplication.shared.isIdleTimerDisabled = true
    #endif
    let seconds = options.double(forKey: "seconds")
    if seconds > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { exit(0) } }

    #if os(macOS)
    let hudController = NSHostingController(rootView: HudView(hud: hud))
    hudController.sizingOptions = []
    hudController.view.autoresizingMask = [.width, .height]
    NotificationCenter.default.addObserver(self, selector: #selector(pause), name: NSWindow.didResignKeyNotification, object: nil)
    #else
    let hudController = UIHostingController(rootView: HudView(hud: hud))
    hudController.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    hudController.view.backgroundColor = .clear
    NotificationCenter.default.addObserver(self, selector: #selector(pause), name: UIApplication.willResignActiveNotification, object: nil)
    #endif
    addChild(hudController)
    hudController.view.frame = view.bounds
    view.addSubview(hudController.view)
    #if !os(macOS)
    hudController.didMove(toParent: self)
    #endif
    hudController.view.isHidden = options.bool(forKey: "nohud")
    if !isTest {
      NotificationCenter.default.addObserver(self, selector: #selector(cloudChanged), name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: nil)
      NSUbiquitousKeyValueStore.default.synchronize()
    }

    if options.integer(forKey: "height") > 0 { height = options.integer(forKey: "height") }
    let layer = metalView.metalLayer
    layer.pixelFormat = .bgra8Unorm
    layer.framebufferOnly = true
    layer.maximumDrawableCount = 3
    layer.drawableSize = CGSize(width: height * 16 / 9, height: height)
    layer.isOpaque = true

    // Loading off the main thread: tvOS kills an app that blocks it for about 20 s at launch.
    let format = layer.pixelFormat
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      let result = Result { try makeGame(format: format) }
      DispatchQueue.main.async { self.open(result) }
    }
  }

  private var isTest: Bool { ["autopilot", "hold", "bench"].contains { options.bool(forKey: $0) } }

  @objc private func cloudChanged() {
    DispatchQueue.main.async { self.needsSync = true }
  }

  @objc private func pause() {
    if !isTest { game?.pause() }
  }

  private func makeGame(format: MTLPixelFormat) throws -> (Renderer, Game) {
    guard let device = MTLCreateSystemDefaultDevice() else { throw NSError(domain: "Metal is unavailable", code: 1) }
    let renderer = try Renderer(device: device, outputFormat: format)
    for step in ResolutionScale.steps.reversed() { try renderer.resize(height: Int(Double(height) * step)) }
    let defaults = isTest ? UserDefaults(suiteName: "test")! : .standard
    if isTest { defaults.removePersistentDomain(forName: "test") }
    let results = isTest ? Results(defaults: defaults, folder: FileManager.default.temporaryDirectory) : Results()
    return (renderer, Game(renderer: renderer, hud: hud, aspect: 16.0 / 9, settings: Settings(defaults: defaults), results: results, isTest: isTest, hasSoundAndRumble: !isTest, store: isTest ? nil : NSUbiquitousKeyValueStore.default))
  }

  private func open(_ result: Result<(Renderer, Game), Error>) {
    guard case .success(let (renderer, game)) = result else {
      if case .failure(let error) = result { fail(error) }
      return
    }
    metalView.metalLayer.device = renderer.device
    (self.renderer, self.game) = (renderer, game)
    let started = CACurrentMediaTime()
    game.enter(StageId(rawValue: options.string(forKey: "stage") ?? "") ?? .snow) { [self] error in
      if let error { return fail(error) }
      NSLog("GAME loaded in %.1f s on %@", CACurrentMediaTime() - started, renderer.device.name)
      if isTest { startTest(game) }
      if !options.bool(forKey: "bench") { return run() }
      DispatchQueue.global(qos: .userInitiated).async { [self] in
        do { try benchmark(renderer, game, height: height) } catch { NSLog("GAME bench failed: %@", String(describing: error)) }
        DispatchQueue.main.async { self.run() }
      }
    }
  }

  private func startTest(_ game: Game) {
    game.start()
    if options.double(forKey: "z") > 0 { game.place(at: options.double(forKey: "z")) }
    if let view = CameraView.allCases.first(where: { String(describing: $0) == options.string(forKey: "view") }) { game.view = view }
  }

  private func fail(_ error: Error) {
    NSLog("GAME failed: %@", String(describing: error))
    hud.failure = String(describing: error)
  }

  private func run() {
    #if os(macOS)
    let link = metalView.displayLink(target: self, selector: #selector(tick))
    #else
    let link = CADisplayLink(target: self, selector: #selector(tick))
    #endif
    link.add(to: .main, forMode: .common)
    self.link = link
  }

  /// Renders without presenting, back to back, because the GPU clocks down to just meet the display when it has time to spare.
  private func benchmark(_ renderer: Renderer, _ game: Game, height: Int) throws {
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: height * 16 / 9, height: height, mipmapped: false)
    descriptor.usage = .renderTarget
    descriptor.storageMode = .private
    guard let target = renderer.device.makeTexture(descriptor: descriptor), let stage = game.stage else { return }
    let (frames, warmUp) = (300, 30)
    var (started, cpu) = (CACurrentMediaTime(), 0.0)
    var passes: [String: Double] = [:]
    for frame in 0..<frames + warmUp {
      if frame == warmUp { (started, cpu) = (CACurrentMediaTime(), 0) }
      inFlight.wait()
      let begun = CACurrentMediaTime()
      game.step(1.0 / 60, controls: nil, lines: height)
      guard let commands = renderer.queue.makeCommandBuffer() else { return }
      try renderer.render(scene: stage.scene, camera: stage.chase.camera, film: game.film(delta: 1.0 / 60), time: stage.world.time, commands: commands) { target }
      commands.addCompletedHandler { [inFlight] _ in inFlight.signal() }
      commands.commit()
      cpu += CACurrentMediaTime() - begun
    }
    let wall = CACurrentMediaTime() - started
    for _ in 0..<40 {
      for _ in 0..<8 { game.step(1.0 / 60, controls: nil, lines: height) }
      for (name, milliseconds) in try renderer.profile(scene: stage.scene, camera: stage.chase.camera, film: game.film(delta: 1.0 / 60), time: stage.world.time, output: target) {
        passes[name, default: 0] += milliseconds / 40
      }
    }
    let split = passes.sorted { $0.value > $1.value }.map { String(format: "%@ %.1f", $0.key, $0.value) }.joined(separator: ", ")
    NSLog("GAME bench %d lines: %.1f ms a frame, cpu %.1f, gpu by pass: %@", height, wall * 1000 / Double(frames), cpu * 1000 / Double(frames), split)
  }

  @objc private func tick(_ link: CADisplayLink) {
    let now = CACurrentMediaTime()
    let delta = min(0.05, max(0.001, now - lastTick))
    lastTick = now
    guard let renderer, let game else { return }
    #if os(macOS)
    guard metalView.window?.isKeyWindow == true else {
      if hud.mode == .driving { pause() }
      return
    }
    #endif
    if needsSync, game.syncCareer() { needsSync = false }
    let controls = readInput(game, now: now)
    // The last frame stays up while paused.
    guard hud.mode != .paused, let stage = game.stage, let scene = game.shownScene, let camera = game.shownCamera, let commands = renderer.queue.makeCommandBuffer() else { return }
    inFlight.wait()
    #if !os(tvOS)
    let size = metalView.bounds.size
    guard size.width > 0, size.height > 0 else {
      inFlight.signal()
      return
    }
    let aspect = Double(size.width / size.height)
    stage.chase.camera.aspect = aspect
    let drawableSize = CGSize(width: Int(Double(height) * aspect), height: height)
    if metalView.metalLayer.drawableSize != drawableSize { metalView.metalLayer.drawableSize = drawableSize }
    do {
      try renderer.resize(height: Int(Double(height) * ResolutionScale.steps[resolution.step]), aspect: aspect)
    } catch {
      inFlight.signal()
      return fail(error)
    }
    #endif
    let gpuWait = CACurrentMediaTime() - now
    var waited = gpuWait
    game.step(delta, controls: controls, lines: renderer.lines)
    game.refreshHud(delta: delta)

    var drawable: CAMetalDrawable?
    do {
      try renderer.render(scene: scene, camera: camera, film: game.film(delta: delta), time: stage.world.time, commands: commands) {
        let asked = CACurrentMediaTime()
        drawable = metalView.metalLayer.nextDrawable()
        waited += CACurrentMediaTime() - asked
        return drawable?.texture
      }
    } catch {
      NSLog("GAME render failed: %@", String(describing: error))
    }
    if let drawable { commands.present(drawable) }
    commands.addCompletedHandler { [stats, inFlight] done in
      stats.recordGpu(seconds: done.gpuEndTime - done.gpuStartTime)
      if let error = done.error { NSLog("GAME GPU error: %@", String(describing: error)) }
      inFlight.signal()
    }
    commands.commit()
    stats.recordFrame(startedAt: now, scriptSeconds: CACurrentMediaTime() - now - waited)
    if !options.bool(forKey: "fixed"), resolution.update(waited: gpuWait, interval: link.targetTimestamp - link.timestamp) {
      try? renderer.resize(height: Int(Double(height) * ResolutionScale.steps[resolution.step]), aspect: stage.chase.camera.aspect)
    }
    guard let summary = stats.takeSummary() else { return }
    let counts = renderer.counts
    NSLog("GAME %@  %d lines  %@  heat %d  draws %d+%d  ktris %d+%d  at %.0f m", summary, renderer.lines, isTest ? "autopilot" : "controller", ProcessInfo.processInfo.thermalState.rawValue, counts.draws, counts.shadowDraws, counts.triangles / 1000, counts.shadowTriangles / 1000, game.arc)
  }

  /// Nil hands the car to the autopilot.
  private func readInput(_ game: Game, now: Double) -> Controls? {
    let (reading, canDrive) = readPad()
    if hud.hasPad && !canDrive { pause() }
    if hud.hasPad != canDrive { hud.hasPad = canDrive }
    for action in input.poll(reading, now: now, isMenu: hud.mode != .driving) { game.press(action) }
    #if os(tvOS)
    // On the title screen the system gets the menu button, which must lead out of the app there.
    controllerUserInteractionEnabled = hud.isAtTop
    #endif

    if options.bool(forKey: "hold") { return Controls(handbrake: 1) }
    return isTest ? nil : input.controls(reading)
  }
}
