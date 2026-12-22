import { Vector3 } from 'three';
import { fromPositions } from './kit';

type Table = [number, number][];

const lerpTable = (table: Table, z: number) => {
  const i = Math.max(0, Math.min(table.length - 2, table.findIndex(([at]) => at > z) - 1));
  const index = z >= table[table.length - 1][0] ? table.length - 2 : i;
  const [z0, v0] = table[index];
  const [z1, v1] = table[index + 1];
  const h = z1 - z0;
  const t = Math.max(0, Math.min(1, (z - z0) / h));
  const slope = (k: number) => {
    const a = table[Math.max(0, k - 1)];
    const b = table[k];
    const c = table[Math.min(table.length - 1, k + 1)];
    const before = k ? (b[1] - a[1]) / (b[0] - a[0]) : 0;
    const after = k < table.length - 1 ? (c[1] - b[1]) / (c[0] - b[0]) : before;
    return before * after <= 0 ? 0 : (2 * before * after) / (before + after);
  };
  const m0 = slope(index) * h;
  const m1 = slope(index + 1) * h;
  return v0 * (2 * t ** 3 - 3 * t ** 2 + 1) + m0 * (t ** 3 - 2 * t ** 2 + t) + v1 * (3 * t ** 2 - 2 * t ** 3) + m1 * (t ** 3 - t ** 2);
};

export const REAR = -1.95;
export const FRONT = 2.13;
export const AXLE = 1.315;
export const ARCH = 0.405;
const HUB = 0.325;

const width: Table = [[-1.95, 0.87], [-1.82, 0.93], [-1.65, 0.955], [-0.98, 0.955], [-0.8, 0.855], [-0.3, 0.84], [0.45, 0.84], [0.76, 0.858], [0.92, 0.955], [1.7, 0.955], [1.92, 0.915], [2.05, 0.84], [2.13, 0.72]];
const cabin: Table = [[-1.95, 0.72], [-1.6, 0.76], [-1.0, 0.8], [-0.2, 0.825], [0.8, 0.815], [1.4, 0.76], [1.9, 0.69], [2.13, 0.58]];
const shoulder: Table = [[-1.95, 0.76], [-1.65, 0.84], [-1.3, 0.855], [-0.9, 0.78], [-0.45, 0.63], [0.45, 0.63], [0.9, 0.8], [1.3, 0.83], [1.7, 0.75], [2.0, 0.64], [2.13, 0.57]];
const belt: Table = [[-1.95, 0.9], [-1.6, 0.98], [-1.0, 1.0], [0, 0.965], [0.8, 0.925], [1.2, 0.91], [1.7, 0.835], [2.0, 0.73], [2.13, 0.65]];
const top: Table = [[-1.95, 0.96], [-1.84, 1.06], [-1.6, 1.25], [-1.3, 1.36], [-0.7, 1.415], [0.05, 1.41], [0.42, 1.34], [0.93, 1.005], [1.3, 0.94], [1.7, 0.865], [2.0, 0.775], [2.13, 0.705]];
const roof: Table = [[-1.95, 0.64], [-1.45, 0.57], [-0.5, 0.6], [0.42, 0.59], [0.95, 0.7], [1.4, 0.6], [1.9, 0.52], [2.13, 0.44]];
const floor: Table = [[-1.95, 0.34], [-1.7, 0.27], [-1.0, 0.22], [1.0, 0.21], [1.75, 0.18], [2.13, 0.17]];

const sill = (z: number) => {
  const d = Math.min(Math.abs(z - AXLE), Math.abs(z + AXLE));
  return d < ARCH ? Math.max(lerpTable(floor, z), HUB + Math.sqrt(ARCH ** 2 - d ** 2) * 1.0) : lerpTable(floor, z);
};

export const ring = (z: number, s: number, side = 1): Vector3 => {
  const W = lerpTable(width, z);
  const w = lerpTable(cabin, z);
  const low = sill(z);
  const sh = lerpTable(shoulder, z);
  const b = lerpTable(belt, z);
  const t = lerpTable(top, z);
  const r = lerpTable(roof, z);
  const mid = low + (sh - low) * 0.55;
  const curves: [number, number][][] = [
    [[W - 0.018, low], [W + 0.006, low + (mid - low) * 0.5], [W, mid]],
    [[W, mid], [W - 0.002, mid + (sh - mid) * 0.7], [W - 0.028, sh]],
    [[W - 0.028, sh], [(W + w) / 2 - 0.035, sh + 0.055], [w - 0.012, b]],
    [[w - 0.012, b], [(w + r) / 2 + 0.035, (b + t - 0.05) / 2 + 0.02], [r, t - 0.05]],
    [[r, t - 0.05], [r * 0.7, t + 0.004], [0, t]],
  ];
  const segment = Math.min(4, Math.floor(s));
  const u = s - segment;
  const [a, c, e] = curves[segment];
  const x = (1 - u) ** 2 * a[0] + 2 * u * (1 - u) * c[0] + u * u * e[0];
  const y = (1 - u) ** 2 * a[1] + 2 * u * (1 - u) * c[1] + u * u * e[1];
  return new Vector3(x * side, y, z);
};

export const stations = (() => {
  const base = Array.from({ length: 121 }, (_, i) => REAR + ((FRONT - REAR) * i) / 120);
  const edges = [-AXLE, AXLE].flatMap((a) => [-1, 1].flatMap((k) => [a + k * ARCH - 0.0005, a + k * ARCH + 0.0005, a + k * ARCH * 0.985, a + k * ARCH * 0.95]));
  return [...base, ...edges].sort((a, b) => a - b);
})();

export type Quad = { positions: number[]; normals: number[] };

export const patch = (zs: number[], ss: (z: number) => number[], side: number, lift: number, pick: (z: number, row: number) => string): Map<string, Quad> => {
  const eps = 0.002;
  const grid = zs.map((z) =>
    ss(z).map((s) => {
      const p = ring(z, s, side);
      const low = Math.floor(Math.min(s, 4.9999));
      const along = ring(z, Math.min(low + 1, s + eps), side).sub(ring(z, Math.max(low, s - eps), side));
      const ahead = ring(Math.min(FRONT, z + eps), s, side).sub(ring(Math.max(REAR, z - eps), s, side));
      const n = along.cross(ahead).multiplyScalar(side).normalize();
      if (!Number.isFinite(n.x) || n.lengthSq() < 0.5) n.set(side, 0, 0);
      return { p: p.addScaledVector(n, lift), n };
    }),
  );
  const out = new Map<string, Quad>();
  for (let i = 0; i < grid.length - 1; i++)
    for (let j = 0; j < grid[i].length - 1; j++) {
      const key = pick((zs[i] + zs[i + 1]) / 2, j);
      const quad = out.get(key) ?? { positions: [], normals: [] };
      out.set(key, quad);
      const a = grid[i][j];
      const b = grid[i + 1][j];
      const c = grid[i + 1][j + 1];
      const d = grid[i][j + 1];
      (side > 0 ? [a, c, b, a, d, c] : [a, b, c, a, c, d]).forEach(({ p, n }) => {
        quad.positions.push(p.x, p.y, p.z);
        quad.normals.push(n.x, n.y, n.z);
      });
    }
  return out;
};

export const range = (from: number, to: number, count: number) => Array.from({ length: count + 1 }, (_, i) => from + ((to - from) * i) / count);

export const cap = (z: number, bulge: number, forward: number) => {
  const half = range(0, 5, 40).map((s) => ring(z, s));
  const columns = 16;
  const point = (row: number, column: number) => {
    const k = (column / columns) * 2 - 1;
    return new Vector3(half[row].x * k, half[row].y, z + forward * bulge * (1 - k * k));
  };
  const positions: number[] = [];
  for (let i = 0; i < half.length - 1; i++)
    for (let j = 0; j < columns; j++) {
      const a = point(i, j);
      const b = point(i, j + 1);
      const c = point(i + 1, j + 1);
      const d = point(i + 1, j);
      (forward > 0 ? [a, b, c, a, c, d] : [a, c, b, a, d, c]).forEach((p) => positions.push(p.x, p.y, p.z));
    }
  return fromPositions(positions);
};
