import { Group } from './engine/scene';
import { createRoadsideChunk } from './roadside';
import { createScenery } from './scenery';
import { CHUNK_LENGTH, createTerrainChunk, createTerrainMaterial } from './terrain';
import { createForest, type TreeCollider } from './trees';

const CHUNKS_AHEAD = 17;
const CHUNKS_BEHIND = 3;
const BOULDER_DISTANCE = 170;

export const createWorld = async (anisotropy: number) => {
  const [terrainMaterial, forest, scenery] = await Promise.all([createTerrainMaterial(anisotropy), createForest(), createScenery()]);
  const root = new Group();

  const buildChunk = (index: number) => {
    const terrain = createTerrainChunk(index, terrainMaterial);
    const trees = forest.createForestChunk(index);
    const roadside = createRoadsideChunk(index);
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
    const boulders = sights.group.children.find((object) => object.name === 'boulders');
    const setDistance = (distance: number) => {
      trees.setDistance(distance);
      if (boulders) boulders.visible = distance < BOULDER_DISTANCE;
    };
    return { colliders: [...trees.colliders, ...sights.colliders], setDistance, dispose };
  };
  const chunks = new Map<number, ReturnType<typeof buildChunk>>();

  const update = (z: number, maxBuilds: number) => {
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
