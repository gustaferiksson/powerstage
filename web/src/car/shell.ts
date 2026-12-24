import { type BufferGeometry, creaseNormals, mergeGeometries } from '../engine/geometry';
import { Vector3 } from '../engine/math';
import { projectLivery } from './livery';
import { createGrid, spline } from './shapes';

const AXIS_HEIGHT = 0.5;
const FIRST_ANGLE = -36;
const ANGLE_STEP = 6;
const ARCH = [116, 108, 103, 99, 96, 95];
const FIRST_Z = -1.4;
const Z_STEP = 0.125;
const SECTIONS = [
  [...ARCH, 95, 94, 83, 79, 76, 72, 67, 62, 57, 53, 50, 47, 46, 45, 44, 44],
  [...ARCH, 94, 93, 82, 79, 78, 78, 77, 75, 70, 65, 61, 57, 54, 53, 52, 52],
  [...ARCH, 94, 93, 81, 78, 79, 78, 77, 78, 72, 68, 64, 62, 60, 59, 58, 58],
  [...ARCH, 94, 93, 81, 79, 80, 79, 80, 79, 78, 75, 72, 69, 67, 65, 64, 64],
  [114, 106, 101, 97, 94, 92, 90, 86, 81, 80, 80, 81, 82, 83, 82, 80, 76, 73, 70, 69, 68, 67],
  [108, 101, 98, 94, 90, 87, 84, 83, 81, 81, 81, 82, 83, 84, 85, 83, 78, 74, 72, 70, 69, 69],
  [100, 97, 96, 92, 88, 85, 83, 83, 82, 82, 82, 83, 83, 86, 87, 84, 80, 76, 74, 72, 71, 71],
  [96, 96, 96, 90, 84, 83, 83, 83, 83, 83, 83, 83, 83, 85, 89, 86, 82, 78, 75, 73, 72, 72],
  [97, 97, 95, 86, 84, 83, 82, 83, 83, 83, 83, 82, 84, 86, 90, 87, 83, 79, 77, 75, 74, 73],
  [98, 98, 92, 86, 85, 84, 84, 84, 84, 84, 83, 82, 84, 86, 91, 88, 84, 80, 78, 76, 75, 74],
  [99, 99, 89, 86, 85, 85, 85, 85, 84, 84, 83, 82, 84, 87, 91, 88, 85, 81, 78, 76, 75, 75],
  [100, 100, 88, 86, 85, 85, 85, 85, 85, 84, 83, 83, 86, 88, 92, 89, 85, 81, 79, 77, 75, 75],
  [101, 101, 88, 87, 86, 86, 86, 86, 86, 84, 82, 83, 85, 88, 92, 89, 85, 81, 79, 77, 75, 75],
  [102, 102, 89, 87, 86, 86, 86, 86, 85, 84, 82, 83, 85, 88, 91, 89, 85, 81, 78, 76, 75, 75],
  [103, 103, 89, 87, 87, 86, 86, 86, 85, 83, 82, 83, 85, 87, 91, 88, 84, 80, 78, 75, 74, 74],
  [104, 104, 89, 88, 87, 86, 86, 86, 85, 83, 82, 83, 85, 87, 90, 86, 82, 78, 76, 74, 73, 73],
  [105, 105, 89, 88, 87, 86, 86, 86, 85, 82, 81, 83, 85, 87, 88, 83, 79, 75, 73, 72, 71, 71],
  [106, 106, 89, 88, 87, 86, 86, 86, 84, 81, 81, 83, 84, 87, 83, 77, 73, 70, 68, 67, 66, 66],
  [107, 107, 90, 89, 87, 86, 86, 85, 84, 81, 81, 82, 85, 82, 76, 71, 68, 65, 63, 62, 61, 61],
  [108, 108, 92, 89, 88, 87, 86, 85, 83, 80, 81, 82, 82, 74, 69, 65, 61, 59, 57, 56, 55, 55],
  [112, 108, 97, 93, 90, 89, 88, 86, 84, 82, 81, 80, 71, 65, 61, 57, 54, 52, 50, 49, 49, 48],
  [...ARCH, 94, 95, 84, 80, 78, 68, 61, 56, 52, 49, 46, 44, 43, 42, 41, 41],
  [...ARCH, 94, 95, 82, 78, 66, 57, 51, 46, 43, 40, 38, 36, 35, 34, 34, 34],
  [...ARCH, 94, 95, 80, 73, 58, 48, 41, 37, 34, 31, 30, 28, 28, 27, 27, 27],
  [...ARCH, 94, 92, 78, 69, 59, 49, 42, 36, 32, 30, 28, 27, 26, 25, 25, 25],
  [...ARCH, 94, 88, 75, 64, 54, 46, 40, 36, 32, 30, 28, 27, 26, 25, 25, 25],
  [...ARCH, 92, 81, 70, 57, 46, 41, 36, 32, 29, 26, 25, 24, 23, 22, 22, 22],
  [112, 105, 100, 97, 92, 84, 76, 72, 58, 46, 40, 35, 30, 27, 24, 22, 21, 20, 19, 19, 18, 18],
];
const EASING = [0.0625, 0.25, 0.375, 0.25, 0.0625];
const easeAt = (values: number[], index: number) => {
  const last = values.length - 1;
  if (index === 0 || index === last) return values[index];
  return EASING.reduce((sum, weight, step) => {
    const at = index + step - 2;
    if (at < 0) return sum + weight * (2 * values[0] - values[-at]);
    return sum + weight * (at > last ? 2 * values[last] - values[2 * last - at] : values[at]);
  }, 0);
};
const ROOF_COLUMN = 12;
const smoothAlong = (sections: number[][]) => sections.map((section, row) => section.map((_, column) => easeAt(sections.map((other) => other[column]), row)));
const SURFACE = smoothAlong(smoothAlong(smoothAlong(SECTIONS))).map((section) => {
  const mirrored = [...section, ...section.slice(0, -1).toReversed()];
  return section.map((radius, column) => (column < ROOF_COLUMN + 3 ? radius : easeAt(mirrored, column)));
});
const LAST_Z = FIRST_Z + (SECTIONS.length - 1) * Z_STEP;
const NOSE_CENTRE = 0.3;

const FACE_COLUMNS = [0, 0.2, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 0.98];
const NOSE = {
  heights: [0, 0.1, 0.2, 0.3, 0.35, 0.4, 0.45, 0.5, 0.55, 0.6, 0.65, 0.7],
  depths: [
    [242, 242, 242, 241, 236, 228, 214, 203, 194],
    [242, 242, 242, 241, 237, 228, 214, 203, 194],
    [243, 243, 243, 242, 238, 230, 213, 202, 194],
    [248, 247, 246, 244, 239, 230, 211, 201, 194],
    [244, 243, 241, 238, 233, 223, 208, 198, 192],
    [239, 238, 234, 228, 221, 215, 202, 195, 190],
    [236, 235, 229, 225, 217, 206, 195, 191, 188],
    [232, 231, 225, 222, 215, 205, 194, 190, 186],
    [225, 224, 219, 215, 208, 202, 193, 188, 184],
    [218, 216, 209, 205, 201, 196, 190, 184, 180],
    [207, 206, 200, 197, 193, 188, 184, 180, 176],
    [193, 192, 188, 186, 184, 182, 180, 178, 174],
  ],
};
const TAIL = {
  heights: [0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.55, 0.6, 0.7, 0.8, 0.85, 0.9, 0.96],
  depths: [
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -139],
    [-143, -143, -143, -143, -143, -142, -141, -140, -138],
    [-142, -142, -142, -142, -141, -140, -139, -138, -138],
    [-147, -146, -144, -142, -141, -140, -139, -138, -138],
    [-147, -146, -144, -142, -141, -140, -139, -138, -138],
    [-145, -144, -142, -141, -140, -139, -138, -138, -138],
    [-139, -139, -139, -139, -138, -138, -138, -138, -138],
  ],
};

const locate = (stops: number[], value: number) => {
  const index = Math.max(0, stops.findLastIndex((stop) => stop <= value));
  if (index === stops.length - 1) return index;
  return index + Math.max(0, value - stops[index]) / (stops[index + 1] - stops[index]);
};

const faceDepth = (face: typeof NOSE, x: number, y: number) => {
  const across = locate(FACE_COLUMNS, Math.abs(x));
  return spline(face.depths.map((row) => spline(row, across)), locate(face.heights, y)) / 100;
};

const shellPoint = (degrees: number, z: number, inset: number) => {
  const angle = (Math.min(degrees, 180 - degrees) * Math.PI) / 180;
  const column = (Math.min(degrees, 180 - degrees) - FIRST_ANGLE) / ANGLE_STEP;
  const radius = spline(SURFACE.map((section) => spline(section, column)), (z - FIRST_Z) / Z_STEP) / 100 - inset;
  const reach = angle < 0 ? Math.min(radius, AXIS_HEIGHT / -Math.sin(angle)) : radius;
  const side = degrees > 90 ? -1 : 1;
  return new Vector3(side * Math.cos(angle) * reach, AXIS_HEIGHT + Math.sin(angle) * reach, z);
};

export const range = (from: number, to: number, steps: number) => Array.from({ length: steps + 1 }, (_, step) => from + ((to - from) * step) / steps);

const bisect = (from: number, to: number, isBefore: (value: number) => boolean) => {
  let [low, high] = [from, to];
  for (let step = 0; step < 16; step++) {
    const middle = (low + high) / 2;
    if (isBefore(middle)) low = middle;
    else high = middle;
  }
  return low;
};

export const flankPoint = (y: number, z: number) => shellPoint(bisect(0, 60, (degrees) => shellPoint(degrees, z, 0).y < y), z, 0);

export const nosePoint = (x: number, y: number) => {
  const degrees = (Math.atan2(y - AXIS_HEIGHT, x) * 180) / Math.PI;
  const z = bisect(1.2, LAST_Z, (candidate) => shellPoint(degrees, candidate, 0).x > x);
  if (z < LAST_Z - 0.001) return new Vector3(x, y, z);

  const share = bisect(0.9, 1, (candidate) => {
    const edgeX = x / candidate;
    const edgeY = NOSE_CENTRE + (y - NOSE_CENTRE) / candidate;
    return shellPoint((Math.atan2(edgeY - AXIS_HEIGHT, edgeX) * 180) / Math.PI, LAST_Z, 0).x < edgeX;
  });
  const seam = Math.max(0, (share - 0.94) / 0.06);
  const depth = faceDepth(NOSE, x, y);
  return new Vector3(x, y, depth + (LAST_Z - depth) * seam);
};

export const hatchPoint = (x: number, y: number) => new Vector3(x, y, faceDepth(TAIL, x, y));

const FLANK_STEPS = 48;
const TOP_STEPS = 56;
const ROWS = 110;
const FLANK_EDGE = {
  z: [-1.4, -0.9, -0.6, 0.4, 0.55, 0.7, 0.86, 1.08, 1.25, 1.98],
  degrees: [36, 45, 48, 49, 47, 41.5, 33, 21, 18, 16],
};

const anglesAcross = (z: number) => {
  const edge = spline(FLANK_EDGE.degrees, locate(FLANK_EDGE.z, z));
  const flank = range(FIRST_ANGLE, edge, FLANK_STEPS);
  return [...flank, ...range(edge, 180 - edge, TOP_STEPS).slice(1, -1), ...flank.toReversed().map((angle) => 180 - angle)];
};

const createFace = (face: typeof NOSE, options: { z: number; centre: number }) => {
  const { z, centre } = options;
  const over = range(FIRST_ANGLE, 180 - FIRST_ANGLE, 144).map((angle) => shellPoint(angle, z, 0));
  const first = over[0];
  const last = over[over.length - 1];
  const under = range(0, 1, 24).slice(1).map((along) => last.clone().lerp(first, along));
  const rings = range(1, 0, 48).map((share) =>
    [...over, ...under].map((edge) => {
      const x = edge.x * share;
      const y = centre + (edge.y - centre) * share;
      const seam = Math.min(1, Math.max(0, (share - 0.94) / 0.06));
      const depth = faceDepth(face, x, y);
      return new Vector3(x, y, depth + (edge.y > 0.01 ? (z - depth) * seam : 0));
    }),
  );
  return createGrid(z > 0 ? rings : rings.toReversed());
};

const flankOrTop = (quad: number) => {
  const column = quad % (FLANK_STEPS * 2 + TOP_STEPS);
  if (column < FLANK_STEPS) return 'left';
  return column < FLANK_STEPS + TOP_STEPS ? 'top' : 'right';
};

const BUMPER_PLAN = [
  [0.962, -1.3],
  [0.96, -1.42],
  [0.935, -1.53],
  [0.84, -1.615],
  [0.6, -1.655],
  [0.3, -1.67],
  [0, -1.675],
];
const BUMPER_STEPS = 10;

const createBumper = () => {
  const plan = [...BUMPER_PLAN, ...BUMPER_PLAN.slice(0, -1).toReversed().map(([x, z]) => [-x, z])];
  const steps = (plan.length - 1) * BUMPER_STEPS;
  const path = Array.from({ length: steps + 1 }, (_, step) => {
    const [x, z] = [0, 1].map((axis) => spline(plan.map((point) => point[axis]), step / BUMPER_STEPS));
    return new Vector3(x, 0, z);
  });
  const inward = path.map((_, step) => {
    const along = path[Math.min(steps, step + 1)].clone().sub(path[Math.max(0, step - 1)]).normalize();
    return new Vector3(along.z, 0, -along.x);
  });
  const rows = path.map((point, step) => {
    const crease = 0.45 + 0.1 * Math.min(1, Math.max(0, (Math.abs(point.x) - 0.45) / 0.45)) ** 1.5;
    const profile = [[0.012, crease], [0, crease - 0.012], [0.004, 0.32], [0.026, 0.2]];
    const face = profile.map(([inset, y]) => new Vector3(0, y, 0).add(point).addScaledVector(inward[step], inset));
    return [new Vector3(point.x * 0.8, crease + 0.035, point.z + 0.24), ...face];
  });
  const pick = (quad: number) => {
    const step = Math.floor(quad / 4);
    if (Math.abs(inward[step].x) < 0.75) return 'rear';
    return step < steps / 2 ? 'left' : 'right';
  };
  return projectLivery(creaseNormals(createGrid(rows), 0.6), pick);
};

export const createShell = (): BufferGeometry => {
  const body = projectLivery(createGrid(range(FIRST_Z, LAST_Z, ROWS).map((z) => anglesAcross(z).map((angle) => shellPoint(angle, z, 0)))), flankOrTop);
  const nose = projectLivery(createFace(NOSE, { z: LAST_Z, centre: NOSE_CENTRE }), () => 'front');
  const tail = projectLivery(createFace(TAIL, { z: FIRST_Z, centre: 0.5 }), () => 'rear');
  return mergeGeometries([body, nose, tail, createBumper()]);
};

export const createGlass = () => createGrid(range(-1.35, 1.53, 60).map((z) => range(20, 160, 96).map((angle) => shellPoint(angle, z, 0.008))));
