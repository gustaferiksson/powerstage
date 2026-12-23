import { RAIL_GAP, type Road, smoothstep } from './road';
import type { StageDefinition } from './stages';
import type { TreeCollider } from './trees';

export const WHEEL_RADIUS = 0.325;
export const GRAVITY = 9.81;
const MASS = 1360;
const YAW_INERTIA = 1500;
const PITCH_INERTIA = 1900;
const ROLL_INERTIA = 620;
const CENTRE_OF_MASS = 0.42;
const SPRING = 46000;
const DAMPER = 5200;
const STATIC_COMPRESSION = (MASS * GRAVITY) / 4 / SPRING;
const DROOP = 0.13;
const PEAK_POWER = 330000;
const PEAK_DRIVE = 12500;
const BRAKE_FORCE = 21000;
const BRAKING_BITE = 0.35;
const CORNERING_GRIP = { front: 0.14, rear: 0.12 };
const POWER_SLIDE = 0.35;
const TURNING_RESERVE = 0.35;
const LEAST_TRACTION = 0.35;
const FRONT_AXLE = 1.315;
const GRIPPING_SLIP = 1.5;
const BRAKE_SLIDE_ANGLE = 0.2;
const BRAKE_SLIDE_BUILD = 1;
const BRAKE_SLIDE_RELEASE = 6;
const BANK_FIRMNESS = 0.4;
const CRASH_FRICTION = 0.7;
const BANK_WIDTH = 2.6;
const HARMLESS_TOUCH = 1;
const FLANK = 0.9;
const RAIL = { spring: 80000, damping: 60000, friction: 0.05, thud: 0.6 };
const STEP = 1 / 240;
const GEAR_TOP_SPEEDS = [15, 24, 34, 44, 57];
const IDLE_RPM = 2200;
const MAX_RPM = 8400;
const CAR_RADIUS = 0.95;
const HANDBRAKE_KICK = 3;
const HANDBRAKE_PULL = 6;
const HANDBRAKE_RELEASE = 8;
const DRIFT_ANGLE = 0.6;
const DRIFT_PULL = 6;
const DRIFT_STEER = 2.2;
const DRIFT_SCRUB = 0.3;
const AIR_DAMPING = 2.5;

const LAYOUT = [
  { id: 'fl', left: 0.8, forward: 1.315, isFront: true },
  { id: 'fr', left: -0.8, forward: 1.315, isFront: true },
  { id: 'rl', left: 0.8, forward: -1.315, isFront: false },
  { id: 'rr', left: -0.8, forward: -1.315, isFront: false },
] as const;

export type Controls = { throttle: number; brake: number; steer: number; handbrake: number };

export const createVehicle = (road: Road, { grip: surface, steering, handbrake, sides }: Pick<StageDefinition, 'grip' | 'steering' | 'handbrake' | 'sides'>) => {
  const wheels = LAYOUT.map((layout) => ({
    ...layout,
    ground: 0,
    compression: STATIC_COMPRESSION,
    load: 0,
    spin: 0,
    slip: 0,
    x: 0,
    z: 0,
  }));
  const state = {
    x: 0, y: 0, z: 0, yaw: 0, pitch: 0, roll: 0,
    velocityX: 0, velocityY: 0, velocityZ: 0,
    yawRate: 0, pitchRate: 0, rollRate: 0,
    steerAngle: 0, forwardSpeed: 0, lateralSpeed: 0,
    gear: 1, rpm: IDLE_RPM, shiftTimer: 0, throttle: 0,
    offset: 0, impact: 0, handbrake: 0, brakeSlide: 0, isAirborne: false, restCompression: STATIC_COMPRESSION,
    wheels,
  };
  let leftover = 0;

  const placeOnRoad = (z: number) => {
    const row = road.at(z);
    Object.assign(state, {
      x: row.x, z, y: road.heightAt(row.x, z, BANK_FIRMNESS) + 0.05, yaw: row.heading, pitch: 0, roll: 0,
      velocityX: 0, velocityY: 0, velocityZ: 0, yawRate: 0, pitchRate: 0, rollRate: 0,
      steerAngle: 0, forwardSpeed: 0, lateralSpeed: 0, gear: 1, impact: 0, handbrake: 0, brakeSlide: 0,
    });
  };

  const integrate = (controls: Controls, halfWidth: number) => {
    const sin = Math.sin(state.yaw);
    const cos = Math.cos(state.yaw);
    const forward = state.velocityX * sin + state.velocityZ * cos;
    const lateral = state.velocityX * cos - state.velocityZ * sin;
    const speed = Math.hypot(forward, lateral);
    state.forwardSpeed = forward;
    state.lateralSpeed = lateral;

    const slipAngle = speed > 3 && forward > 0 ? Math.atan2(lateral, forward) : 0;
    const lockup = controls.handbrake * handbrake.strength * Math.max(0, 1 - Math.abs(slipAngle) / handbrake.widest);
    state.handbrake += Math.max(-HANDBRAKE_RELEASE * STEP, Math.min(HANDBRAKE_PULL * STEP, lockup - state.handbrake));
    const steerLimit = 0.54 / (1 + (speed / 23) ** 2) + 0.08;
    const isGripping = surface.keepsTraction && state.handbrake < 0.05;
    const wantedSteer = Math.max(-0.62, Math.min(0.62, controls.steer * steerLimit * steering.lock + slipAngle * (0.72 - 0.42 * state.handbrake)));
    const frontPath = Math.atan2(lateral + state.yawRate * FRONT_AXLE, Math.abs(forward) + 0.9);
    const steerRoom = isGripping && forward > 0 ? GRIPPING_SLIP / surface.frontBite : Number.POSITIVE_INFINITY;
    const targetSteer = Math.max(frontPath - steerRoom, Math.min(frontPath + steerRoom, wantedSteer));
    const steerChange = targetSteer - state.steerAngle;
    const steerStep = steering.rate * (steerChange * state.yawRate < 0 ? steering.recovery : 1) * STEP;
    state.steerAngle += Math.max(-steerStep, Math.min(steerStep, steerChange));

    const isReversing = controls.brake > 0.1 && forward < 1.5;
    const available = Math.min(PEAK_DRIVE, PEAK_POWER / Math.max(Math.abs(forward), 5));
    const isShifting = state.shiftTimer > 0;
    const engineForce = isShifting ? 0 : controls.throttle * available;
    const drive = isReversing && controls.throttle < 0.1 ? -controls.brake * 5000 * Math.max(0, 1 + forward / 9) : engineForce;
    const braking = isReversing ? 0 : controls.brake * BRAKE_FORCE;

    const isCountering = controls.steer * state.yawRate < 0;
    const loosened = isCountering ? 0 : surface.brakeSlide * controls.brake * Math.abs(controls.steer) * Math.max(0, 1 - Math.abs(slipAngle) / BRAKE_SLIDE_ANGLE);
    state.brakeSlide += Math.max(-BRAKE_SLIDE_RELEASE * STEP, Math.min(BRAKE_SLIDE_BUILD * STEP, loosened - state.brakeSlide));
    const planted = smoothstep(0.3, 0.08, Math.abs(slipAngle));

    let totalForward = 0;
    let totalLeft = 0;
    let totalUp = 0;
    let yawTorque = 0;
    let pitchTorque = 0;
    let rollTorque = 0;
    let contacts = 0;

    for (const wheel of wheels) {
      wheel.x = state.x + sin * wheel.forward + cos * wheel.left;
      wheel.z = state.z + cos * wheel.forward - sin * wheel.left;
      wheel.ground = road.heightAt(wheel.x, wheel.z, BANK_FIRMNESS);
      const mount = state.y + wheel.left * state.roll - wheel.forward * state.pitch;
      const compression = Math.max(-DROOP, Math.min(0.3, STATIC_COMPRESSION + wheel.ground - mount));
      const compressionRate = (compression - wheel.compression) / STEP;
      wheel.compression = compression;
      const bumpStop = Math.max(0, compression - 0.17) * 160000;
      const load = compression <= 0 ? 0 : Math.max(0, Math.min(26000, compression * SPRING + compressionRate * DAMPER + bumpStop));
      wheel.load = load;
      totalUp += load;
      pitchTorque -= load * wheel.forward;
      rollTorque += load * wheel.left;

      const angle = wheel.isFront ? state.steerAngle : 0;
      const wheelCos = Math.cos(angle);
      const wheelSin = Math.sin(angle);
      const localForward = forward - state.yawRate * wheel.left;
      const localLeft = lateral + state.yawRate * wheel.forward;
      const rolling = localForward * wheelCos + localLeft * wheelSin;
      const sliding = localLeft * wheelCos - localForward * wheelSin;
      const locked = wheel.isFront ? 0 : state.handbrake;
      const demand = drive * (wheel.isFront ? 0.23 : 0.27) - Math.sign(rolling) * Math.min(1, Math.abs(rolling)) * braking * (wheel.isFront ? 0.3 : 0.2);

      const spinTarget = (rolling / WHEEL_RADIUS) * (1 - locked);
      const excess = load > 0 ? Math.max(0, Math.abs(demand) / (load * surface.road) - 0.8) : controls.throttle * 1.5;
      const wheelspin = isGripping ? 0 : Math.sign(demand) * Math.min(26, excess * 16) * (1 - locked);
      wheel.spin += (spinTarget + wheelspin) * STEP;

      if (load <= 0) {
        wheel.slip = 0;
        continue;
      }
      contacts++;

      const away = Math.abs(state.offset);
      const surefooted = (wheel.isFront ? 1 : surface.rearGrip - state.brakeSlide) * (1 + planted * (wheel.isFront ? CORNERING_GRIP.front : CORNERING_GRIP.rear * (1 - POWER_SLIDE * controls.throttle)));
      const grip = surefooted * (away > halfWidth + 0.8 ? surface.loose : surface.road) * load * (isReversing ? 1 : 1 + BRAKING_BITE * controls.brake);
      const slip = Math.atan2(sliding, Math.abs(rolling) + 0.9);
      const cornering = -grip * Math.sin(1.42 * Math.atan((wheel.isFront ? surface.frontBite : surface.rearBite) * slip));
      const spare = Math.max(grip * LEAST_TRACTION, Math.sqrt(Math.max(0, grip ** 2 - cornering ** 2)));
      const brakeLimit = wheel.isFront && braking > 0 ? grip * (1 - TURNING_RESERVE * Math.abs(controls.steer)) : Number.POSITIVE_INFINITY;
      const strongest = isGripping ? spare : brakeLimit;
      const skid = (grip * locked) / (Math.hypot(rolling, sliding) + 0.4);
      const wanted = {
        along: Math.max(-strongest, Math.min(strongest, demand)) * (1 - locked) - rolling * skid * 0.55,
        across: cornering * (1 - locked) - sliding * skid * 0.45,
      };
      const size = Math.hypot(wanted.along, wanted.across);
      const scale = size > grip ? grip / size : 1;
      const along = wanted.along * scale;
      const across = wanted.across * scale;
      wheel.slip = Math.min(1, Math.abs(sliding) / 7 + Math.abs(wheelspin) / 26 + locked * Math.min(1, speed / 10));

      const bodyForward = along * wheelCos - across * wheelSin;
      const bodyLeft = along * wheelSin + across * wheelCos;
      totalForward += bodyForward;
      totalLeft += bodyLeft;
      yawTorque += wheel.forward * bodyLeft - wheel.left * bodyForward;
    }

    const traction = contacts / 4;
    const [frontLeft, frontRight, rearLeft, rearRight] = wheels;
    const slopeForward = (frontLeft.ground + frontRight.ground - rearLeft.ground - rearRight.ground) / 2 / 2.63;
    const slopeLeft = (frontLeft.ground + rearLeft.ground - frontRight.ground - rearRight.ground) / 2 / 1.6;
    totalForward -= MASS * GRAVITY * slopeForward * traction + 0.95 * forward * Math.abs(forward) + 160 * Math.max(-1, Math.min(1, forward));
    totalLeft -= MASS * GRAVITY * slopeLeft * traction * 0.8;
    pitchTorque -= totalForward * CENTRE_OF_MASS * 0.55;
    rollTorque += totalLeft * CENTRE_OF_MASS * 0.75;

    for (const end of [1.7, -1.8]) {
      const x = state.x + sin * end;
      const z = state.z + cos * end;
      const { row, offset } = road.locate(x, z);
      const side = Math.sign(offset);
      const endX = state.velocityX + state.yawRate * cos * end;
      const endZ = state.velocityZ - state.yawRate * sin * end;

      const beyondRail = Math.abs(offset) - row.halfWidth - RAIL_GAP;
      if (Math.abs(beyondRail) < FLANK && road.isRailed(row.arc, side)) {
        const face = side * (beyondRail < 0 ? 1 : -1);
        const closing = Math.max(0, (endX * row.cos - endZ * row.sin) * face);
        const press = (FLANK - Math.abs(beyondRail)) * RAIL.spring + closing * RAIL.damping;
        const rub = press * RAIL.friction * Math.max(-1, Math.min(1, endX * row.sin + endZ * row.cos));
        const railX = -face * press * row.cos - rub * row.sin;
        const railZ = face * press * row.sin - rub * row.cos;
        totalForward += railX * sin + railZ * cos;
        totalLeft += railX * cos - railZ * sin;
        yawTorque -= face * press * Math.cos(state.yaw - row.heading) * end * 0.5;
        state.impact = Math.max(state.impact, (closing - HARMLESS_TOUCH) * RAIL.thud);
      }

      const depth = Math.abs(offset) - (row.halfWidth - 0.75);
      if (depth <= 0 || contacts === 0) continue;
      const outward = Math.max(0, (endX * row.cos - endZ * row.sin) * side);
      const along = endX * row.sin + endZ * row.cos;
      const height = side > 0 ? row.leftBank : row.rightBank;
      const bank = height * Math.min(1, depth / 0.4) * (1 - smoothstep(BANK_WIDTH - 1, BANK_WIDTH, depth));
      const push = bank * (sides.hold + outward * sides.stopping);
      const scrape = push * sides.friction * Math.max(-1, Math.min(1, along));
      const plough = bank * sides.plough + Math.min(1, depth) * sides.drag;
      const forceX = -side * push * row.cos - scrape * row.sin - state.velocityX * plough;
      const forceZ = side * push * row.sin - scrape * row.cos - state.velocityZ * plough;
      totalForward += forceX * sin + forceZ * cos;
      totalLeft += forceX * cos - forceZ * sin;
      yawTorque -= side * push * Math.cos(state.yaw - row.heading) * end * 0.5;
      if (depth < BANK_WIDTH) state.impact = Math.max(state.impact, (outward - HARMLESS_TOUCH) * sides.thud * height);
    }

    const kick = state.handbrake * controls.steer * HANDBRAKE_KICK * Math.min(1, speed / 12);
    const overshoot = slipAngle * state.yawRate < 0 ? Math.max(0, Math.abs(slipAngle) - DRIFT_ANGLE) : 0;
    const drift = speed > 4 ? Math.min(1, Math.max(0, Math.abs(slipAngle) - 0.12) / 0.4) * traction * surface.slide : 0;
    const pull = -Math.sign(slipAngle) * drift * DRIFT_PULL * MASS;
    const scrub = drift * DRIFT_SCRUB * (1 - controls.throttle) * MASS;
    totalForward -= (pull * lateral + scrub * forward) / Math.max(speed, 1);
    totalLeft += (pull * forward - scrub * lateral) / Math.max(speed, 1);
    yawTorque += (kick + controls.steer * drift * DRIFT_STEER - state.yawRate * Math.min(12, overshoot * 24)) * YAW_INERTIA * traction;

    state.velocityX += ((totalForward * sin + totalLeft * cos) / MASS) * STEP;
    state.velocityZ += ((totalForward * cos - totalLeft * sin) / MASS) * STEP;
    state.velocityY += (totalUp / MASS - GRAVITY) * STEP;
    state.yawRate += (yawTorque / YAW_INERTIA) * STEP;
    state.yawRate *= 1 - 0.9 * STEP;
    state.pitchRate += (pitchTorque / PITCH_INERTIA) * STEP;
    state.rollRate += (rollTorque / ROLL_INERTIA) * STEP;
    const tumbleDamping = 1.2 + (contacts === 0 ? AIR_DAMPING : 0);
    state.pitchRate *= 1 - tumbleDamping * STEP;
    state.rollRate *= 1 - tumbleDamping * STEP;

    state.x += state.velocityX * STEP;
    state.y += state.velocityY * STEP;
    state.z += state.velocityZ * STEP;
    state.yaw += state.yawRate * STEP;
    state.pitch = Math.max(-0.6, Math.min(0.6, state.pitch + state.pitchRate * STEP));
    state.roll = Math.max(-0.6, Math.min(0.6, state.roll + state.rollRate * STEP));

    const floor = (frontLeft.ground + frontRight.ground + rearLeft.ground + rearRight.ground) / 4 - 0.12;
    if (state.y < floor) {
      state.y = floor;
      state.velocityY = Math.max(0, state.velocityY);
    }
    if (state.isAirborne && contacts > 0) state.impact = Math.max(state.impact, slopeForward * forward - state.velocityY);
    state.isAirborne = contacts === 0;
  };

  const collide = (trees: TreeCollider[]) => {
    for (const tree of trees) {
      for (const end of [1.15, -1.15]) {
        const x = state.x + Math.sin(state.yaw) * end;
        const z = state.z + Math.cos(state.yaw) * end;
        const deltaX = x - tree.x;
        const deltaZ = z - tree.z;
        const distance = Math.hypot(deltaX, deltaZ);
        const overlap = CAR_RADIUS + tree.radius - distance;
        if (overlap <= 0 || distance === 0) continue;
        const normalX = deltaX / distance;
        const normalZ = deltaZ / distance;
        state.x += normalX * overlap;
        state.z += normalZ * overlap;
        const closing = state.velocityX * normalX + state.velocityZ * normalZ;
        if (closing >= 0) continue;
        const kept = Math.max(0, Math.min(0.8, 1 + (CRASH_FRICTION * closing) / Math.hypot(state.velocityX, state.velocityZ)));
        state.velocityX = (state.velocityX - normalX * closing * 1.25) * kept;
        state.velocityZ = (state.velocityZ - normalZ * closing * 1.25) * kept;
        const lever = end * (Math.cos(state.yaw) * normalX - Math.sin(state.yaw) * normalZ);
        state.yawRate -= closing * lever * 0.22;
        state.impact = Math.max(state.impact, -closing);
      }
    }
  };

  const updateGearbox = (delta: number, throttle: number) => {
    const speed = Math.abs(state.forwardSpeed);
    state.shiftTimer = Math.max(0, state.shiftTimer - delta);
    const spinning = wheels.reduce((sum, wheel) => sum + wheel.slip, 0) / 4;
    const ratio = Math.min(1.02, speed / GEAR_TOP_SPEEDS[state.gear - 1] + spinning * throttle * 0.22);
    const isTooFast = ratio > 0.97 && state.gear < GEAR_TOP_SPEEDS.length;
    const isTooSlow = state.gear > 1 && speed < GEAR_TOP_SPEEDS[state.gear - 2] * 0.72;
    if (state.shiftTimer === 0 && (isTooFast || isTooSlow)) {
      state.gear += isTooFast ? 1 : -1;
      state.shiftTimer = 0.07;
    }
    const target = Math.max(IDLE_RPM + throttle * 1500, ratio * MAX_RPM);
    state.rpm += (target - state.rpm) * Math.min(1, delta * 16);
    state.throttle = throttle;
  };

  const update = (delta: number, controls: Controls, trees: TreeCollider[]) => {
    state.impact = 0;
    leftover = Math.min(0.1, leftover + delta);
    while (leftover >= STEP) {
      const { row, offset } = road.locate(state.x, state.z);
      state.offset = offset;
      integrate(controls, row.halfWidth);
      leftover -= STEP;
    }
    collide(trees);
    updateGearbox(delta, controls.throttle);
  };

  placeOnRoad(20);
  return { state, update, placeOnRoad };
};

export type Vehicle = ReturnType<typeof createVehicle>;
export type VehicleState = Vehicle['state'];
