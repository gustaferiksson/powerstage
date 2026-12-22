import { BufferAttribute, BufferGeometry, ExtrudeGeometry, Mesh, Shape, TubeGeometry, CatmullRomCurve3, Vector2, Vector3, type Material, type Object3D } from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { bounds, type Projection } from './textures';

export type Bucket = Map<Material, BufferGeometry[]>;

export const add = (bucket: Bucket, material: Material, geometry: BufferGeometry) => {
  const flat = geometry.index ? geometry.toNonIndexed() : geometry;
  flat.clearGroups();
  bucket.set(material, [...(bucket.get(material) ?? []), flat]);
};

export const flush = (bucket: Bucket, parent: Object3D, receive: boolean) => {
  bucket.forEach((geometries, material) => {
    const mesh = new Mesh(mergeGeometries(geometries), material);
    mesh.castShadow = !material.transparent;
    mesh.receiveShadow = receive;
    parent.add(mesh);
  });
};

export const fromPositions = (positions: number[], normals?: number[]) => {
  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new BufferAttribute(new Float32Array(positions), 3));
  geometry.setAttribute('uv', new BufferAttribute(new Float32Array((positions.length / 3) * 2), 2));
  if (normals) geometry.setAttribute('normal', new BufferAttribute(new Float32Array(normals), 3));
  else geometry.computeVertexNormals();
  return geometry;
};

export const project = (geometry: BufferGeometry, projection: Projection) => {
  const position = geometry.getAttribute('position');
  const uv = geometry.getAttribute('uv');
  for (let i = 0; i < position.count; i++) uv.setXY(i, ...bounds[projection](position.getX(i), position.getY(i), position.getZ(i)));
  return geometry;
};

type Outline = { points: [number, number][]; bevel?: number };

export const sideShape = ({ points, x, width, bevel = 0.008 }: Outline & { x: number; width: number }) => {
  const shape = new Shape();
  points.forEach(([z, y], i) => (i ? shape.lineTo(z, y) : shape.moveTo(z, y)));
  const geometry = new ExtrudeGeometry(shape, { depth: width, bevelThickness: bevel, bevelSize: bevel, bevelSegments: 3 });
  geometry.rotateY(-Math.PI / 2);
  geometry.translate(x + width / 2, 0, 0);
  return geometry;
};

export const planShape = ({ points, y, height, bevel = 0.008 }: Outline & { y: number; height: number }) => {
  const shape = new Shape();
  points.forEach(([x, z], i) => (i ? shape.lineTo(x, -z) : shape.moveTo(x, -z)));
  const geometry = new ExtrudeGeometry(shape, { depth: height, bevelThickness: bevel, bevelSize: bevel, bevelSegments: 2 });
  geometry.rotateX(-Math.PI / 2);
  geometry.translate(0, y, 0);
  return geometry;
};

export const faceShape = ({ points, z, depth, bevel = 0.006 }: Outline & { z: number; depth: number }) => {
  const shape = new Shape();
  points.forEach(([x, y], i) => (i ? shape.lineTo(x, y) : shape.moveTo(x, y)));
  const geometry = new ExtrudeGeometry(shape, { depth, bevelThickness: bevel, bevelSize: bevel, bevelSegments: 2 });
  geometry.translate(0, 0, z - depth / 2);
  return geometry;
};

export const tube = (points: [number, number, number][], radius: number, segments = points.length * 8) =>
  new TubeGeometry(new CatmullRomCurve3(points.map((p) => new Vector3(...p)), false, 'catmullrom', 0.1), segments, radius, 8);

type Flank = { bucket: Bucket; paint: Record<Projection, Material>; side: number; geometry: BufferGeometry; under?: Material };

export const addFlank = ({ bucket, paint, side, geometry, under }: Flank) => {
  const flat = geometry.index ? geometry.toNonIndexed() : geometry;
  const position = flat.getAttribute('position').array;
  const normal = flat.getAttribute('normal').array;
  const flank: Projection = side > 0 ? 'left' : 'right';
  const parts: Record<'flank' | 'top' | 'under', { positions: number[]; normals: number[] }> = { flank: { positions: [], normals: [] }, top: { positions: [], normals: [] }, under: { positions: [], normals: [] } };
  for (let i = 0; i < position.length; i += 9) {
    const up = (normal[i + 1] + normal[i + 4] + normal[i + 7]) / 3;
    const [x, z] = [Math.abs(position[i]), position[i + 2]];
    const onTop = up > 0.72 && (x < 0.62 || (z > 0.85 && z < 1.9));
    const facing = onTop ? parts.top : parts.flank;
    const part = under && up < -0.2 ? parts.under : facing;
    for (let k = i; k < i + 9; k++) {
      part.positions.push(position[k]);
      part.normals.push(normal[k]);
    }
  }
  add(bucket, paint[flank], project(fromPositions(parts.flank.positions, parts.flank.normals), flank));
  add(bucket, paint.top, project(fromPositions(parts.top.positions, parts.top.normals), 'top'));
  if (under && parts.under.positions.length) add(bucket, under, fromPositions(parts.under.positions, parts.under.normals));
};

export const fromGrid = (positions: number[], indices: number[]) => {
  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new BufferAttribute(new Float32Array(positions), 3));
  geometry.setAttribute('uv', new BufferAttribute(new Float32Array((positions.length / 3) * 2), 2));
  geometry.setIndex(indices);
  geometry.computeVertexNormals();
  return geometry;
};

export const smooth = (points: [number, number][], divisions = points.length * 8): [number, number][] =>
  new CatmullRomCurve3(points.map(([a, b]) => new Vector3(a, b, 0)), true, 'centripetal')
    .getPoints(divisions)
    .slice(0, -1)
    .map((p) => [p.x, p.y]);

export const rounded = (points: [number, number][], radius: number): [number, number][] =>
  points.flatMap((point, i) => {
    const corner = new Vector2(...point);
    const [from, to] = [points[(i + points.length - 1) % points.length], points[(i + 1) % points.length]].map((other) => {
      const towards = new Vector2(...other).sub(corner);
      return towards.setLength(Math.min(radius, towards.length() / 2)).add(corner);
    });
    return Array.from({ length: 9 }, (_, step): [number, number] => {
      const u = step / 8;
      const p = from.clone().multiplyScalar((1 - u) ** 2).addScaledVector(corner, 2 * u * (1 - u)).addScaledVector(to, u * u);
      return [p.x, p.y];
    });
  });

export const sweep = (path: [number, number][], profile: [number, number][]) => {
  const curve = new CatmullRomCurve3(path.map(([x, z]) => new Vector3(x, 0, z)), false, 'centripetal');
  const section = new CatmullRomCurve3(profile.map(([out, y]) => new Vector3(out, y, 0)), false, 'centripetal').getPoints(32);
  const columns = 96;
  const positions = Array.from({ length: columns + 1 }, (_, i) => {
    const at = curve.getPoint(i / columns);
    const along = curve.getTangent(i / columns);
    const out = new Vector3(-along.z, 0, along.x).normalize();
    return section.flatMap((p) => [at.x + out.x * p.x, p.y, at.z + out.z * p.x]);
  }).flat();
  const indices: number[] = [];
  for (let i = 0; i < columns; i++)
    for (let j = 0; j < section.length - 1; j++) {
      const a = i * section.length + j;
      const b = a + section.length;
      indices.push(a, b, a + 1, b, b + 1, a + 1);
    }
  return fromGrid(positions, indices);
};
