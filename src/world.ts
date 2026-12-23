import { createDesert } from './desert';
import { Color } from './engine/math';
import { Group } from './engine/scene';
import { createGroundMaterial } from './ground';
import type { Road } from './road';
import { createRoadsideChunk } from './roadside';
import { createScenery } from './scenery';
import type { StageId } from './stages';
import { CHUNK_LENGTH, createTerrainChunk } from './terrain';
import { createForest, type TreeCollider } from './trees';

const CHUNKS_AHEAD = 17;
const CHUNKS_BEHIND = 3;
const LONGEST_FRAME = 0.05;

const ANISOTROPY = 6;
const FORESTS = {
  snow: { snowfall: 420, foliage: new Color(1, 1, 1) },
  tarmac: { snowfall: 0, foliage: new Color(1.15, 1.6, 0.95) },
};

export const createWorld = async (road: Road, stage: StageId) => {
  const clock = { time: 0 };
  const [terrainMaterial, plants, scenery] = await Promise.all([
    createGroundMaterial(stage, ANISOTROPY),
    stage === 'sand' ? createDesert(road) : createForest(road, FORESTS[stage]),
    createScenery(road, stage, clock),
  ]);
  const root = new Group();
  let lastUpdate = performance.now();

  const buildChunk = (index: number) => {
    const terrain = createTerrainChunk(road, index, terrainMaterial);
    const trees = plants.createChunk(index);
    const roadside = createRoadsideChunk(road, index, stage);
    const sights = scenery.createSceneryChunk(index);
    root.add(terrain, trees.group, roadside.group, sights.group);
    const dispose = () => {
      root.remove(terrain, trees.group, roadside.group, sights.group);
      terrain.geometry.setIndex(null);
      terrain.geometry.dispose();
      trees.dispose();
      roadside.dispose();
      sights.dispose();
    };
    const setDistance = (distance: number) => {
      trees.setDistance(distance);
      sights.setDistance(distance);
    };
    return { colliders: [...trees.colliders, ...sights.colliders], setDistance, dispose };
  };
  const chunks = new Map<number, ReturnType<typeof buildChunk>>();

  const update = (z: number, maxBuilds: number) => {
    const now = performance.now();
    clock.time += Math.min(LONGEST_FRAME, (now - lastUpdate) / 1000);
    lastUpdate = now;

    const current = Math.floor(z / CHUNK_LENGTH);
    for (const [index, chunk] of chunks) {
      if (index >= current - CHUNKS_BEHIND && index <= current + CHUNKS_AHEAD) continue;
      chunk.dispose();
      chunks.delete(index);
    }

    const wanted = Array.from({ length: CHUNKS_AHEAD + CHUNKS_BEHIND + 1 }, (_, step) => current - CHUNKS_BEHIND + step);
    const missing = wanted.filter((index) => !chunks.has(index)).sort((a, b) => Math.abs(a - current) - Math.abs(b - current));
    for (const index of missing.slice(0, maxBuilds)) chunks.set(index, buildChunk(index));

    for (const [index, chunk] of chunks) chunk.setDistance(Math.abs((index + 0.5) * CHUNK_LENGTH - z));
  };

  const treesNear = (z: number): TreeCollider[] => {
    const current = Math.floor(z / CHUNK_LENGTH);
    return [current - 1, current, current + 1].flatMap((index) => chunks.get(index)?.colliders ?? []);
  };

  return { root, update, treesNear };
};
