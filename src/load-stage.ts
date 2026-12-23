import { createChaseCamera } from './chase-camera';
import { Vector3 } from './engine/math';
import { Scene } from './engine/scene';
import { createPaceNotes } from './pacenotes';
import { createVehicle } from './physics';
import type { Road } from './road';
import { createSky } from './sky';
import { createSpray } from './spray';
import { STAGES, type StageId } from './stages';
import { createTyreTracks } from './tyre-tracks';
import { createWorld } from './world';

const REBASE_DISTANCE = 800;

export const loadStage = async (id: StageId, road: Road) => {
  const { grip, steering, handbrake, sides, sky: look, spray: sprayLook, tracks: trackLook } = STAGES[id];
  const [{ sky, followShadows }, world] = await Promise.all([createSky(look), createWorld(road, id)]);
  const scene = new Scene();
  scene.sky = sky;
  const vehicle = createVehicle(road, { grip, steering, handbrake, sides });
  const spray = createSpray({ sunDirection: sky.sun.direction, spray: sprayLook });
  const tracks = createTyreTracks(road, trackLook);
  const origin = new Vector3();
  scene.add(world.root, ...spray.objects, ...tracks.objects);

  const rebase = () => {
    const { x, y, z } = vehicle.state;
    if (Math.hypot(x - origin.x, z - origin.z) < REBASE_DISTANCE) return;
    const next = new Vector3(Math.round(x), Math.round(y), Math.round(z));
    const shift = origin.clone().sub(next);
    spray.shift(shift);
    tracks.shift(shift);
    origin.copy(next);
    world.root.position.copy(origin).negate();
  };

  return { id, road, scene, world, vehicle, spray, tracks, origin, rebase, followShadows, chase: createChaseCamera(road), paceNotes: createPaceNotes(road) };
};

export type Stage = Awaited<ReturnType<typeof loadStage>>;
