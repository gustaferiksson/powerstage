import { createFittings } from './car/fittings';
import { createLamps } from './car/lamps';
import { paintLivery } from './car/livery';
import { createGlass, createShell } from './car/shell';
import { createWheels } from './car/wheels';
import { createMaterial } from './engine/material';
import { Color, Vector3 } from './engine/math';
import { Group, Mesh } from './engine/scene';
import { WHEEL_RADIUS } from './physics';

const HUB_HEIGHT = 0.16;
const WHEELBASE_CENTRE = 0.29;
const FRONT_AXLE = 1.563;
const REAR_AXLE = -0.982;
const HALF_TRACK = 0.79;

export const CHASSIS_OFFSET = new Vector3(0, WHEEL_RADIUS - HUB_HEIGHT, -WHEELBASE_CENTRE);

export type CarWheel = { steer: Group; spin: Group };

export const createCar = () => {
  const cutaway = { seenFromInside: 0 };
  const paint = createMaterial({
    map: paintLivery(),
    roughness: 0.42,
    clearcoat: 0.6,
    clearcoatRoughness: 0.1,
    alphaTest: 0.5,
    hasAlphaToCoverage: true,
    isDoubleSided: true,
    hooks: {
      uniforms: cutaway,
      declarations: 'uniform float seenFromInside;',
      tint: 'if ( ! gl_FrontFacing ) { if ( seenFromInside > 0.5 ) discard; diffuseColor.rgb = vec3( 0.006 ); }',
    },
  });
  const glass = createMaterial({ color: new Color(0x07090b), opacity: 0.62, roughness: 0.1, clearcoat: 1, clearcoatRoughness: 0, isTransparent: true, writesDepth: false });

  const lamps = createLamps();
  const shell = new Mesh(createShell(), paint);
  shell.castShadow = true;
  const windows = new Mesh(createGlass(), glass);
  const fittings = createFittings();
  const [, cabin, cage] = fittings;
  const shellParts = [shell, windows, ...lamps.meshes, ...fittings];
  for (const mesh of shellParts) mesh.receiveShadow = true;

  const root = new Group();
  const body = new Group();
  const chassis = new Group();
  chassis.position.copy(CHASSIS_OFFSET);
  chassis.add(...shellParts);
  body.add(chassis);
  root.add(body);

  const buildWheel = createWheels();
  const mountWheel = (side: 1 | -1, axle: number): CarWheel => {
    const steer = new Group();
    const spin = new Group();
    const { spinning, fixed } = buildWheel(side);
    steer.position.set(side * HALF_TRACK, WHEEL_RADIUS, axle - WHEELBASE_CENTRE);
    spin.add(...spinning);
    steer.add(spin, ...fixed);
    root.add(steer);
    return { steer, spin };
  };
  const wheels = {
    fl: mountWheel(1, FRONT_AXLE),
    fr: mountWheel(-1, FRONT_AXLE),
    rl: mountWheel(1, REAR_AXLE),
    rr: mountWheel(-1, REAR_AXLE),
  };

  const showInside = (isInside: boolean) => {
    cutaway.seenFromInside = Number(isInside);
    for (const mesh of [windows, cabin, cage]) mesh.visible = !isInside;
  };

  return { root, body, chassis, wheels, brakeLight: lamps.brakeLight, showInside };
};
