import type { Controls, VehicleState } from './physics';
import { roadCurvature, roadX } from './road';

export const driveAlongRoad = (state: VehicleState): Controls => {
  const speed = Math.max(0, state.forwardSpeed);
  const ahead = 7 + speed * 0.42;
  const targetZ = state.z + ahead;
  const bearing = Math.atan2(roadX(targetZ) - state.x, ahead);
  const error = Math.atan2(Math.sin(bearing - state.yaw), Math.cos(bearing - state.yaw));

  let safeSpeed = 42;
  for (let distance = 0; distance < 130; distance += 5) {
    const curvature = Math.abs(roadCurvature(state.z + distance));
    const cornerSpeed = Math.sqrt(6 / Math.max(curvature, 0.001));
    safeSpeed = Math.min(safeSpeed, Math.sqrt(cornerSpeed ** 2 + 2 * 5 * Math.max(0, distance - 6)));
  }

  return {
    steer: Math.max(-1, Math.min(1, error * 2.6 - state.yawRate * 0.12)),
    throttle: Math.max(0, Math.min(1, (safeSpeed - speed) * 0.4)),
    brake: Math.max(0, Math.min(1, (speed - safeSpeed - 0.8) * 0.25)),
    handbrake: 0,
  };
};
