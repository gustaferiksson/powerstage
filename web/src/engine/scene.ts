import { type BufferGeometry, instancedSphere } from './geometry';
import type { PointsMaterial, StandardMaterial } from './material';
import { type Color, Euler, Matrix4, type Sphere, Vector3 } from './math';
import type { Texture } from './texture';

const UNIT = new Vector3(1, 1, 1);

export class Group {
  name = '';
  visible = true;
  readonly position = new Vector3();
  readonly rotation = new Euler();
  readonly matrixWorld = new Matrix4();
  readonly children: Group[] = [];
  private readonly local = new Matrix4();
  private readonly placed = [NaN, 0, 0, 0, 0, 0];

  add(...objects: Group[]) {
    this.children.push(...objects);
  }

  remove(...objects: Group[]) {
    for (const object of objects) {
      const index = this.children.indexOf(object);
      if (index >= 0) this.children.splice(index, 1);
    }
  }

  traverse(visit: (object: Group) => void) {
    visit(this);
    for (const child of this.children) child.traverse(visit);
  }

  updateWorld(parent: Matrix4 | null, hasParentMoved: boolean) {
    const { position, rotation, placed } = this;
    const hasTurned = placed[3] !== rotation.x || placed[4] !== rotation.y || placed[5] !== rotation.z;
    const hasMoved = hasTurned || placed[0] !== position.x || placed[1] !== position.y || placed[2] !== position.z;
    if (hasMoved) {
      this.placed.splice(0, 6, position.x, position.y, position.z, rotation.x, rotation.y, rotation.z);
      this.local.compose(position, rotation.toQuaternion(), UNIT);
    }
    const isStale = hasMoved || hasParentMoved;
    if (isStale && parent) this.matrixWorld.multiplyMatrices(parent, this.local);
    else if (isStale) this.matrixWorld.copy(this.local);
    for (const child of this.children) child.updateWorld(this.matrixWorld, isStale);
  }
}

export class Mesh extends Group {
  geometry: BufferGeometry;
  readonly material: StandardMaterial;
  castShadow = false;
  receiveShadow = false;
  frustumCulled = true;
  renderOrder = 0;

  constructor(geometry: BufferGeometry, material: StandardMaterial) {
    super();
    this.geometry = geometry;
    this.material = material;
  }

  get boundingSphere(): Sphere {
    return this.geometry.boundingSphere;
  }
}

export class InstancedMesh extends Mesh {
  readonly matrices: Matrix4[];
  readonly colors: Color[] | null;
  freeGpu: (() => void) | null = null;
  private sphere: Sphere | null = null;

  constructor(geometry: BufferGeometry, material: StandardMaterial, instances: { matrices: Matrix4[]; colors?: Color[] }) {
    super(geometry, material);
    this.matrices = instances.matrices;
    this.colors = instances.colors ?? null;
  }

  override get boundingSphere() {
    this.sphere ??= instancedSphere(this.geometry.boundingSphere, this.matrices);
    return this.sphere;
  }

  dispose() {
    this.freeGpu?.();
    this.freeGpu = null;
  }
}

export class Points extends Group {
  readonly geometry: BufferGeometry;
  readonly material: PointsMaterial;

  constructor(geometry: BufferGeometry, material: PointsMaterial) {
    super();
    this.geometry = geometry;
    this.material = material;
  }
}

export type Sky = {
  panorama: Texture;
  rotation: number;
  intensity: number;
  ambient: Color;
  fog: { color: Color; sunTint: Color; density: number };
  sun: {
    direction: Vector3;
    color: Color;
    target: Vector3;
    distance: number;
    shadow: { size: number; radius: number; far: number; bias: number; normalBias: number };
  };
};

export class Scene extends Group {
  sky: Sky | null = null;
}
