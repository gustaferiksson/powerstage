import { Group, Mesh, MeshStandardMaterial, type Object3D, Vector3 } from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { MeshoptDecoder } from 'three/addons/libs/meshopt_decoder.module.js';
import carUrl from './assets/yaris-rally1.glb' with { type: 'file' };
import { WHEEL_RADIUS } from './physics';

const HUB_HEIGHT = 0.16;
const WHEELBASE_CENTRE = 0.29;

export type CarWheel = { steer: Group; spin: Group };

export const createCar = async () => {
  const model = await new GLTFLoader().setMeshoptDecoder(MeshoptDecoder).loadAsync(carUrl);
  const root = new Group();
  const body = new Group();
  root.add(body);
  body.add(model.scene);
  model.scene.position.set(0, WHEEL_RADIUS - HUB_HEIGHT, -WHEELBASE_CENTRE);
  root.updateMatrixWorld(true);

  const hubs: Object3D[] = [];
  model.scene.traverse((node) => {
    if (node.name.startsWith('wheel_lfchild')) hubs.push(node);
    if (!(node instanceof Mesh)) return;
    node.receiveShadow = true;
    node.castShadow = !node.material.transparent;
  });

  const mountWheel = (isLeft: boolean, isFront: boolean): CarWheel => {
    const hub = hubs.find((node) => {
      const { x, z } = node.getWorldPosition(new Vector3());
      return x > 0 === isLeft && z > 0 === isFront;
    });
    if (!hub) throw new Error('Car model is missing a wheel');
    const steer = new Group();
    const spin = new Group();
    hub.getWorldPosition(steer.position);
    steer.add(spin);
    root.add(steer);
    steer.updateMatrixWorld(true);
    spin.attach(hub);
    return { steer, spin };
  };
  const wheels = { fl: mountWheel(true, true), fr: mountWheel(false, true), rl: mountWheel(true, false), rr: mountWheel(false, false) };

  const lamps = model.scene.getObjectsByProperty('isMesh', true).find((node) => node instanceof Mesh && node.material.name === 'yaris_rally1_23_external');
  if (!(lamps instanceof Mesh) || !(lamps.material instanceof MeshStandardMaterial)) throw new Error('Car model is missing its tail lights');
  const brakeLight = lamps.material;
  brakeLight.emissive.set(0xff1408);
  brakeLight.emissiveMap = brakeLight.map;

  return { root, body, wheels, brakeLight };
};
