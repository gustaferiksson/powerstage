export class Vector3 {
  x: number;
  y: number;
  z: number;

  constructor(x = 0, y = 0, z = 0) {
    this.x = x;
    this.y = y;
    this.z = z;
  }

  set(x: number, y: number, z: number) {
    this.x = x;
    this.y = y;
    this.z = z;
    return this;
  }

  copy(from: Vector3) {
    return this.set(from.x, from.y, from.z);
  }

  clone() {
    return new Vector3(this.x, this.y, this.z);
  }

  add(other: Vector3) {
    return this.set(this.x + other.x, this.y + other.y, this.z + other.z);
  }

  sub(other: Vector3) {
    return this.set(this.x - other.x, this.y - other.y, this.z - other.z);
  }

  addScaledVector(other: Vector3, scale: number) {
    return this.set(this.x + other.x * scale, this.y + other.y * scale, this.z + other.z * scale);
  }

  multiplyScalar(scale: number) {
    return this.set(this.x * scale, this.y * scale, this.z * scale);
  }

  negate() {
    return this.multiplyScalar(-1);
  }

  dot(other: Vector3) {
    return this.x * other.x + this.y * other.y + this.z * other.z;
  }

  crossVectors(a: Vector3, b: Vector3) {
    return this.set(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
  }

  length() {
    return Math.hypot(this.x, this.y, this.z);
  }

  normalize() {
    return this.multiplyScalar(1 / (this.length() || 1));
  }

  distanceTo(other: Vector3) {
    return Math.hypot(this.x - other.x, this.y - other.y, this.z - other.z);
  }

  lerp(other: Vector3, amount: number) {
    return this.set(this.x + (other.x - this.x) * amount, this.y + (other.y - this.y) * amount, this.z + (other.z - this.z) * amount);
  }

  applyMatrix4({ elements: m }: Matrix4) {
    const { x, y, z } = this;
    return this.set(m[0] * x + m[4] * y + m[8] * z + m[12], m[1] * x + m[5] * y + m[9] * z + m[13], m[2] * x + m[6] * y + m[10] * z + m[14]);
  }

  applyAxisAngle(axis: Vector3, angle: number) {
    const rotation = new Quaternion().setFromAxisAngle(axis, angle);
    return this.applyMatrix4(new Matrix4().compose(new Vector3(), rotation, new Vector3(1, 1, 1)));
  }

  setFromMatrixPosition({ elements: m }: Matrix4) {
    return this.set(m[12], m[13], m[14]);
  }

  toArray(): [number, number, number] {
    return [this.x, this.y, this.z];
  }
}

export class Quaternion {
  x: number;
  y: number;
  z: number;
  w: number;

  constructor(x = 0, y = 0, z = 0, w = 1) {
    this.x = x;
    this.y = y;
    this.z = z;
    this.w = w;
  }

  setFromAxisAngle(axis: Vector3, angle: number) {
    const sine = Math.sin(angle / 2);
    this.x = axis.x * sine;
    this.y = axis.y * sine;
    this.z = axis.z * sine;
    this.w = Math.cos(angle / 2);
    return this;
  }

  setFromUnitVectors(from: Vector3, to: Vector3) {
    const axis = new Vector3().crossVectors(from, to);
    const w = from.dot(to) + 1;
    const length = Math.hypot(axis.x, axis.y, axis.z, w);
    this.x = axis.x / length;
    this.y = axis.y / length;
    this.z = axis.z / length;
    this.w = w / length;
    return this;
  }

  premultiply(a: Quaternion) {
    const { x, y, z, w } = this;
    this.x = a.x * w + a.w * x + a.y * z - a.z * y;
    this.y = a.y * w + a.w * y + a.z * x - a.x * z;
    this.z = a.z * w + a.w * z + a.x * y - a.y * x;
    this.w = a.w * w - a.x * x - a.y * y - a.z * z;
    return this;
  }
}

export class Euler {
  x = 0;
  y = 0;
  z = 0;
  order: 'XYZ' | 'YXZ' = 'XYZ';

  set(x: number, y: number, z: number) {
    this.x = x;
    this.y = y;
    this.z = z;
  }

  toQuaternion() {
    const around = (axis: Vector3, angle: number) => new Quaternion().setFromAxisAngle(axis, angle);
    const x = around(new Vector3(1, 0, 0), this.x);
    const y = around(new Vector3(0, 1, 0), this.y);
    const z = around(new Vector3(0, 0, 1), this.z);
    return this.order === 'XYZ' ? z.premultiply(y).premultiply(x) : z.premultiply(x).premultiply(y);
  }
}

export class Matrix4 {
  elements = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];

  copy(from: Matrix4) {
    this.elements = from.elements.slice();
    return this;
  }

  compose(position: Vector3, { x, y, z, w }: Quaternion, scale: Vector3) {
    this.elements = [
      (1 - 2 * (y * y + z * z)) * scale.x, 2 * (x * y + w * z) * scale.x, 2 * (x * z - w * y) * scale.x, 0,
      2 * (x * y - w * z) * scale.y, (1 - 2 * (x * x + z * z)) * scale.y, 2 * (y * z + w * x) * scale.y, 0,
      2 * (x * z + w * y) * scale.z, 2 * (y * z - w * x) * scale.z, (1 - 2 * (x * x + y * y)) * scale.z, 0,
      position.x, position.y, position.z, 1,
    ];
    return this;
  }

  makeTranslation(x: number, y: number, z: number) {
    this.elements = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, z, 1];
    return this;
  }

  multiplyMatrices({ elements: a }: Matrix4, { elements: b }: Matrix4) {
    const product = new Array<number>(16);
    for (let column = 0; column < 16; column += 4) {
      for (let row = 0; row < 4; row++) {
        product[column + row] = a[row] * b[column] + a[row + 4] * b[column + 1] + a[row + 8] * b[column + 2] + a[row + 12] * b[column + 3];
      }
    }
    this.elements = product;
    return this;
  }

  invert() {
    const m = this.elements;
    const b = [
      m[0] * m[5] - m[1] * m[4], m[0] * m[6] - m[2] * m[4], m[0] * m[7] - m[3] * m[4],
      m[1] * m[6] - m[2] * m[5], m[1] * m[7] - m[3] * m[5], m[2] * m[7] - m[3] * m[6],
      m[8] * m[13] - m[9] * m[12], m[8] * m[14] - m[10] * m[12], m[8] * m[15] - m[11] * m[12],
      m[9] * m[14] - m[10] * m[13], m[9] * m[15] - m[11] * m[13], m[10] * m[15] - m[11] * m[14],
    ];
    const determinant = b[0] * b[11] - b[1] * b[10] + b[2] * b[9] + b[3] * b[8] - b[4] * b[7] + b[5] * b[6];
    this.elements = [
      m[5] * b[11] - m[6] * b[10] + m[7] * b[9], m[2] * b[10] - m[1] * b[11] - m[3] * b[9],
      m[13] * b[5] - m[14] * b[4] + m[15] * b[3], m[10] * b[4] - m[9] * b[5] - m[11] * b[3],
      m[6] * b[8] - m[4] * b[11] - m[7] * b[7], m[0] * b[11] - m[2] * b[8] + m[3] * b[7],
      m[14] * b[2] - m[12] * b[5] - m[15] * b[1], m[8] * b[5] - m[10] * b[2] + m[11] * b[1],
      m[4] * b[10] - m[5] * b[8] + m[7] * b[6], m[1] * b[8] - m[0] * b[10] - m[3] * b[6],
      m[12] * b[4] - m[13] * b[2] + m[15] * b[0], m[9] * b[2] - m[8] * b[4] - m[11] * b[0],
      m[5] * b[7] - m[4] * b[9] - m[6] * b[6], m[0] * b[9] - m[1] * b[7] + m[2] * b[6],
      m[13] * b[1] - m[12] * b[3] - m[14] * b[0], m[8] * b[3] - m[9] * b[1] + m[10] * b[0],
    ].map((value) => value / determinant);
    return this;
  }

  determinant3() {
    const m = this.elements;
    return m[0] * (m[5] * m[10] - m[6] * m[9]) - m[4] * (m[1] * m[10] - m[2] * m[9]) + m[8] * (m[1] * m[6] - m[2] * m[5]);
  }

  maxScale() {
    const m = this.elements;
    return Math.max(Math.hypot(m[0], m[1], m[2]), Math.hypot(m[4], m[5], m[6]), Math.hypot(m[8], m[9], m[10]));
  }

  makeBasisInverse(options: { right: Vector3; up: Vector3; back: Vector3; eye: Vector3 }) {
    const { right, up, back, eye } = options;
    this.elements = [
      right.x, up.x, back.x, 0, right.y, up.y, back.y, 0, right.z, up.z, back.z, 0,
      -right.dot(eye), -up.dot(eye), -back.dot(eye), 1,
    ];
    return this;
  }
}

const toLinear = (value: number) => (value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4);

export class Color {
  r: number;
  g: number;
  b: number;

  constructor(hexOrRed: number, green?: number, blue?: number) {
    if (green !== undefined && blue !== undefined) {
      this.r = hexOrRed;
      this.g = green;
      this.b = blue;
      return;
    }
    this.r = toLinear(((hexOrRed >> 16) & 255) / 255);
    this.g = toLinear(((hexOrRed >> 8) & 255) / 255);
    this.b = toLinear((hexOrRed & 255) / 255);
  }
}

export type Sphere = { centre: Vector3; radius: number };

export const frustumPlanes = ({ elements: m }: Matrix4) =>
  [0, 1, 2].flatMap((axis) =>
    [1, -1].map((sign) => {
      const plane = [0, 4, 8, 12].map((column) => m[column + 3] + sign * m[column + axis]);
      const length = Math.hypot(plane[0], plane[1], plane[2]);
      return plane.map((value) => value / length);
    }),
  );
