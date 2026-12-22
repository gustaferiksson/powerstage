import { Color } from './engine/math';
import { Group } from './engine/scene';
import carUrl from './assets/yaris-rally1.glb' with { type: 'file' };
import { loadModel } from './load-model';
import { WHEEL_RADIUS } from './physics';

const HUB_HEIGHT = 0.16;
const WHEELBASE_CENTRE = 0.29;

export type CarWheel = { steer: Group; spin: Group };

export const createCar = async () => {
  const model = await loadModel(carUrl);
  const root = new Group();
  const body = new Group();
  root.add(body);
  for (const mesh of model.flatMap(({ meshes }) => meshes)) {
    mesh.receiveShadow = true;
    mesh.castShadow = !mesh.material.isTransparent;
  }

  const mountWheel = (name: string): CarWheel => {
    const hub = model.find(({ group }) => group.name === name);
    if (!hub) throw new Error('Car model is missing a wheel');
    const steer = new Group();
    const spin = new Group();
    const { x, y, z } = hub.group.position;
    steer.position.set(x, y + WHEEL_RADIUS - HUB_HEIGHT, z - WHEELBASE_CENTRE);
    spin.add(...hub.meshes);
    steer.add(spin);
    root.add(steer);
    return { steer, spin };
  };
  const wheels = { fl: mountWheel('wheel_fl'), fr: mountWheel('wheel_fr'), rl: mountWheel('wheel_rl'), rr: mountWheel('wheel_rr') };

  const shell = model.find(({ group }) => group.name === 'body');
  const brakeLight = shell?.meshes.find(({ material }) => material.name === 'yaris_rally1_23_external')?.material;
  if (!shell || !brakeLight) throw new Error('Car model is missing its tail lights');
  shell.group.position.set(0, WHEEL_RADIUS - HUB_HEIGHT, -WHEELBASE_CENTRE);
  body.add(shell.group);
  brakeLight.emissive = new Color(0xff1408);
  brakeLight.emissiveMap = brakeLight.map;

  return { root, body, wheels, brakeLight };
};
