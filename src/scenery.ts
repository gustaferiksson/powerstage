import { Group, InstancedMesh, Mesh } from './engine/scene';
import { createArch } from './scenery/arch';
import { createBirches } from './scenery/birches';
import { createBoulders } from './scenery/boulders';
import { createCottages } from './scenery/cottage';
import { createSite, paintRoughGrain } from './scenery/shared';
import { createSpectators } from './scenery/spectators';
import type { TreeCollider } from './trees';

export const createScenery = async () => {
  const boulders = await createBoulders();
  const birches = createBirches();
  const grain = paintRoughGrain();
  const cottages = createCottages(grain);
  const spectators = createSpectators(grain);
  const arch = createArch(grain);

  const createSceneryChunk = (index: number) => {
    const site = createSite(index);
    const colliders: TreeCollider[] = [];
    const group = new Group();
    group.position.set(site.originX, 0, site.startZ);
    const objects = [
      boulders.scatter(site, colliders),
      birches.scatter(site, colliders),
      cottages.settle(site, colliders),
      spectators.gather(site, colliders),
      arch.raise(site),
    ].flat();
    for (const object of objects) group.add(object);
    group.traverse((object) => {
      if (!(object instanceof Mesh)) return;
      object.castShadow = true;
      object.receiveShadow = true;
    });

    const dispose = () => {
      group.traverse((object) => {
        if (object instanceof InstancedMesh) object.dispose();
      });
    };
    return { group, colliders, dispose };
  };

  return { createSceneryChunk };
};
