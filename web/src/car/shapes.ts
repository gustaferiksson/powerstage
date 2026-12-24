import { BufferAttribute, BufferGeometry, creaseNormals, extrude } from '../engine/geometry';
import { Vector3 } from '../engine/math';

export type Outline = [number, number][];

export const spline = (values: number[], at: number) => {
  const index = Math.min(values.length - 2, Math.max(0, Math.floor(at)));
  const t = at - index;
  const [b, c] = [values[index], values[index + 1]];
  const a = values[index - 1] ?? b;
  const d = values[index + 2] ?? c;
  return b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)));
};

export const smoothOutline = (points: Outline, steps: number): Outline => {
  const wrap = (axis: 0 | 1) => [points[points.length - 1], ...points, points[0], points[1]].map((point) => point[axis]);
  const [xs, ys] = [wrap(0), wrap(1)];
  return Array.from({ length: points.length * steps }, (_, step) => [spline(xs, 1 + step / steps), spline(ys, 1 + step / steps)]);
};

export const createGrid = (points: Vector3[][]) => {
  const geometry = new BufferGeometry();
  const columns = points[0].length;
  const indices: number[] = [];
  for (let row = 0; row < points.length - 1; row++) {
    for (let column = 0; column < columns - 1; column++) {
      const corner = row * columns + column;
      indices.push(corner, corner + 1, corner + columns, corner + 1, corner + columns + 1, corner + columns);
    }
  }
  geometry.setAttribute('position', new BufferAttribute(Float32Array.from(points.flat().flatMap((point) => point.toArray())), 3));
  geometry.setAttribute('uv', new BufferAttribute(new Float32Array(points.length * columns * 2), 2));
  geometry.setIndex(indices);
  geometry.computeVertexNormals();
  return geometry;
};

export const createSidePanel = (outline: Outline, options: { x: number; width: number; bevel: number }) => {
  const { x, width, bevel } = options;
  const geometry = extrude(outline.map(([z, y]) => [-z, y]), { depth: width, steps: 1, bevelSize: bevel, bevelDepth: bevel, bevelOffset: -bevel });
  geometry.translate(0, 0, x - width / 2);
  return creaseNormals(geometry.rotateY(Math.PI / 2), 0.7);
};

export const createFloorPanel = (outline: Outline, options: { y: number; height: number; bevel: number }) => {
  const { y, height, bevel } = options;
  const geometry = extrude(outline.map(([x, z]) => [x, -z]), { depth: height, steps: 1, bevelSize: bevel, bevelDepth: bevel, bevelOffset: -bevel });
  geometry.translate(0, 0, y);
  return creaseNormals(geometry.rotateX(-Math.PI / 2), 0.7);
};

export const createTube = (path: [number, number, number][], radius: number) => {
  const axis = (index: 0 | 1 | 2) => path.map((point) => point[index]);
  const [xs, ys, zs] = [axis(0), axis(1), axis(2)];
  const steps = (path.length - 1) * 6;
  const centres = Array.from({ length: steps + 1 }, (_, step) => new Vector3(spline(xs, step / 6), spline(ys, step / 6), spline(zs, step / 6)));
  return createGrid(
    centres.map((centre, step) => {
      const along = centres[Math.min(steps, step + 1)].clone().sub(centres[Math.max(0, step - 1)]).normalize();
      const side = new Vector3().crossVectors(along, Math.abs(along.y) < 0.9 ? new Vector3(0, 1, 0) : new Vector3(1, 0, 0)).normalize();
      const over = new Vector3().crossVectors(along, side);
      return Array.from({ length: 11 }, (_, turn) => {
        const angle = (turn / 10) * Math.PI * 2;
        return centre.clone().addScaledVector(side, Math.cos(angle) * radius).addScaledVector(over, Math.sin(angle) * radius);
      });
    }),
  );
};

export const createRevolved = (profile: Outline, sides: number) =>
  createGrid(
    Array.from({ length: sides + 1 }, (_, side) => {
      const angle = (side / sides) * Math.PI * 2;
      return profile.map(([radius, x]) => new Vector3(x, Math.cos(angle) * radius, Math.sin(angle) * radius));
    }),
  );
