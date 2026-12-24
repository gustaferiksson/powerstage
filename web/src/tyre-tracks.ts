import { BufferAttribute, BufferGeometry } from './engine/geometry';
import { createMaterial, type StandardMaterial } from './engine/material';
import { Color, type Vector3 } from './engine/math';
import { Mesh } from './engine/scene';
import { Texture } from './engine/texture';
import type { VehicleState } from './physics';
import type { Road } from './road';
import type { StageDefinition } from './stages';

const SEGMENTS = 700;
const SPACING = 0.3;
const HALF_WIDTH = 0.105;

const paintTread = () => {
  const canvas = document.createElement('canvas');
  canvas.width = 128;
  canvas.height = 128;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  const edges = context.createLinearGradient(0, 0, 128, 0);
  edges.addColorStop(0, 'rgba(255,255,255,0)');
  edges.addColorStop(0.16, 'rgba(255,255,255,0.75)');
  edges.addColorStop(0.84, 'rgba(255,255,255,0.75)');
  edges.addColorStop(1, 'rgba(255,255,255,0)');
  context.fillStyle = edges;
  context.fillRect(0, 0, 128, 128);
  context.globalCompositeOperation = 'source-atop';
  context.fillStyle = 'rgba(105,125,150,0.8)';
  for (let row = 0; row < 8; row++) {
    for (let block = 0; block < 4; block++) context.fillRect(20 + block * 24, row * 16 + (block % 2) * 7, 17, 9);
  }
  return new Texture(canvas, { isRepeating: true, anisotropy: 8 });
};

const createRibbon = (material: StandardMaterial) => {
  const vertices = SEGMENTS * 4;
  const geometry = new BufferGeometry();
  const position = new BufferAttribute(new Float32Array(vertices * 3), 3).makeDynamic();
  const normal = new BufferAttribute(new Float32Array(vertices * 3), 3);
  const uv = new BufferAttribute(new Float32Array(vertices * 2), 2);
  const indices = new Uint32Array(SEGMENTS * 6);
  for (let segment = 0; segment < SEGMENTS; segment++) {
    const base = segment * 4;
    indices.set([base, base + 1, base + 2, base + 1, base + 3, base + 2], segment * 6);
    uv.setXY(base, 0, 0);
    uv.setXY(base + 1, 1, 0);
    uv.setXY(base + 2, 0, 1.2);
    uv.setXY(base + 3, 1, 1.2);
    for (let corner = 0; corner < 4; corner++) normal.setXYZ(base + corner, 0, 1, 0);
  }
  geometry.setAttribute('position', position);
  geometry.setAttribute('normal', normal);
  geometry.setAttribute('uv', uv);
  geometry.setIndex(new BufferAttribute(indices, 1));
  const mesh = new Mesh(geometry, material);
  mesh.frustumCulled = false;
  mesh.receiveShadow = true;
  mesh.renderOrder = 1;
  return { mesh, position, last: { x: 0, z: 0, isDown: false }, edge: [0, 0, 0, 0, 0, 0], next: 0 };
};

export const createTyreTracks = (road: Road, look: StageDefinition['tracks']) => {
  const material = createMaterial({
    map: paintTread(),
    color: new Color(...look.color),
    isTransparent: true,
    opacity: look.opacity,
    writesDepth: false,
    roughness: 0.55,
    polygonOffset: -4,
  });
  const ribbons = [0, 1, 2, 3].map(() => createRibbon(material));

  const update = (state: VehicleState, origin: Vector3) => {
    state.wheels.forEach((wheel, index) => {
      const ribbon = ribbons[index];
      const { last } = ribbon;
      if (wheel.load <= 0 || wheel.slip < look.fromSlip) {
        last.isDown = false;
        return;
      }
      const moveX = wheel.x - last.x;
      const moveZ = wheel.z - last.z;
      const distance = Math.hypot(moveX, moveZ);
      if (last.isDown && distance < SPACING) return;

      const height = road.heightAt(wheel.x, wheel.z) - origin.y + 0.018;
      const sideX = (moveZ / (distance || 1)) * HALF_WIDTH;
      const sideZ = (-moveX / (distance || 1)) * HALF_WIDTH;
      const x = wheel.x - origin.x;
      const z = wheel.z - origin.z;
      const edge = [x + sideX, height, z + sideZ, x - sideX, height, z - sideZ];
      if (last.isDown && distance < 3) {
        const base = ribbon.next * 12;
        ribbon.position.array.set(ribbon.edge, base);
        ribbon.position.array.set(edge, base + 6);
        ribbon.position.addUpdateRange(base, 12);
        ribbon.position.needsUpdate = true;
        ribbon.next = (ribbon.next + 1) % SEGMENTS;
      }
      ribbon.edge = edge;
      Object.assign(last, { x: wheel.x, z: wheel.z, isDown: true });
    });
  };

  const shift = (offset: Vector3) => {
    for (const ribbon of ribbons) {
      ribbon.mesh.geometry.translate(offset.x, offset.y, offset.z);
      ribbon.position.clearUpdateRanges();
      ribbon.position.needsUpdate = true;
      ribbon.last.isDown = false;
    }
  };

  return { objects: ribbons.map((ribbon) => ribbon.mesh), update, shift };
};
