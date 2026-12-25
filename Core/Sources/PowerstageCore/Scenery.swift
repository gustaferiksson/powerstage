import Foundation

private let BOULDER_DISTANCE = 170.0
private let SHADOW_DISTANCE = 90.0
private let LIFE_DISTANCE = 330.0

struct Sights {
  let group: Node
  let colliders: [Collider]
  let setDistance: (Double) -> Void
}

final class Scenery {
  private let road: Road
  private let boulders: Boulders
  private let birches: Birches?
  private let cottages: Cottages?
  private let spectators: Spectators
  private let barriers: Barriers?
  private let herd: Herd?
  private let paddock: Paddock
  private let smoke = Smoke()
  private let arch: Arch

  init(_ road: Road, _ stage: StageId) throws {
    self.road = road
    let boulders = BackgroundTask { try Boulders(stage) }
    let birches = BackgroundTask { stage.hasSnow || stage == .ouninpohja ? Birches(hasLeaves: !stage.hasSnow) : nil }
    let barriers = BackgroundTask { stage == .sand ? Barriers() : nil }
    let herd = BackgroundTask { stage == .vargasen || stage == .turini ? nil : Herd(stage) }
    let grain = paintRoughGrain()
    let cottages = BackgroundTask { stage == .sand ? nil : Cottages(grain, hasSnow: stage.hasSnow) }
    let paddock = BackgroundTask { Paddock(grain) }
    let arch = BackgroundTask { Arch(grain) }
    spectators = Spectators(grain, stage)
    self.boulders = try boulders.value()
    self.birches = try birches.value()
    self.barriers = try barriers.value()
    self.herd = try herd.value()
    self.cottages = try cottages.value()
    self.paddock = try paddock.value()
    self.arch = try arch.value()
  }

  func createChunk(_ index: Int) -> Sights {
    let site = Site(road, index)
    var colliders: [Collider] = []
    let group = Node()
    group.position = Vector3(site.originX, 0, site.originZ)

    let rocks = boulders.scatter(site, &colliders)
    let home = cottages?.settle(site, &colliders)
    let crowd = spectators.gather(site, &colliders)
    let bales = barriers.map { [$0.stack(site, &colliders)] } ?? []
    let animals = herd.map { [$0.graze(site, &colliders)] } ?? []
    let camp = paddock.pitch(site, &colliders)
    let plumes = smoke.rise(site, from: home?.chimney)
    let life = ((crowd?.objects ?? []) + bales + animals + camp + [plumes]).filter { !$0.matrices.isEmpty }

    group.add(rocks)
    group.add(birches?.scatter(site, &colliders) ?? [])
    if let home { group.add(home.cottage) }
    group.add(life)
    group.add(arch.raise(site))
    group.traverse { object in
      guard let mesh = object as? Mesh else { return }
      mesh.castShadow = !mesh.material.isTransparent
      mesh.receiveShadow = true
    }

    return Sights(group: group, colliders: colliders) { distance in
      for rock in rocks { rock.visible = distance < BOULDER_DISTANCE }
      for mesh in life {
        mesh.visible = distance < LIFE_DISTANCE
        mesh.castShadow = distance < SHADOW_DISTANCE && !mesh.material.isTransparent
      }
      crowd?.setDistance(distance)
    }
  }
}
