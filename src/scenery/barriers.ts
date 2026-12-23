import { creaseNormals, extrude } from '../engine/geometry';
import { createMaterial } from '../engine/material';
import { Color, Matrix4 } from '../engine/math';
import { InstancedMesh } from '../engine/scene';
import type { StageId } from '../stages';
import { randomFrom, type TreeCollider } from '../trees';
import { paintTexture, projectMetreUvs, type Site } from './shared';

const SHARP_RADIUS = 30;
const SPACING = 1.16;
const PIECES = 9;
const THICKNESS = 0.4;
const GATE_OVERLAP = 0.4;
const BALE_LENGTH = 1.12;

const paintStraw = (context: CanvasRenderingContext2D) => {
  const random = randomFrom(21);
  context.fillStyle = '#a8863f';
  context.fillRect(0, 0, 512, 512);
  context.lineCap = 'round';
  for (let straw = 0; straw < 5200; straw++) {
    const x = random() * 512;
    const y = random() * 512;
    const angle = (random() - 0.5) * 1.1;
    const length = 14 + random() * 40;
    const tone = 0.55 + random() * 0.65;
    context.strokeStyle = `rgb(${214 * tone},${176 * tone},${92 * tone})`;
    context.lineWidth = 1 + random() * 2;
    context.beginPath();
    context.moveTo(x, y);
    context.lineTo(x + Math.cos(angle) * length, y + Math.sin(angle) * length);
    context.stroke();
  }
};

const buildBale = () => {
  const outline: [number, number][] = [[-0.52, -0.21], [0.52, -0.21], [0.52, 0.21], [-0.52, 0.21]];
  const bale = extrude(outline, { depth: 0.36, steps: 1, bevelSize: 0.06, bevelDepth: 0.06, bevelOffset: -0.06 });
  return projectMetreUvs(creaseNormals(bale.translate(0, 0, -0.18).rotateY(Math.PI / 2), 0.9));
};

export const createBarriers = (stage: StageId) => {
  const straw = paintTexture({ width: 512, height: 512, colors: 'srgb', paint: paintStraw });
  const geometry = buildBale();
  const material = createMaterial({ map: straw, bumpMap: straw, bumpScale: 2.5, roughness: 1 });

  const stack = (site: Site, colliders: TreeCollider[]) => {
    const { road } = site;
    const matrices: Matrix4[] = [];
    const colors: Color[] = [];
    const isHere = (arc: number) => {
      const z = road.zAtArc(arc);
      return z >= site.startZ && z < site.endZ;
    };
    const pile = (options: { arc: number; offset: number; turn: number; layers: number; radius: number; random: () => number }) => {
      const { arc, offset, turn, layers, radius, random } = options;
      const z = road.zAtArc(arc);
      const ground = site.settleAt(z, offset, road.at(z).heading + turn + (random() - 0.5) * 0.12);
      for (let layer = 0; layer < layers; layer++) {
        const matrix = new Matrix4().copy(ground);
        matrix.elements[12] += (random() - 0.5) * 0.08;
        matrix.elements[13] += (layer + 0.32) * THICKNESS;
        matrices.push(matrix);
        const tone = 0.85 + random() * 0.3;
        colors.push(new Color(tone, tone, tone));
      }
      const { x, z: placedZ } = road.place(arc, offset);
      colliders.push({ x, z: placedZ, radius });
    };

    for (const { middle, sign, radius } of stage === 'sand' ? road.bends : []) {
      if (radius > SHARP_RADIUS || !isHere(middle)) continue;
      const random = randomFrom(Math.round(middle));
      for (let piece = 0; piece < PIECES; piece++) {
        const arc = middle + (piece - (PIECES - 1) / 2) * SPACING * (1 - 4 / radius);
        const offset = -sign * (road.at(road.zAtArc(arc)).halfWidth + 1.35);
        const layers = piece % 2 === 1 || random() < 0.3 ? 1 : 2;
        pile({ arc, offset, turn: 0, layers, radius: 0.3, random });
      }
    }

    for (const { arc, side } of road.chicanes.flatMap(({ gates }) => gates)) {
      if (!isHere(arc)) continue;
      const random = randomFrom(Math.round(arc));
      const outer = road.at(road.zAtArc(arc)).halfWidth + 0.6;
      for (let reach = BALE_LENGTH / 2 - GATE_OVERLAP; reach < outer; reach += BALE_LENGTH) {
        pile({ arc, offset: side * reach, turn: Math.PI / 2, layers: 2, radius: 0.5, random });
      }
    }
    return new InstancedMesh(geometry, material, { matrices, colors });
  };

  return { stack };
};
