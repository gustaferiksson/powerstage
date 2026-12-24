// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "PowerstageRender",
  platforms: [.iOS(.v17), .tvOS(.v17), .macOS(.v14)],
  products: [.library(name: "PowerstageGame", targets: ["PowerstageRender", "PowerstageGame"])],
  dependencies: [.package(path: "../Core"), .package(path: "../Audio")],
  targets: [
    .target(name: "PowerstageRender", dependencies: [.product(name: "PowerstageCore", package: "Core")], resources: [.copy("Shaders")]),
    .target(name: "PowerstageGame", dependencies: ["PowerstageRender", .product(name: "PowerstageAudio", package: "Audio")]),
    .executableTarget(name: "render-scene", dependencies: ["PowerstageGame"]),
  ],
  swiftLanguageModes: [.v5]
)
