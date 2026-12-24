import { type BufferGeometry, createBox, createCylinder, createFlatTube, creaseNormals, extrude, mergeGeometries } from '../engine/geometry';
import { Vector3 } from '../engine/math';
import { createGrid, createSidePanel, createTube, type Outline, smoothOutline, spline } from './shapes';
import { flankPoint, range } from './shell';

export const DRIVER_X = 0.36;
export const DRIVER_EYE = new Vector3(DRIVER_X, 1, 0.2);

const SIDES = [1, -1];
const PILLAR = [[1.24, 0.745], [1.08, 0.825], [0.91, 0.925], [0.77, 1.012], [0.65, 1.076], [0.52, 1.1], [0.3, 1.112], [0, 1.118], [-0.4, 1.1]];
const COWL = {
  x: [0, 0.15, 0.3, 0.45, 0.6, 0.75],
  z: [1.5, 1.49, 1.46, 1.42, 1.34, 1.2],
  y: [0.799, 0.796, 0.791, 0.788, 0.785, 0.745],
};
const CEILING = { crown: [1.215, 1.243, 1.247, 1.216, 1.127], sag: [0, 0.005, 0.017, 0.04, 0.125] };

type Path = [number, number, number][];

const createLimb = (path: Path, radii: number[]) => {
  const steps = (path.length - 1) * 8;
  const [xs, ys, zs] = [0, 1, 2].map((axis) => path.map((point) => point[axis]));
  const at = (step: number) => new Vector3(spline(xs, step / 8), spline(ys, step / 8), spline(zs, step / 8));
  const isUpright = at(steps).sub(at(0)).normalize().y > 0.9;
  const reference = isUpright ? new Vector3(1, 0, 0) : new Vector3(0, 1, 0);
  return createGrid(
    range(0, steps, steps).map((step) => {
      const along = at(Math.min(steps, step + 1)).sub(at(Math.max(0, step - 1))).normalize();
      const side = new Vector3().crossVectors(along, reference).normalize();
      const over = new Vector3().crossVectors(along, side);
      const cap = Math.sqrt(1 - (1 - Math.min(1, (step + 0.1) / 4, (steps - step + 0.1) / 4)) ** 2);
      const radius = spline(radii, step / 8) * cap;
      return range(0, Math.PI * 2, 18).map((angle) => at(step).addScaledVector(side, Math.cos(angle) * radius).addScaledVector(over, Math.sin(angle) * radius));
    }),
  );
};

const createPlate = (outline: Outline, options: { depth: number; bevel: number }) => {
  const { depth, bevel } = options;
  return creaseNormals(extrude(outline, { depth, steps: 1, bevelSize: bevel, bevelDepth: bevel, bevelOffset: -bevel }), 0.6);
};

const roundedBox = (width: number, height: number, corner: number): Outline =>
  [[1, 1, 0], [-1, 1, 1], [-1, -1, 2], [1, -1, 3]].flatMap(([right, up, turn]) =>
    range(turn, turn + 1, 5).map((quarter): [number, number] => {
      const angle = (quarter * Math.PI) / 2;
      return [right * (width / 2 - corner) + Math.cos(angle) * corner, up * (height / 2 - corner) + Math.sin(angle) * corner];
    }),
  );

const DASH_PROFILE = [[0, 0], [0.04, -0.014], [0.25, -0.028], [0.6, -0.03], [0.86, -0.03], [0.96, -0.042], [1, -0.07], [0.995, -0.12], [0.94, -0.22], [0.8, -0.3], [0.45, -0.34]];
const DASH_REAR = 0.87;

const buildDash = () => {
  const rows = range(0, DASH_PROFILE.length - 1, (DASH_PROFILE.length - 1) * 5);
  return createGrid(
    range(-0.76, 0.76, 76).map((x) => {
      const across = Math.abs(x) / 0.15;
      const front = spline(COWL.z, across);
      const top = spline(COWL.y, across);
      const hood = Math.exp(-(((x - DRIVER_X) / 0.15) ** 4));
      return rows.map((row) => {
        const depth = spline(DASH_PROFILE.map(([along]) => along), row);
        const drop = spline(DASH_PROFILE.map(([, fall]) => fall), row);
        const swell = hood * Math.max(0, 1 - Math.abs(depth - 0.92) / 0.5) * (drop > -0.1 ? 0.022 : 0);
        const level = top + (0.79 - top) * Math.min(1, depth * 3);
        return new Vector3(x, level + drop + swell, front + (DASH_REAR - front) * depth);
      });
    }),
  );
};

const buildDoor = (side: number) => {
  const profile = [[0.765, 0.79], [0.755, 0.806], [0.737, 0.808], [0.724, 0.79], [0.718, 0.72], [0.7, 0.66], [0.7, 0.5], [0.72, 0.42], [0.72, 0.05]];
  const rows = range(0, profile.length - 1, (profile.length - 1) * 4);
  const section = rows.map((row) => [0, 1].map((axis) => spline(profile.map((point) => point[axis]), row)));
  return createGrid(range(-0.4, 1.3, 12).map((z) => section.map(([x, y]) => new Vector3(side * x, y, z))));
};

const pillarPaths = SIDES.map((side) => PILLAR.map(([z, y]): [number, number, number] => [side * (flankPoint(y, z).x - 0.014), y - 0.004, z]));

const ceilingPoint = (x: number, behindHeader: number, inset: number) => {
  const z = 0.7 - 0.17 * (x / 0.6) ** 2 - behindHeader;
  const y = spline(CEILING.crown, (z + 0.5) / 0.32) - spline(CEILING.sag, Math.abs(x) / 0.16);
  return new Vector3(x, y - inset, z);
};

const headerPath = range(-0.595, 0.595, 12).map((x) => ceilingPoint(x, 0, 0.014).toArray());

const shiftToEye = (path: Path, distance: number) =>
  path.map((point) => {
    const place = new Vector3(...point);
    return place.addScaledVector(DRIVER_EYE.clone().sub(place).normalize(), distance).toArray();
  });

export const buildTrim = (): BufferGeometry =>
  mergeGeometries([
    buildDash(),
    ...SIDES.map(buildDoor),
    ...pillarPaths.map((path) => createTube(path, 0.019)),
    createTube(headerPath, 0.018),
    createGrid(range(1.15, -0.065, 16).map((behind) => range(-0.595, 0.595, 40).map((x) => ceilingPoint(x, behind, 0.008)))),
    createBox(1.5, 0.02, 1.7).translate(0, 0.05, 0.45),
    createBox(1.5, 0.7, 0.02).translate(0, 0.38, 1.24),
    createPlate(roundedBox(0.2, 0.112, 0.018), { depth: 0.03, bevel: 0.006 }).rotateX(0.42).translate(DRIVER_X, 0.727, 0.822),
    createPlate(roundedBox(0.22, 0.12, 0.016), { depth: 0.03, bevel: 0.006 }).rotateX(0.3).translate(0, 0.665, 0.85),
  ]);

export const buildCage = (): BufferGeometry =>
  mergeGeometries([
    ...pillarPaths.map((path) => createTube(shiftToEye(path, 0.055), 0.0145)),
    createTube(shiftToEye(headerPath, 0.028), 0.0135),
  ]);

export const RIM_RADIUS = 0.165;
const RIM_FLOOR = -0.125;

const rimPoint = (angle: number) => {
  const y = Math.sin(angle) * RIM_RADIUS;
  const below = Math.max(0, RIM_FLOOR + 0.02 - y);
  return new Vector3(Math.cos(angle) * RIM_RADIUS, y + below - 0.02 * (1 - Math.exp(-below / 0.02)), 0);
};

export const buildRim = () => createFlatTube({ path: range(-Math.PI / 2 - 0.1, Math.PI * 1.5 + 0.1, 80).map(rimPoint), radius: 0.0145, sides: 16 });

export const buildRimMark = () => createFlatTube({ path: range(Math.PI / 2 - 0.035, Math.PI / 2 + 0.035, 4).map(rimPoint), radius: 0.0149, sides: 16 });

export const buildSpokes = (): BufferGeometry => {
  const half: Outline = [[0.03, 0.05], [0.055, 0.03], [0.1, 0.02], [0.16, 0.024], [0.16, -0.012], [0.1, -0.016], [0.065, -0.03], [0.06, -0.075], [0.07, -0.122], [0.04, -0.122], [0.025, -0.07]];
  const plate = smoothOutline([...half, ...half.toReversed().map(([x, y]): [number, number] => [-x, y])], 3);
  const paddle = smoothOutline([[0.06, 0.03], [0.1, 0.045], [0.135, 0.075], [0.145, 0.045], [0.14, -0.01], [0.1, -0.025], [0.06, -0.015]], 3);
  return mergeGeometries([
    createPlate(plate, { depth: 0.005, bevel: 0.0015 }).translate(0, 0, 0.004),
    createPlate(roundedBox(0.105, 0.075, 0.014), { depth: 0.022, bevel: 0.005 }).translate(0, 0.002, -0.018),
    ...SIDES.map((side) => createPlate(paddle.map(([x, y]) => [side * x, y]), { depth: 0.003, bevel: 0.001 }).translate(0, 0, 0.03)),
    createCylinder({ top: 0.024, bottom: 0.03, height: 0.2, sides: 24 }).rotateX(Math.PI / 2).translate(0, 0, 0.11),
  ]);
};

export const buildButtons = (spots: [number, number][]) =>
  mergeGeometries(spots.map(([x, y]) => createCylinder({ top: 0.0065, bottom: 0.0075, height: 0.01, sides: 16 }).rotateX(-Math.PI / 2).translate(x, y, Math.abs(x) > 0.06 ? 0 : -0.021)));

export const buildLever = (options: { height: number; grip: number }): BufferGeometry => {
  const { height, grip } = options;
  return createLimb([[0, 0, 0], [0, height * 0.4, 0], [0, height - grip, 0], [0, height - grip * 0.92, 0], [0, height - grip * 0.5, 0], [0, height, 0]], [0.009, 0.009, 0.009, 0.015, 0.0165, 0.015]);
};

export const buildLeverMounts = () => createSidePanel([[0.5, 0.06], [0.5, 0.3], [0.56, 0.4], [0.8, 0.44], [0.9, 0.44], [0.9, 0.06]], { x: 0.03, width: 0.2, bevel: 0.03 });

export const WRIST = new Vector3(0.05, -0.028, -0.075);
const KNUCKLES = new Vector3(0.031, 0.002, -0.006);
const PALM = { width: [0.027, 0.033, 0.041, 0.043, 0.036], thickness: [0.023, 0.022, 0.019, 0.0145, 0.009] };

const buildPalm = () => {
  const along = KNUCKLES.clone().sub(WRIST);
  const over = new Vector3().crossVectors(new Vector3(0, 1, 0), along).normalize();
  const across = new Vector3().crossVectors(along, over).normalize();
  return createGrid(
    range(0, 4, 20).map((step) =>
      range(0, Math.PI * 2, 24).map((angle) =>
        WRIST.clone()
          .addScaledVector(along, step / 3.6)
          .addScaledVector(across, Math.sin(angle) * spline(PALM.width, step))
          .addScaledVector(over, Math.cos(angle) * spline(PALM.thickness, step)),
      ),
    ),
  );
};

export const buildGlove = (side: number): BufferGeometry => {
  const fingers = [[0.034, 0.0095], [0.0125, 0.0105], [-0.0095, 0.0102], [-0.031, 0.009]].map(([y, radius]) =>
    createLimb([[0.043, y * 0.9, -0.022], [0.035, y, 0.004], [0.022, y, 0.022], [0.002, y, 0.027], [-0.012, y, 0.02]], [radius, radius * 1.15, radius, radius, radius * 0.9]),
  );
  const thumb = createLimb([[0.045, 0.004, -0.058], [0.026, 0.026, -0.043], [0.011, 0.044, -0.026], [0.002, 0.066, -0.019]], [0.017, 0.016, 0.0125, 0.0105]);
  const glove = mergeGeometries([buildPalm(), thumb, ...fingers]);
  const { position, normal } = glove.attributes;
  for (let vertex = 0; vertex < position.count; vertex++) {
    position.setX(vertex, position.getX(vertex) * side);
    normal.setY(vertex, normal.getY(vertex) * side);
    normal.setZ(vertex, normal.getZ(vertex) * side);
  }
  return glove;
};

export const buildSleeve = (): BufferGeometry => createLimb([[0, 0, 0.012], [0, 0, -0.03], [0, 0, -0.14], [0, 0, -0.34]], [0.026, 0.029, 0.034, 0.043]);
