import type { VehicleState } from './physics';
import type { Road } from './road';

const FIELDS = ['x', 'y', 'z', 'yaw', 'pitch', 'roll', 'steerAngle'] as const;
export type Pose = Pick<VehicleState, (typeof FIELDS)[number]>;

const RATE = 12;
const STEPS_PER_UNIT = 250;

const blendPoses = (from: Pose, to: Pose, share: number): Pose => {
  const blend = (field: keyof Pose) => from[field] + (to[field] - from[field]) * share;
  const turn = Math.atan2(Math.sin(to.yaw - from.yaw), Math.cos(to.yaw - from.yaw));
  return {
    x: blend('x'),
    y: blend('y'),
    z: blend('z'),
    yaw: from.yaw + turn * share,
    pitch: blend('pitch'),
    roll: blend('roll'),
    steerAngle: blend('steerAngle'),
  };
};

export const createRecorder = (start: Pose) => {
  const first = blendPoses(start, start, 0);
  const trail = [first];
  let last = { time: 0, pose: first };

  const record = (time: number, state: Pose) => {
    const pose = blendPoses(state, state, 0);
    for (let due = trail.length / RATE; due <= time; due = trail.length / RATE) {
      trail.push(blendPoses(last.pose, pose, (due - last.time) / (time - last.time)));
    }
    last = { time, pose };
  };

  return { trail, record };
};

export const encodeTrail = (trail: Pose[]) => {
  const rows = trail.map((pose) => FIELDS.map((field) => Math.round(pose[field] * STEPS_PER_UNIT)));
  return rows.flatMap((row, index) => row.map((value, column) => value - (rows[index - 1]?.[column] ?? 0))).join();
};

export const decodeTrail = (stored: string, seconds: number) => {
  const steps = stored.split(',').map(Number);
  const isWhole = steps.every(Number.isSafeInteger) && steps.length % FIELDS.length === 0;
  if (!isWhole || Math.abs(steps.length / FIELDS.length - seconds * RATE) > 2) return [];

  const sums = FIELDS.map(() => 0);
  const trail: Pose[] = [];
  for (let start = 0; start < steps.length; start += FIELDS.length) {
    sums.forEach((sum, column) => {
      sums[column] = sum + steps[start + column];
    });
    const [x, y, z, yaw, pitch, roll, steerAngle] = sums.map((sum) => sum / STEPS_PER_UNIT);
    trail.push({ x, y, z, yaw, pitch, roll, steerAngle });
  }
  return trail;
};

export const createGhost = (trail: Pose[], road: Road) => {
  const arcs: number[] = [];
  const rolled: number[] = [];
  trail.forEach(({ x, z }, index) => {
    const before = trail[index - 1] ?? trail[0];
    arcs.push(Math.max(arcs[index - 1] ?? -Infinity, road.locate(x, z).row.arc));
    rolled.push((rolled[index - 1] ?? 0) + Math.hypot(x - before.x, z - before.z));
  });

  const poseAt = (time: number) => {
    const index = Math.floor(time * RATE);
    const next = trail[index + 1];
    if (!next) return null;
    const share = time * RATE - index;
    return { ...blendPoses(trail[index], next, share), rolled: rolled[index] + (rolled[index + 1] - rolled[index]) * share };
  };

  const timeAtArc = (arc: number) => {
    const index = arcs.findIndex((passed) => passed >= arc);
    if (index < 0) return (arcs.length - 1) / RATE;
    if (index === 0) return 0;
    return (index - 1 + (arc - arcs[index - 1]) / (arcs[index] - arcs[index - 1])) / RATE;
  };

  return { poseAt, timeAtArc };
};

export type Ghost = ReturnType<typeof createGhost>;
