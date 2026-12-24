// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "PowerstageAudio",
  platforms: [.iOS(.v17), .tvOS(.v17), .macOS(.v14)],
  products: [.library(name: "PowerstageAudio", targets: ["PowerstageAudio"])],
  dependencies: [.package(path: "../Core")],
  targets: [
    .target(name: "RenderAtomics"),
    .target(name: "PowerstageAudio", dependencies: ["RenderAtomics", .product(name: "PowerstageCore", package: "Core")]),
    .testTarget(name: "PowerstageAudioTests", dependencies: ["PowerstageAudio"], resources: [.copy("Golden")]),
  ],
  swiftLanguageModes: [.v5]
)
