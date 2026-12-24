import { createDriverHead } from './driver-head';
import { PerspectiveCamera } from './engine/camera';
import { Vector3 } from './engine/math';
import type { VehicleState } from './physics';
import type { Road } from './road';

export const CAMERA_VIEWS = ['chase', 'far', 'bonnet', 'driver', 'trackside'] as const;
export type CameraView = (typeof CAMERA_VIEWS)[number] | 'orbit';

const CHASE = {
  chase: { distance: 6, height: 1.95, aim: 0.95 },
  far: { distance: 8.2, height: 2.9, aim: 1.0 },
};

export const createChaseCamera = (road: Road) => {
  const camera = new PerspectiveCamera(0.12, 6000);
  const head = createDriverHead();
  const trackside = new Vector3();
  let tracksideArc = Number.NEGATIVE_INFINITY;
  let heading = 0;
  let elevation = 0;
  let shake = 0;
  let clock = 0;
  let isFirst = true;

  const update = (options: { state: VehicleState; delta: number; origin: Vector3; view: CameraView }) => {
    const { state, delta, origin, view } = options;
    clock += delta;
    const speed = Math.hypot(state.velocityX, state.velocityZ);
    const travel = speed > 4 && state.forwardSpeed > 0 ? Math.atan2(state.velocityX, state.velocityZ) : state.yaw;
    const drift = Math.atan2(Math.sin(travel - state.yaw), Math.cos(travel - state.yaw));
    const wanted = state.yaw + drift * 0.55;
    const turn = Math.atan2(Math.sin(wanted - heading), Math.cos(wanted - heading));
    heading += isFirst ? turn : turn * (1 - Math.exp(-delta * 7));
    elevation += isFirst ? state.y - elevation : (state.y - elevation) * (1 - Math.exp(-delta * 13));
    shake = Math.max(shake * Math.exp(-delta * 6), Math.min(1, state.impact / 12));
    isFirst = false;

    const carX = state.x - origin.x;
    const carY = state.y - origin.y;
    const carZ = state.z - origin.z;
    const rattle = Math.min(1, speed / 45) * 0.007 + shake * 0.14;
    const jitterX = Math.sin(clock * 47) * rattle;
    const jitterY = Math.sin(clock * 61 + 1) * rattle;

    const keepAboveGround = (clearance: number) => {
      const ground = road.heightAt(camera.position.x + origin.x, camera.position.z + origin.z) - origin.y;
      camera.position.y = Math.max(camera.position.y, ground + clearance);
    };

    let fov = 52 + Math.min(1, speed / 50) * 20;
    camera.up.set(0, 1, 0);

    if (view === 'chase' || view === 'far') {
      const { distance, height, aim } = CHASE[view];
      const reach = distance - Math.min(0.5, speed * 0.012);
      camera.position.set(carX - Math.sin(heading) * reach, elevation - origin.y + height, carZ - Math.cos(heading) * reach);
      keepAboveGround(0.5);
      camera.position.x += jitterX;
      camera.position.y += jitterY;
      camera.lookAt(carX + Math.sin(heading) * 3, elevation - origin.y + aim, carZ + Math.cos(heading) * 3);
    }

    if (view === 'bonnet') {
      const sin = Math.sin(state.yaw);
      const cos = Math.cos(state.yaw);
      const forward = 0.98;
      camera.up.set(-state.roll * cos, 1, state.roll * sin);
      camera.position.set(carX + sin * forward + jitterX, carY + 1.2 - state.pitch * forward + jitterY, carZ + cos * forward);
      camera.lookAt(carX + sin * 12, carY + 0.95 - state.pitch * 12, carZ + cos * 12);
      fov = 62 + Math.min(1, speed / 50) * 14;
    }

    if (view === 'driver') {
      const { eye, target, up } = head.update({ state, delta, drift, position: new Vector3(carX, carY, carZ) });
      camera.up.copy(up);
      camera.position.copy(eye);
      camera.lookAt(target.x, target.y, target.z);
      fov = 56 + Math.min(1, speed / 50) * 5;
    }

    if (view === 'trackside') {
      const arc = road.locate(state.x, state.z).row.arc;
      const gap = tracksideArc - arc;
      if (gap < -30 || gap > 90) {
        tracksideArc = arc + 48;
        const side = Math.floor(arc / 48) % 2 === 0 ? 1 : -1;
        const { halfWidth } = road.at(road.zAtArc(tracksideArc));
        const { x, z } = road.place(tracksideArc, side * (halfWidth + 2.6));
        trackside.set(x, road.heightAt(x, z) + 3.6, z);
      }
      camera.position.copy(trackside).sub(origin);
      camera.lookAt(carX, carY + 0.6, carZ);
      const range = Math.hypot(camera.position.x - carX, camera.position.z - carZ);
      fov = Math.max(9, Math.min(55, (2 * Math.atan(4.2 / range) * 180) / Math.PI));
    }

    if (view === 'orbit') {
      const angle = heading + Math.PI * 0.8 + clock * 0.16;
      const height = 1.05 + Math.sin(clock * 0.21) * 0.45;
      camera.position.set(carX + Math.sin(angle) * 7, carY + height, carZ + Math.cos(angle) * 7);
      keepAboveGround(0.55);
      camera.lookAt(carX, carY + 0.62, carZ);
      fov = 42;
    }

    camera.fov = fov;
    camera.viewShift = view === 'orbit' ? { x: camera.aspect > 1.2 ? -0.17 : 0, y: 0.1 } : { x: 0, y: 0 };
    camera.update();
  };

  return { camera, update };
};
