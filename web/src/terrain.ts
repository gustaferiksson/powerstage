import { BufferAttribute, BufferGeometry } from './engine/geometry';
import type { StandardMaterial } from './engine/material';
import { Mesh } from './engine/scene';
import { type Road, ROAD_HALF_WIDTH, smoothstep } from './road';

export const CHUNK_LENGTH = 40;
const ROWS = 50;
const ROW_STEP = CHUNK_LENGTH / ROWS;
const UV_PERIOD = 120;
const MAX_OFFSET = 430;
const PLAIN_ROAD = 1.6;

const halfColumns: number[] = [];
for (let offset = 0, step = 0.2; offset < MAX_OFFSET; offset += step) {
  halfColumns.push(offset);
  if (offset > 6.4) step *= 1.13;
}
const columns = [...halfColumns.slice(1).reverse().map((offset) => -offset), ...halfColumns];

const indices: number[] = [];
for (let row = 0; row < ROWS; row++) {
  for (let column = 0; column < columns.length - 1; column++) {
    const a = row * columns.length + column;
    const c = a + columns.length;
    indices.push(a, c, a + 1, a + 1, c, c + 1);
  }
}
const sharedIndex = new BufferAttribute(new Uint32Array(indices), 1);

export const createTerrainChunk = (road: Road, index: number, material: StandardMaterial) => {
  const startZ = index * CHUNK_LENGTH;
  const originX = road.at(startZ).x;
  const width = columns.length;
  const rows = Array.from({ length: ROWS + 3 }, (_, row) => road.at(startZ + (row - 1) * ROW_STEP));

  const xs = new Float64Array(rows.length * width);
  const ys = new Float64Array(rows.length * width);
  const sides = new Float32Array(rows.length * width);
  const alongs = new Float32Array(rows.length * width);
  rows.forEach((row, rowIndex) => {
    columns.forEach((offset, column) => {
      const vertex = rowIndex * width + column;
      const stretch = 1 / row.cos + (1 - 1 / row.cos) * smoothstep(10, 160, Math.abs(offset));
      const side = Math.sign(offset) * smoothstep(1.4, ROAD_HALF_WIDTH, Math.abs(offset));
      const x = row.x + (offset + side * (row.halfWidth - ROAD_HALF_WIDTH)) * stretch;
      const place = road.locate(x, row.z);
      xs[vertex] = x - originX;
      ys[vertex] = road.heightFrom(place, x, row.z, 1);
      const { halfWidth } = place.row;
      const warped = place.distance - (halfWidth - ROAD_HALF_WIDTH) * smoothstep(PLAIN_ROAD, halfWidth, place.distance);
      sides[vertex] = Math.sign(offset) * warped;
      alongs[vertex] = place.row.arc;
    });
  });

  const count = (ROWS + 1) * width;
  const positions = new Float32Array(count * 3);
  const normals = new Float32Array(count * 3);
  const ground = new Float32Array(count * 2);
  const wrappedX = ((originX % UV_PERIOD) + UV_PERIOD) % UV_PERIOD;
  const wrappedZ = ((startZ % UV_PERIOD) + UV_PERIOD) % UV_PERIOD;

  for (let row = 0; row <= ROWS; row++) {
    for (let column = 0; column < width; column++) {
      const source = (row + 1) * width + column;
      const vertex = row * width + column;
      const left = column === 0 ? source : source - 1;
      const right = column === width - 1 ? source : source + 1;

      const alongX = (ys[right] - ys[left]) / (xs[right] - xs[left]);
      const shear = xs[source + width] - xs[source - width];
      const alongZ = (ys[source + width] - ys[source - width] - alongX * shear) / (2 * ROW_STEP);
      const length = Math.hypot(alongX, 1, alongZ);

      positions.set([xs[source], ys[source], row * ROW_STEP], vertex * 3);
      normals.set([-alongX / length, 1 / length, -alongZ / length], vertex * 3);
      ground.set([wrappedX + xs[source], wrappedZ + row * ROW_STEP], vertex * 2);
    }
  }

  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new BufferAttribute(positions, 3));
  geometry.setAttribute('normal', new BufferAttribute(normals, 3));
  geometry.setAttribute('roadOffset', new BufferAttribute(sides.slice(width, width + count), 1));
  geometry.setAttribute('roadAlong', new BufferAttribute(alongs.slice(width, width + count), 1));
  geometry.setAttribute('ground', new BufferAttribute(ground, 2));
  geometry.setIndex(sharedIndex);

  const mesh = new Mesh(geometry, material);
  mesh.position.set(originX, 0, startZ);
  mesh.receiveShadow = true;
  return mesh;
};
