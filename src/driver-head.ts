import { CHASSIS_OFFSET } from './car';
import { DRIVER_EYE } from './car/cockpit-parts';
import { Euler, Matrix4, Vector3 } from './engine/math';
import type { VehicleState } from './physics';

const LOOK_DOWN = 0.085;
const NECK_SPEED = 9;
const TELEPORT = 6;
const MAX_GAZE = 0.36;
const UNIT = new Vector3(1, 1, 1);

export const createDriverHead = () => {
  const lean = new Vector3();
  const leanRate = new Vector3();
  const before = new Vector3();
  const body = new Euler();
  body.order = 'YXZ';
  const gaze = { yaw: 0, pitch: 0, roll: 0 };

  const update = (options: { state: VehicleState; delta: number; drift: number; position: Vector3 }) => {
    const { state, delta, drift, position } = options;
    const velocity = new Vector3(state.velocityX, state.velocityY, state.velocityZ);
    const change = velocity.clone().sub(before);
    before.copy(velocity);
    if (change.length() > TELEPORT) {
      change.set(0, 0, 0);
      lean.set(0, 0, 0);
      leanRate.set(0, 0, 0);
      Object.assign(gaze, { yaw: 0, pitch: state.pitch, roll: state.roll });
    }

    const force = change.multiplyScalar(1 / delta).applyAxisAngle(new Vector3(0, 1, 0), -state.yaw);
    const wanted = new Vector3(0.03 * Math.tanh(-force.x / 10), 0.03 * Math.tanh(-force.y / 20), 0.04 * Math.tanh(-force.z / 10));
    leanRate.addScaledVector(wanted.sub(lean), NECK_SPEED * NECK_SPEED * delta).addScaledVector(leanRate, -Math.min(1, 2 * NECK_SPEED * delta));
    lean.addScaledVector(leanRate, delta);

    const settle = 1 - Math.exp(-delta * 3);
    const cornering = state.yawRate * 0.13 * Math.max(0, 1 - Math.abs(drift) / 0.15);
    const glance = MAX_GAZE * Math.tanh((drift * 0.5 + cornering) / MAX_GAZE);
    gaze.yaw += (glance - gaze.yaw) * (1 - Math.exp(-delta * 4));
    gaze.pitch += (state.pitch - gaze.pitch) * settle;
    gaze.roll += (state.roll - gaze.roll) * settle;
    const lift = (state.pitch - gaze.pitch) * 0.35 - LOOK_DOWN;
    const level = (state.roll - gaze.roll) * 0.35;

    body.set(state.pitch, state.yaw, state.roll);
    const turn = new Matrix4().compose(new Vector3(), body.toQuaternion(), UNIT);
    const eye = DRIVER_EYE.clone().add(CHASSIS_OFFSET).add(lean).applyMatrix4(turn).add(position);
    const target = new Vector3(Math.sin(gaze.yaw) * Math.cos(lift), Math.sin(lift), Math.cos(gaze.yaw) * Math.cos(lift)).applyMatrix4(turn).add(eye);
    const up = new Vector3(Math.sin(level), Math.cos(level), 0).applyMatrix4(turn);
    return { eye, target, up };
  };

  return { update };
};
