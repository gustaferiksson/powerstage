import type { createCar } from './car';
import { createMaterial, type ShaderHooks, type StandardMaterial } from './engine/material';
import type { Vector3 } from './engine/math';
import { Group, Mesh } from './engine/scene';
import type { Ghost } from './ghost';
import { WHEEL_RADIUS } from './physics';
import { smoothstep } from './road';

const OPACITY = 0.85;
const CLEAR_WITHIN = 4.5;
const SOLID_BEYOND = 10;
const MAX_BUMP = 0.07;
const MAX_DROOP = 0.11;

const GHOST_SHADER: ShaderHooks = {
  declarations: 'uniform float ghostOpacity;',
  tint: 'if ( diffuseColor.a < 0.5 ) discard;',
  light: `
    float brightness = dot( outgoingLight, vec3( 0.2126, 0.7152, 0.0722 ) );
    outgoingLight = mix( outgoingLight, vec3( 0.23, 0.49, 0.89 ) * ( 0.3 + 0.7 * min( brightness, 1.4 ) ), 0.75 );
    float rim = 1.0 - abs( dot( normal, view ) );
    diffuseColor.a = ghostOpacity * mix( 0.6, 1.0, rim );`,
};

export const createGhostCar = (car: ReturnType<typeof createCar>) => {
  const glow = { ghostOpacity: 0 };
  const layers = new Map<StandardMaterial, { mask: StandardMaterial; tinted: StandardMaterial }>();
  const copies = new Map<Group, Group>();

  const layersFor = (material: StandardMaterial) => {
    const known = layers.get(material);
    if (known) return known;
    const look = { ...material, isTransparent: true, hasAlphaToCoverage: false, alphaTest: 0 };
    const created = {
      mask: createMaterial({ ...look, writesDepth: true, hooks: { ...GHOST_SHADER, uniforms: { ghostOpacity: 0 } } }),
      tinted: createMaterial({ ...look, writesDepth: false, hooks: { ...GHOST_SHADER, uniforms: glow } }),
    };
    layers.set(material, created);
    return created;
  };

  const copyTree = (source: Group) => {
    const copy = new Group();
    copies.set(source, copy);
    copy.visible = source.visible;
    copy.position.copy(source.position);
    copy.rotation.set(source.rotation.x, source.rotation.y, source.rotation.z);
    if (source instanceof Mesh) {
      const { mask, tinted } = layersFor(source.material);
      const [maskMesh, tintedMesh] = [new Mesh(source.geometry, mask), new Mesh(source.geometry, tinted)];
      maskMesh.renderOrder = 3;
      tintedMesh.renderOrder = 4;
      copy.add(maskMesh, tintedMesh);
    }
    copy.add(...source.children.map(copyTree));
    return copy;
  };

  const root = copyTree(car.root);
  root.rotation.order = 'YXZ';
  root.visible = false;
  const find = (source: Group) => {
    const copy = copies.get(source);
    if (!copy) throw new Error('The ghost car is missing a part');
    return copy;
  };
  const body = find(car.body);
  const wheels = Object.values(car.wheels).map(({ steer, spin }) => ({ steer: find(steer), spin: find(spin) }));

  const update = (options: { pose: ReturnType<Ghost['poseAt']>; origin: Vector3; player: Vector3; camera: Vector3 }) => {
    const { pose, origin, player, camera } = options;
    root.visible = pose !== null;
    if (!pose) return;
    root.position.set(pose.x - origin.x, pose.y - origin.y, pose.z - origin.z);
    root.rotation.y = pose.yaw;
    body.rotation.set(pose.pitch, 0, pose.roll);

    const nearest = Math.min(root.position.distanceTo(player), root.position.distanceTo(camera));
    glow.ghostOpacity = OPACITY * smoothstep(CLEAR_WITHIN, SOLID_BEYOND, nearest);
    root.visible = glow.ghostOpacity > 0;

    for (const { steer, spin } of wheels) {
      const { x, z } = steer.position;
      steer.position.y = WHEEL_RADIUS + Math.min(Math.max(x * pose.roll - z * pose.pitch, -MAX_DROOP), MAX_BUMP);
      steer.rotation.y = z > 0 ? pose.steerAngle : 0;
      spin.rotation.x = (pose.rolled / WHEEL_RADIUS) % (Math.PI * 2);
    }
  };

  return { root, update };
};
