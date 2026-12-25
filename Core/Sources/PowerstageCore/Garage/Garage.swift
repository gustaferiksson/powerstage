import Foundation
import simd

public final class Garage {
  public let scene: Scene
  public let camera: PerspectiveCamera
  private var clock = 0.0

  init(scene: Scene, camera: PerspectiveCamera) {
    self.scene = scene
    self.camera = camera
    updateCamera()
  }

  public func update(delta: Double) {
    clock += delta
    updateCamera()
  }

  public func updateCamera() {
    let angle = 0.35 + sin(clock * 0.14) * 0.055
    let distance = 8.45 + sin(clock * 0.09) * 0.15
    let eyeHeight = 1.48 + sin(clock * 0.11 + 0.7) * 0.07
    camera.position = Vector3(sin(angle) * distance, eyeHeight, cos(angle) * distance - 0.2)
    camera.up = Vector3(0, 1, 0)
    camera.fov = 38
    camera.viewShift = SIMD2(camera.aspect > 1.2 ? -0.345 : 0, 0.03)
    camera.lookAt(0, 0.68, -0.3)
    camera.update()
  }

  public func place(_ rig: CarRig) {
    rig.park(at: Vector3(0, 0, 0), yaw: 0, steer: 0.16)
  }
}

public func createGarage() -> Garage {
  let scene = Scene()
  let (left, right, back, front, height) = GARAGE_BOUNDS
  let spanX = right - left
  let spanZ = front - back
  let midX = (left + right) * 0.5
  let midZ = (back + front) * 0.5

  let keyDirection = SIMD3<Float>(0.3, 0.87, 0.39)
  let keyLength = simd_length(keyDirection)
  scene.sky = Sky(
    panorama: paintGaragePanorama(),
    rotation: 0,
    intensity: 4.1,
    ambient: Color(0.011, 0.009, 0.008),
    fog: Fog(color: Color(0.022, 0.019, 0.016), sunTint: Color(1, 1, 1), density: 0.009),
    sun: Sun(
      direction: keyDirection / keyLength,
      color: Color(2.25, 1.98, 1.62),
      distance: 13,
      shadow: ShadowSettings(size: 1024, radius: 7.5, far: 26, bias: -0.0005, normalBias: 0.02, spread: 2.8)
    )
  )
  scene.sky?.sun.target = SIMD3(-0.3, 0, -0.8)

  scene.lights = [
    PointLight(position: SIMD3(1.3, 3.45, 1.45), color: Color(11.5, 9.9, 7.8), radius: 11.0),
    PointLight(position: SIMD3(-1.3, 3.45, -1.65), color: Color(9.2, 7.9, 6.3), radius: 10.5),
    PointLight(position: SIMD3(-1.3, 3.45, 1.45), color: Color(7.6, 6.6, 5.4), radius: 10.0),
    PointLight(position: SIMD3(-2.45, 2.0, -4.3), color: Color(11.5, 8.2, 4.8), radius: 6.2),
    PointLight(position: SIMD3(0.95, 3.45, -2.5), color: Color(8.8, 7.6, 5.9), radius: 8.8),
    PointLight(position: SIMD3(-4.8, 3.45, -2.6), color: Color(5.2, 4.7, 4.1), radius: 8.5),
  ]

  let floorMaps = paintGarageFloor()
  let floor = Mesh(
    createPlane(width: spanX, height: spanZ).rotateX(-.pi / 2).translate(midX, 0, midZ),
    StandardMaterial {
      $0.map = floorMaps.map
      $0.roughnessMap = floorMaps.roughness
      $0.bumpMap = floorMaps.bump
      $0.bumpScale = 1.4
      $0.roughness = 0.85
    }
  )
  floor.receiveShadow = true

  let backMaps = paintBackWall()
  let backWall = Mesh(
    createPlane(width: spanX, height: height).translate(midX, height * 0.5, back),
    StandardMaterial {
      $0.map = backMaps.map
      $0.bumpMap = backMaps.bump
      $0.bumpScale = 1.6
      $0.roughness = 0.84
    }
  )
  backWall.receiveShadow = true

  let sideMaps = paintSideWall()
  let leftWall = createPlane(width: spanZ, height: height).rotateY(.pi / 2).translate(left, height * 0.5, midZ)
  let rightWall = createPlane(width: spanZ, height: height).rotateY(-.pi / 2).translate(right, height * 0.5, midZ)
  let frontWall = createPlane(width: spanX, height: height).rotateY(.pi).translate(midX, height * 0.5, front)
  let sideWalls = Mesh(
    mergeGeometries([leftWall, rightWall, frontWall]),
    StandardMaterial {
      $0.map = sideMaps.map
      $0.bumpMap = sideMaps.bump
      $0.bumpScale = 1.5
      $0.roughness = 0.85
    }
  )
  sideWalls.receiveShadow = true

  let ceiling = Mesh(
    createPlane(width: spanX, height: spanZ).rotateX(.pi / 2).translate(midX, height, midZ),
    StandardMaterial {
      $0.color = Color(hex: 0x16181c)
      $0.roughness = 0.92
    }
  )

  scene.add(floor, backWall, sideWalls, ceiling)
  scene.add(buildGarageProps())

  let camera = PerspectiveCamera(near: 0.12, far: 60)
  camera.aspect = 16.0 / 9
  return Garage(scene: scene, camera: camera)
}
