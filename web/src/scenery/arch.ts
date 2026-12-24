import { createFlatTube } from '../engine/geometry';
import { createMaterial } from '../engine/material';
import { Vector3 } from '../engine/math';
import { Mesh } from '../engine/scene';
import type { Texture } from '../engine/texture';
import { CHUNK_LENGTH } from '../terrain';
import { paintTexture, type Site } from './shared';

const ARCH_Z = 34;
const HALF_SPAN = 5;
const CREST = 5.6;
const FOOT = -0.6;
const CORNER = 1.5;
const RADIUS = 0.56;

const paintArch = (context: CanvasRenderingContext2D, label: string) => {
  const { width, height } = context.canvas;
  context.fillStyle = '#c4122c';
  context.fillRect(0, 0, width, height);
  context.fillStyle = '#f1f3f5';
  for (const edge of [0.335, 0.665]) context.fillRect(width * edge - 22, 0, 44, height);
  context.fillStyle = '#14171c';
  context.fillRect(0, 0, width * 0.13, height);
  context.fillRect(width * 0.87, 0, width * 0.13, height);

  const write = (text: string, options: { x: number; y: number; size: number; angle: number }) => {
    context.save();
    context.translate(options.x, options.y);
    context.rotate(options.angle);
    context.font = `italic 800 ${options.size}px "Avenir Next Condensed", "Helvetica Neue", sans-serif`;
    context.textAlign = 'center';
    context.textBaseline = 'middle';
    context.fillStyle = '#f7f8fa';
    context.fillText(text, 0, 0);
    context.restore();
  };
  for (const [y, angle] of [[0, 0], [height / 2, Math.PI], [height, 0]]) {
    write('POWERSTAGE', { x: width / 2, y, size: 218, angle });
    write(label, { x: width * 0.215, y, size: 200, angle });
    write(label, { x: width * 0.785, y, size: 200, angle });
  }
};

const tracePath = (points: number) => {
  const straight = HALF_SPAN - CORNER;
  const shoulder = CREST - CORNER;
  const bend = Array.from({ length: 65 }, (_, step) => {
    const along = step / 64;
    return new Vector3(-HALF_SPAN + CORNER * along * along, CREST - CORNER * (1 - along) ** 2, 0);
  });
  const half = [new Vector3(-HALF_SPAN, FOOT, 0), ...bend];
  const corners = [...half, ...half.toReversed().map(({ x, y }) => new Vector3(-x, y, 0))];
  const lengths = corners.slice(1).map((corner, index) => corner.distanceTo(corners[index]));
  const total = 2 * (shoulder - FOOT + straight) + 2 * lengths.slice(1, 65).reduce((sum, length) => sum + length, 0);
  let segment = 0;
  let passed = 0;
  return Array.from({ length: points }, (_, point) => {
    const distance = (point / (points - 1)) * total;
    while (segment < lengths.length - 1 && passed + lengths[segment] < distance) passed += lengths[segment++];
    return corners[segment].clone().lerp(corners[segment + 1], Math.min(1, (distance - passed) / lengths[segment]));
  });
};

const inflate = () => {
  const geometry = createFlatTube({ path: tracePath(261), radius: RADIUS, sides: 40 });
  const { position, normal, uv } = geometry.attributes;
  for (let vertex = 0; vertex < position.count; vertex++) {
    const along = uv.getX(vertex) * 16;
    const seam = Math.abs(along - Math.round(along)) * 1.18;
    const around = uv.getY(vertex) * Math.PI * 2;
    const pinch = -0.05 * Math.exp(-((seam / 0.05) ** 2));
    const wrinkle = 0.012 * Math.sin(around * 19 + Math.round(along) * 2) * Math.exp(-seam / 0.13);
    const swell = pinch + wrinkle;
    position.setXYZ(
      vertex,
      position.getX(vertex) + normal.getX(vertex) * swell,
      position.getY(vertex) + normal.getY(vertex) * swell,
      position.getZ(vertex) + normal.getZ(vertex) * swell,
    );
  }
  geometry.computeVertexNormals();
  return geometry;
};

export const createArch = (grain: Texture) => {
  const printArch = (label: string) => {
    const map = paintTexture({ width: 4096, height: 832, colors: 'srgb', paint: (context) => paintArch(context, label) });
    return createMaterial({ map, roughness: 0.42, bumpMap: grain, bumpScale: 0.6 });
  };
  const start = printArch('START');
  const finish = printArch('FINISH');
  const geometry = inflate();

  const raise = (site: Site) => {
    const finishZ = site.road.zAtArc(site.road.finishArc);
    const gate = [{ z: ARCH_Z, material: start }, { z: finishZ, material: finish }].find(({ z }) => z >= site.startZ && z < site.startZ + CHUNK_LENGTH);
    if (!gate) return [];
    const row = site.road.at(gate.z);
    const arch = new Mesh(geometry, gate.material);
    arch.name = 'arch';
    arch.position.set(row.x - site.originX, row.elevation, gate.z - site.startZ);
    arch.rotation.y = row.heading;
    return [arch];
  };

  return { raise };
};
