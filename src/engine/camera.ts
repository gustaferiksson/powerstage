import { Matrix4, Vector3 } from './math';

export const viewFrom = (options: { eye: Vector3; target: Vector3; up: Vector3 }) => {
  const { eye, target, up } = options;
  const back = eye.clone().sub(target).normalize();
  const right = new Vector3().crossVectors(up, back).normalize();
  return new Matrix4().makeBasisInverse({ right, up: new Vector3().crossVectors(back, right), back, eye });
};

export class PerspectiveCamera {
  readonly position = new Vector3();
  readonly up = new Vector3(0, 1, 0);
  readonly near: number;
  readonly far: number;
  fov = 55;
  aspect = 1;
  viewShift = { x: 0, y: 0 };
  view = new Matrix4();
  projection = new Matrix4();
  private readonly target = new Vector3();

  constructor(near: number, far: number) {
    this.near = near;
    this.far = far;
  }

  lookAt(x: number, y: number, z: number) {
    this.target.set(x, y, z);
  }

  getWorldDirection() {
    return this.target.clone().sub(this.position).normalize();
  }

  update() {
    const { near, far, aspect, viewShift } = this;
    this.view = viewFrom({ eye: this.position, target: this.target, up: this.up });
    const scale = 1 / Math.tan((this.fov * Math.PI) / 360);
    this.projection.elements = [
      scale / aspect, 0, 0, 0, 0, scale, 0, 0,
      viewShift.x * 2, -viewShift.y * 2, (far + near) / (near - far), -1,
      0, 0, (2 * far * near) / (near - far), 0,
    ];
  }
}
