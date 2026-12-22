import { createPlane } from './engine/geometry';
import { createMaterial } from './engine/material';
import type { Vector3 } from './engine/math';
import { Group, Mesh } from './engine/scene';
import { Texture } from './engine/texture';
import { createCar } from './car';
import { type VehicleState, WHEEL_RADIUS } from './physics';

const MAX_BUMP = 0.07;
const MAX_DROOP = 0.11;

const paintContactShadow = () => {
  const canvas = document.createElement('canvas');
  canvas.width = 128;
  canvas.height = 256;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  context.filter = 'blur(13px)';
  context.fillStyle = 'rgba(8,14,26,0.85)';
  context.fillRect(26, 30, 76, 196);
  return new Texture(canvas);
};

export const createCarRig = async () => {
  const car = await createCar();
  const root = new Group();
  const shadow = new Mesh(
    createPlane({ width: 2.7, height: 5.3 }).rotateX(-Math.PI / 2),
    createMaterial({ map: paintContactShadow(), isUnlit: true, isTransparent: true, writesDepth: false, polygonOffset: -6 }),
  );
  shadow.renderOrder = 2;
  root.add(car.root, shadow);
  root.rotation.order = 'YXZ';

  const update = (state: VehicleState, origin: Vector3, isBraking: boolean) => {
    root.position.set(state.x - origin.x, state.y - origin.y, state.z - origin.z);
    root.rotation.y = state.yaw;
    car.body.rotation.set(state.pitch, 0, state.roll);
    car.brakeLight.emissiveIntensity = isBraking ? 4 : 1.2;

    for (const wheel of state.wheels) {
      const { steer, spin } = car.wheels[wheel.id];
      const mount = wheel.left * state.roll - wheel.forward * state.pitch;
      const travel = Math.min(Math.max(mount + wheel.compression - state.restCompression, -MAX_DROOP), MAX_BUMP);
      steer.position.y += (WHEEL_RADIUS + travel - steer.position.y) * 0.4;
      steer.rotation.y = wheel.isFront ? state.steerAngle : 0;
      spin.rotation.x = wheel.spin % (Math.PI * 2);
    }

    const [frontLeft, frontRight, rearLeft, rearRight] = state.wheels;
    const front = (frontLeft.ground + frontRight.ground) / 2;
    const rear = (rearLeft.ground + rearRight.ground) / 2;
    const left = (frontLeft.ground + rearLeft.ground) / 2;
    const right = (frontRight.ground + rearRight.ground) / 2;
    shadow.position.y = (front + rear) / 2 - state.y + 0.05;
    shadow.rotation.x = -Math.atan((front - rear) / 2.63);
    shadow.rotation.z = Math.atan((left - right) / 1.6);
    shadow.material.opacity = Math.max(0, 0.8 - Math.max(0, state.y - (front + rear) / 2) * 1.2);
  };

  return { root, body: car.body, update };
};
