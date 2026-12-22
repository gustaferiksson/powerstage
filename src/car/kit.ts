import { BufferAttribute, BufferGeometry, ExtrudeGeometry, Mesh, Shape, TubeGeometry, CatmullRomCurve3, Vector3, type Material, type Object3D } from 'three';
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

export const sideShape = (points: [number, number][], x: number, width: number, bevel = 0.008) => {
  const shape = new Shape();
  points.forEach(([z, y], i) => (i ? shape.lineTo(z, y) : shape.moveTo(z, y)));
  const geometry = new ExtrudeGeometry(shape, { depth: width, bevelThickness: bevel, bevelSize: bevel, bevelSegments: 2 });
  geometry.rotateY(-Math.PI / 2);
  geometry.translate(x + width / 2, 0, 0);
  return geometry;
};

export const planShape = (points: [number, number][], y: number, height: number, bevel = 0.008) => {
  const shape = new Shape();
  points.forEach(([x, z], i) => (i ? shape.lineTo(x, -z) : shape.moveTo(x, -z)));
  const geometry = new ExtrudeGeometry(shape, { depth: height, bevelThickness: bevel, bevelSize: bevel, bevelSegments: 2 });
  geometry.rotateX(-Math.PI / 2);
  geometry.translate(0, y, 0);
  return geometry;
};

export const faceShape = (points: [number, number][], z: number, depth: number, bevel = 0.006) => {
  const shape = new Shape();
  points.forEach(([x, y], i) => (i ? shape.lineTo(x, y) : shape.moveTo(x, y)));
  const geometry = new ExtrudeGeometry(shape, { depth, bevelThickness: bevel, bevelSize: bevel, bevelSegments: 2 });
  geometry.translate(0, 0, z - depth / 2);
  return geometry;
};

export const tube = (points: [number, number, number][], radius: number, segments = points.length * 8) =>
  new TubeGeometry(new CatmullRomCurve3(points.map((p) => new Vector3(...p)), false, 'catmullrom', 0.1), segments, radius, 8);

export const addFlank = (bucket: Bucket, paint: Record<Projection, Material>, side: number, geometry: BufferGeometry) => {
  const flat = geometry.index ? geometry.toNonIndexed() : geometry;
  const position = flat.getAttribute('position').array;
  const normal = flat.getAttribute('normal').array;
  const flank: Projection = side > 0 ? 'left' : 'right';
  const parts: Record<'flank' | 'top', { positions: number[]; normals: number[] }> = { flank: { positions: [], normals: [] }, top: { positions: [], normals: [] } };
  for (let i = 0; i < position.length; i += 9) {
    const part = (normal[i + 1] + normal[i + 4] + normal[i + 7]) / 3 > 0.72 ? parts.top : parts.flank;
    for (let k = i; k < i + 9; k++) {
      part.positions.push(position[k]);
      part.normals.push(normal[k]);
    }
  }
  add(bucket, paint[flank], project(fromPositions(parts.flank.positions, parts.flank.normals), flank));
  add(bucket, paint.top, project(fromPositions(parts.top.positions, parts.top.normals), 'top'));
};
