import { Group, InstancedMesh, Mesh } from './engine/scene';
import type { Road } from './road';
import { createArch } from './scenery/arch';
import { createBarriers } from './scenery/barriers';
import { createBirches } from './scenery/birches';
import { createBoulders } from './scenery/boulders';
import { createCottages } from './scenery/cottage';
import { createHerd } from './scenery/herd';
import { createPaddock } from './scenery/paddock';
import type { Clock } from './scenery/sculpt';
import { createSite, paintRoughGrain } from './scenery/shared';
import { createSmoke } from './scenery/smoke';
import { createSpectators } from './scenery/spectators';
import type { StageId } from './stages';
import type { TreeCollider } from './trees';

const BOULDER_DISTANCE = 170;
const SHADOW_DISTANCE = 90;
const LIFE_DISTANCE = 330;

export const createScenery = async (road: Road, stage: StageId, clock: Clock) => {
  const boulders = await createBoulders(stage);
  const birches = stage === 'snow' ? createBirches() : null;
  const grain = paintRoughGrain();
  const cottages = stage === 'sand' ? null : createCottages(grain, { hasSnow: stage === 'snow' });
  const spectators = createSpectators({ grain, stage, clock });
  const barriers = stage === 'sand' ? createBarriers() : null;
  const herd = createHerd(stage, clock);
  const paddock = createPaddock(grain, clock);
  const smoke = createSmoke(clock);
  const arch = createArch(grain);

  const createSceneryChunk = (index: number) => {
    const site = createSite(road, index);
    const colliders: TreeCollider[] = [];
    const group = new Group();
    group.position.set(site.originX, 0, site.startZ);
    const rocks = boulders.scatter(site, colliders);
    const cottage = cottages?.settle(site, colliders);
    const crowd = spectators.gather(site, colliders);
    const life = [
      ...(crowd?.objects ?? []),
      ...(barriers ? [barriers.stack(site, colliders)] : []),
      herd.graze(site, colliders),
      ...paddock.pitch(site, colliders),
      smoke.rise(site, cottage?.chimney ?? null),
    ].filter(({ matrices }) => matrices.length > 0);
    group.add(...rocks, ...(birches?.scatter(site, colliders) ?? []), ...(cottage?.objects ?? []), ...life, ...arch.raise(site));
    group.traverse((object) => {
      if (!(object instanceof Mesh)) return;
      object.castShadow = !object.material.isTransparent;
      object.receiveShadow = true;
    });

    const setDistance = (distance: number) => {
      for (const rock of rocks) rock.visible = distance < BOULDER_DISTANCE;
      for (const mesh of life) {
        mesh.visible = distance < LIFE_DISTANCE;
        mesh.castShadow = distance < SHADOW_DISTANCE && !mesh.material.isTransparent;
      }
      crowd?.setDistance(distance);
    };
    const dispose = () => {
      group.traverse((object) => {
        if (object instanceof InstancedMesh) object.dispose();
      });
    };
    return { group, colliders, setDistance, dispose };
  };

  return { createSceneryChunk };
};
