import type { Controls, VehicleState } from './physics';
import type { Road } from './road';

export const driveAlongRoad = (road: Road, state: VehicleState): Controls => {
  const speed = Math.max(0, state.forwardSpeed);
  const { row } = road.locate(state.x, state.z);
  const target = road.place(row.arc + 5.5 + speed * 0.38, 0);
  const bearing = Math.atan2(target.x - state.x, target.z - state.z);
  const error = Math.atan2(Math.sin(bearing - state.yaw), Math.cos(bearing - state.yaw));

  let safeSpeed = 42;
  for (let distance = 0; distance < 130; distance += 5) {
    const curvature = Math.abs(road.at(road.zAtArc(row.arc + distance)).curvature);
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
