import { createCar } from '../web/src/car';
import { createCarRig } from '../web/src/car-rig';
import { createForest } from '../web/src/trees';
import { createDesert } from '../web/src/desert';
import { createRoad, type RoadPlan } from '../web/src/road';
import { STAGE_IDS, STAGES } from '../web/src/stages';
import { createScenery } from '../web/src/scenery';
import { createRoadsideChunk } from '../web/src/roadside';
import { createTyreTracks } from '../web/src/tyre-tracks';
import { createSpray } from '../web/src/spray';
import { createCockpit } from '../web/src/car/cockpit';
import { Color, Vector3 } from '../web/src/engine/math';
const out: Record<string, string> = {};
const seen = new Set();
const save = (name: string, t: any) => { if (!t || seen.has(t.image) || !(t.image instanceof HTMLCanvasElement)) return; seen.add(t.image); out[name] = t.image.toDataURL('image/png'); };
const walk = (prefix: string, root: any) => { let i = 0; root.traverse((o: any) => { const m = o.material; if (!m) return; i++; for (const k of ['map','bumpMap','emissiveMap','normalMap']) save(prefix + '-' + i + '-' + k, m[k]); if (m.uniforms) save(prefix + '-puff', m.uniforms.puff); }); };
(window as any).run = async () => {
  const rig = createCarRig(); walk('rig', rig.root); createCockpit(rig.car); walk('cockpit', rig.root);
  for (const id of STAGE_IDS) {
    const road = createRoad(STAGES[id].road as RoadPlan);
    const plants = id === 'sand' ? createDesert(road) : await createForest(road, id === 'snow' ? { snowfall: 420, foliage: new Color(1, 1, 1) } : { snowfall: 0, foliage: new Color(1.15, 1.6, 0.95) });
    for (let i = 0; i < 20; i++) walk('plants-' + id + i, plants.createChunk(i).group);
    walk('tracks-' + id, createTyreTracks(road, STAGES[id].tracks).objects[0]);
    for (let i = 0; i < 100; i++) walk('roadside-' + id + i, createRoadsideChunk(road, i, id).group);
    const s = await createScenery(road, id, { time: 0 }); for (let i = 0; i < 110; i++) walk('scenery-' + id + i, s.createSceneryChunk(i).group);
  }
  return out;
};
