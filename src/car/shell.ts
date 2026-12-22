import { Vector3 } from 'three';
import { fromGrid } from './kit';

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

export const REAR = -1.86;
export const FRONT = 2.06;
export const AXLE = 1.315;
export const ARCH = 0.405;
const HUB = 0.325;

const width: Table = [[-1.86, 0.89], [-1.72, 0.935], [-1.55, 0.94], [-0.98, 0.935], [-0.78, 0.838], [-0.3, 0.82], [0.45, 0.82], [0.74, 0.838], [0.95, 0.935], [1.7, 0.935], [1.85, 0.905], [1.97, 0.83], [2.06, 0.7]];
const cabin: Table = [[-1.86, 0.72], [-1.6, 0.735], [-1, 0.78], [-0.2, 0.805], [0.8, 0.8], [1.4, 0.765], [1.9, 0.7], [2.06, 0.62]];
const shoulder: Table = [[-1.86, 0.7], [-1.65, 0.78], [-1.5, 0.83], [-1.3, 0.875], [-0.92, 0.8], [-0.45, 0.63], [0.45, 0.63], [0.9, 0.82], [1.3, 0.845], [1.55, 0.79], [1.75, 0.71], [1.93, 0.6], [2.06, 0.5]];
const belt: Table = [[-1.86, 0.95], [-1.682, 1.04], [-1.4, 1.135], [-0.95, 1.105], [-0.45, 1.02], [0, 0.985], [0.8, 0.965], [1.3, 0.9], [1.55, 0.84], [1.75, 0.76], [1.93, 0.65], [2.06, 0.54]];
const top: Table = [[-1.86, 1], [-1.783, 1.055], [-1.643, 1.165], [-1.45, 1.29], [-1.15, 1.37], [-0.75, 1.415], [-0.3, 1.432], [0.02, 1.42], [0.32, 1.355], [0.9, 1.035], [1.2, 0.99], [1.5, 0.92], [1.75, 0.825], [1.93, 0.71], [2.06, 0.585]];
const roof: Table = [[-1.86, 0.6], [-1.643, 0.555], [-1.3, 0.54], [-0.5, 0.575], [0.3, 0.575], [0.9, 0.69], [1.4, 0.6], [1.9, 0.5], [2.06, 0.46]];
const floor: Table = [[-1.86, 0.34], [-1.643, 0.27], [-1, 0.22], [1, 0.21], [1.75, 0.18], [2.06, 0.17]];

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
    [[W, mid], [W + 0.008, sh - 0.032], [W - 0.03, sh]],
    [[W - 0.03, sh], [W - 0.068, sh + 0.032], [w - 0.012, b]],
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

const base = Array.from({ length: 121 }, (_, i) => REAR + ((FRONT - REAR) * i) / 120);
const edges = [-AXLE, AXLE].flatMap((a) => [-1, 1].flatMap((k) => [a + k * ARCH - 0.0005, a + k * ARCH + 0.0005, a + k * ARCH * 0.985, a + k * ARCH * 0.95]));
export const stations = [...base, ...edges].sort((a, b) => a - b);

export type Quad = { positions: number[]; normals: number[] };

type Patch = { zs: number[]; ss: (z: number) => number[]; side: number; lift: number; pick?: (z: number, row: number) => string };

export const patch = ({ zs, ss, side, lift, pick = () => 'a' }: Patch): Map<string, Quad> => {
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
  const half = range(0, 5, 60).map((s) => ring(z, s));
  const columns = 40;
  const positions = half.flatMap((edge, row) =>
    range(-1, 1, columns).flatMap((k) => [edge.x * k, edge.y, z + forward * bulge * (1 - k ** 4) * Math.min(1, (half.length - 1 - row) / 8)]),
  );
  const indices: number[] = [];
  for (let i = 0; i < half.length - 1; i++)
    for (let j = 0; j < columns; j++) {
      const a = i * (columns + 1) + j;
      const b = a + 1;
      const d = a + columns + 1;
      const e = d + 1;
      indices.push(...(forward > 0 ? [a, b, e, a, e, d] : [a, e, b, a, d, e]));
    }
  return fromGrid(positions, indices);
};

export const noseDepth = (x: number, y: number) => {
  const height = (z: number) => {
    const span = { low: 3, high: 5 };
    for (let i = 0; i < 14; i++) {
      const s = (span.low + span.high) / 2;
      if (ring(z, s).x > Math.abs(x)) span.low = s;
      else span.high = s;
    }
    return ring(z, span.low).y;
  };
  const reach = { near: 1.4, far: FRONT };
  for (let i = 0; i < 14; i++) {
    const z = (reach.near + reach.far) / 2;
    if (height(z) > y) reach.near = z;
    else reach.far = z;
  }
  return reach.near;
};
