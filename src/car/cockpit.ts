import { createPlane } from '../engine/geometry';
import { createMaterial, type StandardMaterial } from '../engine/material';
import { Color, Vector3 } from '../engine/math';
import { Group, Mesh } from '../engine/scene';
import type { createCar } from '../car';
import type { VehicleState } from '../physics';
import { createDisplay } from './cockpit-display';
import { buildButtons, buildCage, buildGlove, buildLever, buildLeverMounts, buildRim, buildRimMark, buildSleeve, buildSpokes, buildTrim, DRIVER_X, RIM_RADIUS, WRIST } from './cockpit-parts';

const WHEEL_CENTRE = new Vector3(DRIVER_X, 0.7, 0.64);
const WHEEL_TILT = 0.4;
const STEERING_RATIO = 4.5;
const GRIP_ANGLE = 0.5;
const GRIP_LIMIT = 0.5;
const FLAT_REACH = 0.122;
const HANDBRAKE = new Vector3(0.085, 0.36, 0.76);
const HANDBRAKE_GRIP = 0.38;
const SHIFTER = new Vector3(0.002, 0.36, 0.8);

const declarations = `
  float softSunlight() {
    float turn = fract( 52.9829189 * fract( dot( gl_FragCoord.xy, vec2( 0.06711056, 0.00583715 ) ) ) ) * 2.0 * PI;
    float lit = 0.0;
    for ( int tap = 0; tap < 10; tap ++ ) {
      float angle = float( tap ) * 2.399963 + turn;
      vec2 offset = vec2( cos( angle ), sin( angle ) ) * sqrt( ( float( tap ) + 0.5 ) / 10.0 ) * shadowTexel * 2.6;
      lit += texture( shadowMap, vShadowCoord + vec3( offset, shadowBias ) );
    }
    return lit / 10.0;
  }`;
const light = 'outgoingLight = ( directDiffuse + directSpecular ) * softSunlight() + ( indirectDiffuse + indirectSpecular ) * 0.75;';
const cabin = { isDoubleSided: true, hooks: { declarations, light } };

const createHand = (side: number, materials: { glove: StandardMaterial; sleeve: StandardMaterial }) => {
  const hand = new Group();
  const forearm = new Group();
  hand.rotation.order = 'YXZ';
  forearm.rotation.order = 'YXZ';
  hand.add(new Mesh(buildGlove(side), materials.glove));
  forearm.add(new Mesh(buildSleeve(), materials.sleeve));
  const elbow = new Vector3(DRIVER_X + side * 0.25, 0.52, 0.16);

  const place = (position: Vector3, rotation: { tilt: number; turn: number }) => {
    const { tilt, turn } = rotation;
    const wrist = new Vector3(side * WRIST.x, WRIST.y, WRIST.z).applyAxisAngle(new Vector3(0, 0, 1), turn).applyAxisAngle(new Vector3(1, 0, 0), tilt);
    const { x, y, z } = position;
    hand.position.set(x, y, z);
    hand.rotation.set(tilt, 0, turn);
    forearm.position.copy(wrist.add(position));
    const reach = forearm.position.clone().sub(elbow).normalize();
    forearm.rotation.set(-Math.asin(reach.y), Math.atan2(reach.x, reach.z), 0);
  };
  return { parts: [hand, forearm], place };
};

export const createCockpit = (car: ReturnType<typeof createCar>) => {
  const trim = createMaterial({ ...cabin, color: new Color(0x303237), roughness: 0.95 });
  const cage = createMaterial({ ...cabin, color: new Color(0x9ba0a6), roughness: 0.55 });
  const carbon = createMaterial({ ...cabin, color: new Color(0x4a4e55), roughness: 0.42 });
  const suede = createMaterial({ ...cabin, color: new Color(0x34363b), roughness: 1 });
  const metal = createMaterial({ ...cabin, color: new Color(0xb4b8bd), roughness: 0.35, metalness: 0.8 });
  const red = createMaterial({ ...cabin, color: new Color(0xc01217), roughness: 0.5 });
  const yellow = createMaterial({ ...cabin, color: new Color(0xe2b007), roughness: 0.6 });
  const glove = createMaterial({ ...cabin, color: new Color(0x54575c), roughness: 0.85 });
  const sleeve = createMaterial({ ...cabin, color: new Color(0x454952), roughness: 0.95 });
  const mirror = createMaterial({ color: new Color(0xd5dade), roughness: 0.04, metalness: 1 });

  const display = createDisplay();
  display.mesh.rotation.x = 0.42;
  display.mesh.position.set(DRIVER_X, 0.7305, 0.8145);

  const column = new Group();
  const wheel = new Group();
  column.position.copy(WHEEL_CENTRE);
  column.rotation.x = WHEEL_TILT;
  wheel.add(
    new Mesh(buildRim(), suede),
    new Mesh(buildSpokes(), carbon),
    new Mesh(buildRimMark(), yellow),
    new Mesh(buildButtons([[0.082, 0.01], [-0.082, 0.01], [0.032, -0.018]]), red),
    new Mesh(buildButtons([[0.108, 0.008], [-0.108, 0.008], [-0.032, -0.018], [0.032, 0.022]]), yellow),
  );
  column.add(wheel);

  const handbrake = new Group();
  handbrake.position.copy(HANDBRAKE);
  handbrake.add(new Mesh(buildLever({ height: 0.44, grip: 0.12 }), carbon));
  const shifter = new Group();
  shifter.position.copy(SHIFTER);
  shifter.add(new Mesh(buildLever({ height: 0.44, grip: 0.055 }), metal));

  const hands = [1, -1].map((side) => createHand(side, { glove, sleeve }));
  const mirrors = [1, -1].map((side) => {
    const glass = new Mesh(createPlane({ width: 0.075, height: 0.1 }).rotateY(Math.PI - side * 0.12), mirror);
    glass.position.set(side * 0.92, 0.862, 0.971);
    return glass;
  });

  const root = new Group();
  root.visible = false;
  root.add(
    new Mesh(buildTrim(), trim),
    new Mesh(buildCage(), cage),
    new Mesh(buildLeverMounts(), carbon),
    display.mesh,
    column,
    handbrake,
    shifter,
    ...mirrors,
    ...hands.flatMap(({ parts }) => parts),
  );
  car.chassis.add(root);

  const pose = { clock: 0, pull: 0, gear: 1, shift: 0 };

  const setVisible = (isVisible: boolean) => {
    root.visible = isVisible;
    car.showInside(isVisible);
  };

  const update = (options: { state: VehicleState; delta: number; handbrake: number }) => {
    const { state, delta } = options;
    pose.clock += delta;
    pose.pull += (options.handbrake - pose.pull) * (1 - Math.exp(-delta * 16));
    if (state.gear !== pose.gear) pose.shift = Math.sign(pose.gear - state.gear);
    pose.gear = state.gear;
    pose.shift *= Math.exp(-delta * 11);
    display.update(state, pose.clock);

    const turn = -state.steerAngle * STEERING_RATIO;
    wheel.rotation.z = turn;
    handbrake.rotation.x = -0.08 - pose.pull * 0.3;
    shifter.rotation.x = -0.05 + pose.shift * 0.16;

    const held = GRIP_LIMIT * Math.tanh(turn / GRIP_LIMIT);
    const lever = new Vector3(0, HANDBRAKE_GRIP, 0).applyAxisAngle(new Vector3(1, 0, 0), handbrake.rotation.x).add(HANDBRAKE);
    hands.forEach(({ place }, index) => {
      const side = index === 0 ? 1 : -1;
      const angle = held + side * GRIP_ANGLE;
      const onWheel = side > 0 ? angle : angle + Math.PI;
      const radius = Math.min(RIM_RADIUS, FLAT_REACH / Math.max(0.01, -Math.sin(onWheel - turn)));
      const onRim = new Vector3(Math.cos(onWheel) * radius, Math.sin(onWheel) * radius, 0).applyAxisAngle(new Vector3(1, 0, 0), WHEEL_TILT).add(WHEEL_CENTRE);
      if (side > 0) return place(onRim, { tilt: WHEEL_TILT, turn: angle });
      const reach = pose.pull * pose.pull * (3 - 2 * pose.pull);
      place(onRim.lerp(lever, reach), { tilt: WHEEL_TILT + (handbrake.rotation.x - WHEEL_TILT) * reach, turn: angle * (1 - reach) });
    });
  };

  return { setVisible, update };
};
