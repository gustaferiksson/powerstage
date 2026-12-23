import Foundation
import Metal

struct RenderError: Error {
  let message: String
}

/// Compiles the bundled shader text at run time, because the offline Metal compiler is a separate Xcode download.
final class ShaderLibrary {
  let device: MTLDevice
  private let lock = NSLock()
  private var libraries: [String: MTLLibrary] = [:]
  private var pipelines: [String: MTLRenderPipelineState] = [:]

  init(device: MTLDevice) {
    self.device = device
  }

  func library(file: String, macros: [String]) throws -> MTLLibrary {
    let key = ([file] + macros).joined(separator: " ")
    if let known = lock.withLock({ libraries[key] }) { return known }

    guard let folder = Bundle.module.resourceURL?.appendingPathComponent("Shaders") else { throw RenderError(message: "The shaders are missing") }
    let sources = try ["Common.metal", file].map { try String(contentsOf: folder.appendingPathComponent($0), encoding: .utf8) }
    let options = MTLCompileOptions()
    options.preprocessorMacros = Dictionary(uniqueKeysWithValues: macros.map { ($0, NSNumber(value: 1)) })
    let library = try device.makeLibrary(source: sources.joined(separator: "\n"), options: options)
    lock.withLock { libraries[key] = library }
    return library
  }

  /// `key` must name everything `configure` depends on besides the file and macros.
  func pipeline(
    _ key: String, file: String, vertex: String, fragment: String?, macros: [String] = [],
    configure: (MTLRenderPipelineDescriptor) -> Void
  ) throws -> MTLRenderPipelineState {
    let fullKey = ([key, file, vertex, fragment ?? "none"] + macros).joined(separator: " ")
    if let known = lock.withLock({ pipelines[fullKey] }) { return known }

    let library = try library(file: file, macros: macros)
    let descriptor = MTLRenderPipelineDescriptor()
    descriptor.label = fullKey
    descriptor.vertexFunction = library.makeFunction(name: vertex)
    descriptor.fragmentFunction = fragment.flatMap(library.makeFunction)
    configure(descriptor)
    let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
    lock.withLock { pipelines[fullKey] = pipeline }
    return pipeline
  }
}
