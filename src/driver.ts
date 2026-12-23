import { type Controls, GRAVITY, type VehicleState } from './physics';
import type { Road } from './road';

export const driveAlongRoad = (road: Road, state: VehicleState): Controls => {
  const speed = Math.max(0, state.forwardSpeed);
  const { row } = road.locate(state.x, state.z);
  const targetArc = row.arc + 5.5 + speed * 0.38;
  const target = road.place(targetArc, road.lineAt(targetArc));
  const bearing = Math.atan2(target.x - state.x, target.z - state.z);
  const error = Math.atan2(Math.sin(bearing - state.yaw), Math.cos(bearing - state.yaw));

  let safeSpeed = 42;
  for (let distance = 0; distance < 130; distance += 5) {
    const [before, here, after, landing, exit] = [-5, 0, 5, 20, 35].map((offset) => road.at(road.zAtArc(row.arc + distance + offset)));
    const arc = row.arc + distance;
    const weave = (road.lineAt(arc + 5) - 2 * road.lineAt(arc) + road.lineAt(arc - 5)) / 25;
    const curvature = Math.abs(here.curvature + weave);
    const brow = Math.max(0, 2 * here.elevation - before.elevation - after.elevation) / 25;
    const turning = Math.min(1, Math.max(curvature, Math.abs(landing.curvature), Math.abs(exit.curvature)) / 0.01);
    const cornerSpeed = Math.sqrt(6 / Math.max(curvature + (8 / GRAVITY) * brow * turning, 0.001));
    safeSpeed = Math.min(safeSpeed, Math.sqrt(cornerSpeed ** 2 + 2 * 5 * Math.max(0, distance - 6)));
  }

  const steer = state.isAirborne ? 0 : Math.max(-1, Math.min(1, error * 2.6 - state.yawRate * 0.12));
  return {
    steer,
    throttle: Math.max(0, Math.min(1, (safeSpeed - speed) * 0.4)),
    brake: Math.max(0, Math.min(1, (speed - safeSpeed - 0.8) * 0.25)),
    handbrake: 0,
  };
};
