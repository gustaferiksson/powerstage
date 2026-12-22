export const ROAD_HALF_WIDTH = 3.7;

const lattice = (x: number, y: number) => {
  const a = Math.imul(x | 0, 374761393) + Math.imul(y | 0, 668265263);
  const b = Math.imul(a ^ (a >>> 13), 1274126177);
  return ((b ^ (b >>> 16)) >>> 0) / 2147483648 - 1;
};

export const noise = (x: number, y: number) => {
  const xi = Math.floor(x);
  const yi = Math.floor(y);
  const fx = x - xi;
  const fy = y - yi;
  const u = fx * fx * fx * (fx * (fx * 6 - 15) + 10);
  const v = fy * fy * fy * (fy * (fy * 6 - 15) + 10);
  const top = lattice(xi, yi) * (1 - u) + lattice(xi + 1, yi) * u;
  const bottom = lattice(xi, yi + 1) * (1 - u) + lattice(xi + 1, yi + 1) * u;
  return top * (1 - v) + bottom * v;
};

export const smoothstep = (from: number, to: number, value: number) => {
  const t = Math.min(1, Math.max(0, (value - from) / (to - from)));
  return t * t * (3 - 2 * t);
};

export const roadX = (z: number) =>
  95 * noise(z / 340, 0.5) + 37 * noise(z / 121, 7.5) + 12 * noise(z / 58, 13.5);

const roadElevation = (z: number) =>
  15 * noise(z / 270, 21.5) + 4 * noise(z / 95, 29.5) + 1.5 * noise(z / 41, 37.5);

export const roadCurvature = (z: number) => {
  const step = 3;
  const before = roadX(z - step);
  const here = roadX(z);
  const after = roadX(z + step);
  const slope = (after - before) / (2 * step);
  return (after - 2 * here + before) / (step * step) / (1 + slope * slope) ** 1.5;
};

export const roadRow = (z: number) => {
  const x = roadX(z);
  const slope = (roadX(z + 0.5) - roadX(z - 0.5));
  return {
    z,
    x,
    heading: Math.atan(slope),
    cos: 1 / Math.sqrt(1 + slope * slope),
    elevation: roadElevation(z),
    camber: Math.max(-0.07, Math.min(0.07, roadCurvature(z) * 3.2)),
  };
};

export type RoadRow = ReturnType<typeof roadRow>;

export const roadOffset = (row: RoadRow, x: number) => (x - row.x) * row.cos;

export const terrainHeight = (row: RoadRow, offset: number, bankScale: number) => {
  const x = row.x + offset / row.cos;
  const { z } = row;
  const away = Math.abs(offset);

  const rut = -0.045 * Math.exp(-(((away - 0.8) / 0.26) ** 2));
  const surface = row.elevation + row.camber * Math.max(-5, Math.min(5, offset)) + rut;
  if (away < 3) return surface;

  const lumps = 0.8 + 0.35 * noise(x / 2.6, z / 2.6) + 0.18 * noise(x / 0.9, z / 0.9);
  const bank = 0.72 * lumps * smoothstep(3.5, 4.7, away) * (1 - 0.55 * smoothstep(5.2, 9, away));
  const drifts = 0.22 * noise(x / 5, z / 5) * smoothstep(5, 9, away);
  const rolling = (9 * noise(x / 120, z / 120) + 2.6 * noise(x / 37, z / 37)) * smoothstep(5, 48, away);
  const hills = 60 * Math.max(0, noise(x / 430, z / 430) + 0.15) * smoothstep(60, 330, away);

  return surface + bank * bankScale + drifts + rolling + hills;
};

export const drivingHeight = (x: number, z: number) => {
  const row = roadRow(z);
  return terrainHeight(row, roadOffset(row, x), 0.4);
};
