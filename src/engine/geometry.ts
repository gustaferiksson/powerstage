import { Vector3, type Matrix4, type Sphere } from './math';

export class BufferAttribute<Data extends Float32Array | Uint32Array = Float32Array> {
  array: Data;
  itemSize: number;
  version = 0;
  isDynamic = false;
  updateRanges: { start: number; count: number }[] = [];
  freeGpu: (() => void) | null = null;

  constructor(array: Data, itemSize: number) {
    this.array = array;
    this.itemSize = itemSize;
  }

  get count() {
    return this.array.length / this.itemSize;
  }

  set needsUpdate(value: boolean) {
    if (value) this.version++;
  }

  makeDynamic() {
    this.isDynamic = true;
    return this;
  }

  addUpdateRange(start: number, count: number) {
    this.updateRanges.push({ start, count });
  }

  clearUpdateRanges() {
    this.updateRanges = [];
  }

  getX(index: number) {
    return this.array[index * this.itemSize];
  }

  getY(index: number) {
    return this.array[index * this.itemSize + 1];
  }

  getZ(index: number) {
    return this.array[index * this.itemSize + 2];
  }

  setX(index: number, x: number) {
    this.array[index * this.itemSize] = x;
  }

  setY(index: number, y: number) {
    this.array[index * this.itemSize + 1] = y;
  }

  setZ(index: number, z: number) {
    this.array[index * this.itemSize + 2] = z;
  }

  setXY(index: number, x: number, y: number) {
    this.setX(index, x);
    this.setY(index, y);
  }

  setXYZ(index: number, x: number, y: number, z: number) {
    const base = index * this.itemSize;
    this.array[base] = x;
    this.array[base + 1] = y;
    this.array[base + 2] = z;
  }
}

export type Attributes = { position: BufferAttribute; normal: BufferAttribute; uv: BufferAttribute } & { [name: string]: BufferAttribute | undefined };

export class BufferGeometry {
  attributes = {} as Attributes;
  index: BufferAttribute<Uint32Array> | null = null;
  freeGpu: (() => void) | null = null;
  private sphere: Sphere | null = null;

  setAttribute(name: string, attribute: BufferAttribute) {
    this.attributes[name] = attribute;
    return this;
  }

  setIndex(index: number[] | BufferAttribute<Uint32Array> | null) {
    this.index = Array.isArray(index) ? new BufferAttribute(new Uint32Array(index), 1) : index;
    return this;
  }

  get boundingSphere(): Sphere {
    if (this.sphere) return this.sphere;
    const { min, max } = this.boundingBox();
    const centre = min.clone().add(max).multiplyScalar(0.5);
    const { position } = this.attributes;
    let radius = 0;
    for (let vertex = 0; vertex < position.count; vertex++) {
      radius = Math.max(radius, Math.hypot(position.getX(vertex) - centre.x, position.getY(vertex) - centre.y, position.getZ(vertex) - centre.z));
    }
    this.sphere = { centre, radius };
    return this.sphere;
  }

  boundingBox() {
    const { position } = this.attributes;
    const min = new Vector3(Infinity, Infinity, Infinity);
    const max = new Vector3(-Infinity, -Infinity, -Infinity);
    for (let vertex = 0; vertex < position.count; vertex++) {
      const [x, y, z] = [position.getX(vertex), position.getY(vertex), position.getZ(vertex)];
      min.set(Math.min(min.x, x), Math.min(min.y, y), Math.min(min.z, z));
      max.set(Math.max(max.x, x), Math.max(max.y, y), Math.max(max.z, z));
    }
    return { min, max };
  }

  private mapVectors(attribute: BufferAttribute | undefined, change: (vector: Vector3) => void) {
    if (!attribute) return;
    const vector = new Vector3();
    for (let vertex = 0; vertex < attribute.count; vertex++) {
      vector.set(attribute.getX(vertex), attribute.getY(vertex), attribute.getZ(vertex));
      change(vector);
      attribute.setXYZ(vertex, vector.x, vector.y, vector.z);
    }
    attribute.needsUpdate = true;
    this.sphere = null;
  }

  translate(x: number, y: number, z: number) {
    this.mapVectors(this.attributes.position, (vector) => vector.set(vector.x + x, vector.y + y, vector.z + z));
    return this;
  }

  scale(size: number) {
    this.mapVectors(this.attributes.position, (vector) => vector.multiplyScalar(size));
    return this;
  }

  rotateX(angle: number) {
    const [sine, cosine] = [Math.sin(angle), Math.cos(angle)];
    const turn = (vector: Vector3) => vector.set(vector.x, vector.y * cosine - vector.z * sine, vector.y * sine + vector.z * cosine);
    this.mapVectors(this.attributes.position, turn);
    this.mapVectors(this.attributes.normal, turn);
    return this;
  }

  rotateY(angle: number) {
    const [sine, cosine] = [Math.sin(angle), Math.cos(angle)];
    const turn = (vector: Vector3) => vector.set(vector.x * cosine + vector.z * sine, vector.y, vector.z * cosine - vector.x * sine);
    this.mapVectors(this.attributes.position, turn);
    this.mapVectors(this.attributes.normal, turn);
    return this;
  }

  toNonIndexed() {
    const { index } = this;
    if (!index) return this;
    const flat = new BufferGeometry();
    for (const [name, attribute] of Object.entries(this.attributes)) {
      if (!attribute) continue;
      const { itemSize, array } = attribute;
      const values = new Float32Array(index.count * itemSize);
      index.array.forEach((source, vertex) => values.set(array.subarray(source * itemSize, (source + 1) * itemSize), vertex * itemSize));
      flat.setAttribute(name, new BufferAttribute(values, itemSize));
    }
    return flat;
  }

  computeVertexNormals() {
    const { position } = this.attributes;
    const normals = new Float32Array(position.count * 3);
    const corners = this.index?.array ?? Uint32Array.from({ length: position.count }, (_, vertex) => vertex);
    for (let corner = 0; corner < corners.length; corner += 3) {
      const triangle = corners.subarray(corner, corner + 3);
      const normal = faceNormal(position, triangle);
      for (const vertex of triangle) {
        normals[vertex * 3] += normal.x;
        normals[vertex * 3 + 1] += normal.y;
        normals[vertex * 3 + 2] += normal.z;
      }
    }
    this.setAttribute('normal', new BufferAttribute(normals, 3));
    this.mapVectors(this.attributes.normal, (vector) => vector.normalize());
  }

  dispose() {
    this.freeGpu?.();
    this.freeGpu = null;
    for (const attribute of [...Object.values(this.attributes), this.index]) {
      attribute?.freeGpu?.();
      if (attribute) attribute.freeGpu = null;
    }
  }
}

const faceNormal = (position: BufferAttribute, [a, b, c]: Uint32Array) => {
  const corner = new Vector3(position.getX(a), position.getY(a), position.getZ(a));
  const along = new Vector3(position.getX(b), position.getY(b), position.getZ(b)).sub(corner);
  const across = new Vector3(position.getX(c), position.getY(c), position.getZ(c)).sub(corner);
  return new Vector3().crossVectors(along, across);
};

const fromArrays = (options: { positions: number[]; normals?: number[]; uvs?: number[]; indices?: number[] }) => {
  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new BufferAttribute(new Float32Array(options.positions), 3));
  if (options.indices) geometry.setIndex(options.indices);
  if (options.normals) geometry.setAttribute('normal', new BufferAttribute(new Float32Array(options.normals), 3));
  else geometry.computeVertexNormals();
  const uvs = options.uvs ? new Float32Array(options.uvs) : new Float32Array((options.positions.length / 3) * 2);
  return geometry.setAttribute('uv', new BufferAttribute(uvs, 2));
};

export const createPlane = (options: { width: number; height: number; columns?: number; rows?: number }) => {
  const { width, height, columns = 1, rows = 1 } = options;
  const positions: number[] = [];
  const normals: number[] = [];
  const uvs: number[] = [];
  const indices: number[] = [];
  for (let row = 0; row <= rows; row++) {
    for (let column = 0; column <= columns; column++) {
      positions.push((column / columns - 0.5) * width, (0.5 - row / rows) * height, 0);
      normals.push(0, 0, 1);
      uvs.push(column / columns, 1 - row / rows);
      if (row === rows || column === columns) continue;
      const corner = row * (columns + 1) + column;
      const below = corner + columns + 1;
      indices.push(corner, below, corner + 1, below, below + 1, corner + 1);
    }
  }
  return fromArrays({ positions, normals, uvs, indices });
};

export const createBox = (width: number, height: number, depth: number) => {
  const quarter = Math.PI / 2;
  const sides = [0, 1, 2, 3].map((turn) => {
    const isEnd = turn % 2 === 1;
    return createPlane({ width: isEnd ? depth : width, height }).translate(0, 0, (isEnd ? width : depth) / 2).rotateY(turn * quarter);
  });
  const caps = [-quarter, quarter].map((turn) => createPlane({ width, height: depth }).translate(0, 0, height / 2).rotateX(turn));
  return mergeGeometries([...sides, ...caps]);
};

export const createCylinder = (options: { top: number; bottom: number; height: number; sides: number; isOpen?: boolean }) => {
  const { top, bottom, height, sides, isOpen } = options;
  const positions: number[] = [];
  const normals: number[] = [];
  const uvs: number[] = [];
  const indices: number[] = [];
  const slope = (bottom - top) / height;
  for (let side = 0; side <= sides; side++) {
    const angle = (side / sides) * Math.PI * 2;
    const normal = new Vector3(Math.sin(angle), slope, Math.cos(angle)).normalize();
    for (const [radius, y] of [[top, height / 2], [bottom, -height / 2]]) {
      positions.push(Math.sin(angle) * radius, y, Math.cos(angle) * radius);
      normals.push(normal.x, normal.y, normal.z);
      uvs.push(side / sides, y > 0 ? 1 : 0);
    }
    if (side === sides) continue;
    const base = side * 2;
    indices.push(base, base + 1, base + 2, base + 1, base + 3, base + 2);
  }
  if (isOpen) return fromArrays({ positions, normals, uvs, indices });

  for (const [radius, end] of [[top, 1], [bottom, -1]]) {
    const hub = positions.length / 3;
    positions.push(0, (end * height) / 2, 0);
    normals.push(0, end, 0);
    uvs.push(0.5, 0.5);
    for (let side = 0; side <= sides; side++) {
      const angle = (side / sides) * Math.PI * 2;
      positions.push(Math.sin(angle) * radius, (end * height) / 2, Math.cos(angle) * radius);
      normals.push(0, end, 0);
      uvs.push(0.5 + Math.cos(angle) / 2, 0.5 + Math.sin(angle) / 2);
      if (side === sides) continue;
      const rim = hub + 1 + side;
      indices.push(hub, end > 0 ? rim : rim + 1, end > 0 ? rim + 1 : rim);
    }
  }
  return fromArrays({ positions, normals, uvs, indices });
};

export const createFlatTube = (options: { path: Vector3[]; radius: number; sides: number }) => {
  const { path, radius, sides } = options;
  const positions: number[] = [];
  const normals: number[] = [];
  const uvs: number[] = [];
  const indices: number[] = [];
  const outOfPlane = new Vector3(0, 0, -1);
  path.forEach((point, step) => {
    const tangent = path[Math.min(path.length - 1, step + 1)].clone().sub(path[Math.max(0, step - 1)]).normalize();
    const inPlane = new Vector3().crossVectors(tangent, outOfPlane);
    for (let side = 0; side <= sides; side++) {
      const angle = (side / sides) * Math.PI * 2;
      const normal = outOfPlane.clone().multiplyScalar(-Math.cos(angle)).addScaledVector(inPlane, Math.sin(angle));
      const vertex = point.clone().addScaledVector(normal, radius);
      positions.push(vertex.x, vertex.y, vertex.z);
      normals.push(normal.x, normal.y, normal.z);
      uvs.push(step / (path.length - 1), side / sides);
      if (step === path.length - 1 || side === sides) continue;
      const corner = step * (sides + 1) + side;
      const ahead = corner + sides + 1;
      indices.push(corner, ahead, corner + 1, corner + 1, ahead, ahead + 1);
    }
  });
  return fromArrays({ positions, normals, uvs, indices });
};

type Outline = [number, number][];

const turnOf = ([ax, ay]: [number, number], [bx, by]: [number, number], [cx, cy]: [number, number]) => (bx - ax) * (cy - ay) - (by - ay) * (cx - ax);

const triangulate = (outline: Outline) => {
  const remaining = outline.map((_, index) => index);
  const triangles: [number, number, number][] = [];
  while (remaining.length > 3) {
    const ear = remaining.findIndex((current, place) => {
      const before = remaining[(place + remaining.length - 1) % remaining.length];
      const after = remaining[(place + 1) % remaining.length];
      const [a, b, c] = [outline[before], outline[current], outline[after]];
      if (turnOf(a, b, c) <= 0) return false;
      return !remaining.some((other) => {
        if (other === before || other === current || other === after) return false;
        const point = outline[other];
        return turnOf(a, b, point) >= 0 && turnOf(b, c, point) >= 0 && turnOf(c, a, point) >= 0;
      });
    });
    const place = Math.max(0, ear);
    const before = remaining[(place + remaining.length - 1) % remaining.length];
    const after = remaining[(place + 1) % remaining.length];
    triangles.push([before, remaining[place], after]);
    remaining.splice(place, 1);
  }
  triangles.push([remaining[0], remaining[1], remaining[2]]);
  return triangles;
};

export const extrude = (shape: Outline, options: { depth: number; steps: number; bevelSize: number; bevelDepth: number; bevelOffset: number }) => {
  const { depth, steps, bevelSize, bevelDepth, bevelOffset } = options;
  const area = shape.reduce((sum, [x, y], index) => {
    const [nextX, nextY] = shape[(index + 1) % shape.length];
    return sum + x * nextY - nextX * y;
  }, 0);
  const outline = area > 0 ? shape : shape.toReversed();
  const outward = outline.map(([x, y], index) => {
    const [beforeX, beforeY] = outline[(index + outline.length - 1) % outline.length];
    const [afterX, afterY] = outline[(index + 1) % outline.length];
    const inLength = Math.hypot(x - beforeX, y - beforeY);
    const outLength = Math.hypot(afterX - x, afterY - y);
    const [ax, ay] = [(y - beforeY) / inLength, -(x - beforeX) / inLength];
    const [bx, by] = [(afterY - y) / outLength, -(afterX - x) / outLength];
    const spread = Math.max(0.5, 1 + ax * bx + ay * by);
    return [(ax + bx) / spread, (ay + by) / spread];
  });

  const bevel = bevelSize > 0 ? [0, 1, 2, 3, 4].map((step) => (step / 5) * (Math.PI / 2)) : [];
  const layers = [
    ...bevel.map((angle) => ({ z: -bevelDepth * Math.cos(angle), swell: bevelSize * Math.sin(angle) + bevelOffset })),
    ...Array.from({ length: steps + 1 }, (_, step) => ({ z: (step / steps) * depth, swell: bevelSize + bevelOffset })),
    ...bevel.toReversed().map((angle) => ({ z: depth + bevelDepth * Math.cos(angle), swell: bevelSize * Math.sin(angle) + bevelOffset })),
  ].map(({ z, swell }) => outline.map(([x, y], index) => [x + outward[index][0] * swell, y + outward[index][1] * swell, z]));

  const positions: number[] = [];
  const last = layers[layers.length - 1];
  for (const [a, b, c] of triangulate(outline)) {
    positions.push(...layers[0][c], ...layers[0][b], ...layers[0][a]);
    positions.push(...last[a], ...last[b], ...last[c]);
  }
  for (let layer = 0; layer < layers.length - 1; layer++) {
    for (let index = 0; index < outline.length; index++) {
      const next = (index + 1) % outline.length;
      const [a, b] = [layers[layer][index], layers[layer][next]];
      const [c, d] = [layers[layer + 1][next], layers[layer + 1][index]];
      positions.push(...a, ...b, ...d, ...b, ...c, ...d);
    }
  }
  return fromArrays({ positions });
};

export const mergeGeometries = (parts: BufferGeometry[]) => {
  const flat = parts.map((part) => part.toNonIndexed());
  const merged = new BufferGeometry();
  for (const [name, itemSize] of [['position', 3], ['normal', 3], ['uv', 2]] as const) {
    const values = new Float32Array(flat.reduce((sum, part) => sum + part.attributes[name].array.length, 0));
    let offset = 0;
    for (const part of flat) {
      values.set(part.attributes[name].array, offset);
      offset += part.attributes[name].array.length;
    }
    merged.setAttribute(name, new BufferAttribute(values, itemSize));
  }
  return merged;
};

export const creaseNormals = (geometry: BufferGeometry, creaseAngle: number) => {
  const flat = geometry.toNonIndexed();
  const { position } = flat.attributes;
  const threshold = Math.cos(creaseAngle);
  const faces: Vector3[] = [];
  const sharing = new Map<string, Vector3[]>();
  const keyOf = (vertex: number) => [position.getX(vertex), position.getY(vertex), position.getZ(vertex)].map((value) => Math.round(value * 1e4)).join();
  for (let vertex = 0; vertex < position.count; vertex += 3) {
    const normal = faceNormal(position, Uint32Array.of(vertex, vertex + 1, vertex + 2)).normalize();
    faces.push(normal);
    for (const corner of [vertex, vertex + 1, vertex + 2]) {
      const key = keyOf(corner);
      const list = sharing.get(key);
      if (list) list.push(normal);
      else sharing.set(key, [normal]);
    }
  }
  const normals = new Float32Array(position.count * 3);
  for (let vertex = 0; vertex < position.count; vertex++) {
    const face = faces[Math.floor(vertex / 3)];
    const sum = new Vector3();
    for (const other of sharing.get(keyOf(vertex)) ?? []) if (other.dot(face) > threshold) sum.add(other);
    normals.set(sum.normalize().toArray(), vertex * 3);
  }
  return flat.setAttribute('normal', new BufferAttribute(normals, 3));
};

export const instancedSphere = (sphere: Sphere, matrices: Matrix4[]): Sphere => {
  const centres = matrices.map((matrix) => sphere.centre.clone().applyMatrix4(matrix));
  const middle = centres.reduce((sum, centre) => sum.add(centre), new Vector3()).multiplyScalar(1 / Math.max(1, centres.length));
  const radius = centres.reduce((widest, centre, index) => Math.max(widest, centre.distanceTo(middle) + sphere.radius * matrices[index].maxScale()), 0);
  return { centre: middle, radius };
};
