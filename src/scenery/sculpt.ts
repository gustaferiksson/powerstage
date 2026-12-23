import { BufferAttribute, BufferGeometry } from '../engine/geometry';
import { createMaterial } from '../engine/material';
import { Vector3 } from '../engine/math';

export type Point = [number, number, number];
export type Clock = { time: number };

export const smoothUnion = (a: number, b: number, blend: number) => {
  const mixing = Math.max(0, Math.min(1, 0.5 + (0.5 * (b - a)) / blend));
  return b * (1 - mixing) + a * mixing - blend * mixing * (1 - mixing);
};

export const taperedCapsule = (point: Point, from: Point, to: Point, radii: [number, number]) => {
  const axis = [to[0] - from[0], to[1] - from[1], to[2] - from[2]];
  const away = [point[0] - from[0], point[1] - from[1], point[2] - from[2]];
  const along = (away[0] * axis[0] + away[1] * axis[1] + away[2] * axis[2]) / (axis[0] ** 2 + axis[1] ** 2 + axis[2] ** 2);
  const t = Math.max(0, Math.min(1, along));
  return Math.hypot(away[0] - axis[0] * t, away[1] - axis[1] * t, away[2] - axis[2] * t) - (radii[0] + (radii[1] - radii[0]) * t);
};

export const ellipsoid = (point: Point, centre: Point, radii: Point) =>
  (Math.hypot((point[0] - centre[0]) / radii[0], (point[1] - centre[1]) / radii[1], (point[2] - centre[2]) / radii[2]) - 1) * Math.min(...radii);

type Sculpture = {
  cell: number;
  from: Point;
  to: Point;
  distance: (point: Point) => number;
  garment?: (point: Point) => [number, number, number, number];
};

const STEEPEST = 1.6;
const CORNERS = Array.from({ length: 8 }, (_, corner) => [corner & 1, (corner >> 1) & 1, corner >> 2]);
const EDGES = CORNERS.flatMap((_, corner) => [1, 2, 4].filter((bit) => !(corner & bit)).map((bit) => [corner, corner | bit]));

export const sculpt = ({ cell: size, from, to, distance, garment }: Sculpture) => {
  const [columns, rows, layers] = [0, 1, 2].map((axis) => Math.ceil((to[axis] - from[axis]) / size));
  const strideZ = columns * rows;
  const field = new Float32Array(strideZ * layers);
  for (let cell = 0; cell < field.length; ) {
    const column = cell % columns;
    const y = Math.floor(cell / columns) % rows;
    const value = distance([from[0] + column * size, from[1] + y * size, from[2] + Math.floor(cell / strideZ) * size]);
    const run = Math.min(columns - column, Math.max(1, Math.floor(Math.abs(value) / (size * STEEPEST))));
    field.fill(value, cell, cell + run);
    cell += run;
  }

  const vertexOf = new Int32Array(field.length).fill(-1);
  const positions: number[] = [];
  const normals: number[] = [];
  const garments: number[] = [];
  const indices: number[] = [];
  const strides = [1, columns, strideZ];
  const values = new Float32Array(8);

  for (let z = 1; z < layers - 1; z++) {
    for (let y = 1; y < rows - 1; y++) {
      for (let x = 1; x < columns - 1; x++) {
        const cell = x + y * columns + z * strideZ;
        CORNERS.forEach(([cx, cy, cz], corner) => {
          values[corner] = field[cell + cx + cy * columns + cz * strideZ];
        });
        const inside = values.filter((value) => value < 0).length;
        if (inside === 0 || inside === 8) continue;

        const centre: Point = [0, 0, 0];
        let crossings = 0;
        for (const [a, b] of EDGES) {
          if (values[a] < 0 === values[b] < 0) continue;
          const t = values[a] / (values[a] - values[b]);
          for (const axis of [0, 1, 2]) centre[axis] += CORNERS[a][axis] + (CORNERS[b][axis] - CORNERS[a][axis]) * t;
          crossings++;
        }
        const point: Point = [
          from[0] + (x + centre[0] / crossings) * size,
          from[1] + (y + centre[1] / crossings) * size,
          from[2] + (z + centre[2] / crossings) * size,
        ];
        const step = Math.min(0.02, size * 0.3);
        const normal = new Vector3(
          distance([point[0] + step, point[1], point[2]]) - distance([point[0] - step, point[1], point[2]]),
          distance([point[0], point[1] + step, point[2]]) - distance([point[0], point[1] - step, point[2]]),
          distance([point[0], point[1], point[2] + step]) - distance([point[0], point[1], point[2] - step]),
        ).normalize();
        vertexOf[cell] = positions.length / 3;
        positions.push(...point);
        normals.push(normal.x, normal.y, normal.z);
        if (garment) garments.push(...garment(point));
      }
    }
  }

  for (let cell = 0; cell < field.length; cell++) {
    if (vertexOf[cell] < 0) continue;
    for (const axis of [0, 1, 2]) {
      const isInside = field[cell] < 0;
      if (isInside === field[cell + strides[axis]] < 0) continue;
      const u = strides[(axis + 1) % 3];
      const v = strides[(axis + 2) % 3];
      const quad = [vertexOf[cell], vertexOf[cell - u], vertexOf[cell - u - v], vertexOf[cell - v]];
      if (quad.some((vertex) => vertex < 0)) continue;
      const [a, b, c, d] = isInside ? quad : quad.toReversed();
      indices.push(a, b, c, a, c, d);
    }
  }

  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new BufferAttribute(new Float32Array(positions), 3));
  geometry.setAttribute('normal', new BufferAttribute(new Float32Array(normals), 3));
  if (garment) geometry.setAttribute('garment', new BufferAttribute(new Float32Array(garments), 4));
  geometry.setIndex(indices);
  return geometry;
};

export const createPaintedMaterial = (options: { clock: Clock; roughness: number; vertex?: string; tint: string }) =>
  createMaterial({
    roughness: options.roughness,
    hooks: {
      uniforms: options.clock,
      vertexDeclarations: `
        uniform float time;
        varying vec3 vShape;
        varying vec3 vMood;`,
      vertex: `
        vShape = position;
        vMood = fract( sin( vec3( 12.9, 78.2, 37.7 ) * ( instanceMatrix[ 3 ].x * 0.31 + instanceMatrix[ 3 ].z ) ) * 437.5 );
        ${options.vertex ?? ''}`,
      declarations: `
        varying vec3 vShape;
        varying vec3 vMood;
        float gloss;`,
      tint: `
        gloss = 0.0;
        ${options.tint}`,
      roughness: 'roughnessFactor = mix( roughnessFactor, 0.08, gloss );',
    },
  });
