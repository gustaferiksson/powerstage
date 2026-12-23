import { Color, Matrix4, Quaternion, Vector3 } from '../engine/math';
import { InstancedMesh } from '../engine/scene';
import { randomFrom, type TreeCollider } from '../trees';
import type { StageId } from '../stages';
import { type Clock, createPaintedMaterial, ellipsoid, type Point, sculpt, smoothUnion, taperedCapsule } from './sculpt';
import type { Site } from './shared';

const UP = new Vector3(0, 1, 0);

const leg = (point: Point, joints: [Point, Point, Point], radii: [number, number, number]) =>
  smoothUnion(taperedCapsule(point, joints[0], joints[1], [radii[0], radii[1]]), taperedCapsule(point, joints[1], joints[2], [radii[1], radii[2]]), 0.03);

const camelDistance = ([signedX, y, z]: Point) => {
  const point: Point = [Math.abs(signedX), y, z];
  const barrel = ellipsoid(point, [0, 1.38, -0.02], [0.33, 0.37, 0.82]);
  const hump = ellipsoid(point, [0, 1.8, -0.08], [0.2, 0.33, 0.36]);
  const body = smoothUnion(barrel, hump, 0.22);
  const lowNeck = taperedCapsule(point, [0, 1.38, 0.68], [0, 1.28, 1.12], [0.2, 0.135]);
  const highNeck = taperedCapsule(point, [0, 1.28, 1.12], [0, 1.95, 1.42], [0.135, 0.09]);
  const head = taperedCapsule(point, [0, 2.02, 1.42], [0, 1.92, 1.8], [0.115, 0.07]);
  const ear = taperedCapsule(point, [0.07, 2.1, 1.36], [0.12, 2.19, 1.31], [0.03, 0.022]);
  const neck = smoothUnion(smoothUnion(lowNeck, highNeck, 0.1), smoothUnion(head, ear, 0.03), 0.07);
  const front = leg(point, [[0.17, 1.2, 0.5], [0.17, 0.64, 0.55], [0.17, 0.08, 0.53]], [0.14, 0.072, 0.055]);
  const back = leg(point, [[0.18, 1.24, -0.55], [0.18, 0.7, -0.66], [0.18, 0.08, -0.6]], [0.19, 0.075, 0.055]);
  const feet = Math.min(ellipsoid(point, [0.17, 0.05, 0.56], [0.095, 0.07, 0.12]), ellipsoid(point, [0.18, 0.05, -0.57], [0.095, 0.07, 0.12]));
  const tail = taperedCapsule(point, [0, 1.45, -0.82], [0, 0.95, -0.95], [0.035, 0.03]);
  return smoothUnion(smoothUnion(smoothUnion(body, neck, 0.14), Math.min(front, back), 0.1), Math.min(feet, tail), 0.03);
};

const reindeerDistance = ([signedX, y, z]: Point) => {
  const point: Point = [Math.abs(signedX), y, z];
  const barrel = ellipsoid(point, [0, 0.94, 0], [0.21, 0.255, 0.58]);
  const shoulder = ellipsoid(point, [0, 1, 0.34], [0.17, 0.26, 0.24]);
  const neck = taperedCapsule(point, [0, 1.02, 0.45], [0, 1.32, 0.76], [0.165, 0.105]);
  const head = taperedCapsule(point, [0, 1.4, 0.8], [0, 1.27, 1.1], [0.088, 0.05]);
  const ear = taperedCapsule(point, [0.07, 1.46, 0.75], [0.17, 1.49, 0.7], [0.028, 0.02]);
  const front = leg(point, [[0.11, 0.82, 0.36], [0.11, 0.42, 0.38], [0.11, 0.04, 0.36]], [0.1, 0.045, 0.036]);
  const back = leg(point, [[0.12, 0.86, -0.4], [0.12, 0.46, -0.5], [0.12, 0.04, -0.44]], [0.14, 0.045, 0.036]);
  const beam = Math.min(
    taperedCapsule(point, [0.05, 1.47, 0.76], [0.2, 1.72, 0.54], [0.03, 0.028]),
    taperedCapsule(point, [0.2, 1.72, 0.54], [0.3, 2.02, 0.62], [0.028, 0.026]),
    taperedCapsule(point, [0.3, 2.02, 0.62], [0.24, 2.2, 0.8], [0.026, 0.022]),
  );
  const tines = Math.min(
    taperedCapsule(point, [0.07, 1.5, 0.73], [0.1, 1.62, 0.98], [0.027, 0.022]),
    taperedCapsule(point, [0.25, 1.86, 0.58], [0.3, 1.96, 0.38], [0.025, 0.021]),
    taperedCapsule(point, [0.29, 2.04, 0.65], [0.38, 2.2, 0.62], [0.025, 0.021]),
  );
  const body = smoothUnion(smoothUnion(barrel, shoulder, 0.12), smoothUnion(neck, smoothUnion(head, ear, 0.02), 0.06), 0.12);
  return smoothUnion(smoothUnion(body, Math.min(front, back), 0.07), Math.min(beam, tines), 0.015);
};

const cowDistance = ([signedX, y, z]: Point) => {
  const point: Point = [Math.abs(signedX), y, z];
  const barrel = ellipsoid(point, [0, 1, -0.05], [0.33, 0.37, 0.82]);
  const rump = ellipsoid(point, [0, 1.12, -0.58], [0.27, 0.27, 0.3]);
  const shoulder = ellipsoid(point, [0, 1.06, 0.48], [0.24, 0.35, 0.3]);
  const neck = taperedCapsule(point, [0, 1.12, 0.6], [0, 1.2, 1.02], [0.21, 0.14]);
  const head = taperedCapsule(point, [0, 1.24, 1.06], [0, 0.98, 1.4], [0.13, 0.085]);
  const ear = taperedCapsule(point, [0.1, 1.29, 1.02], [0.26, 1.25, 0.98], [0.035, 0.04]);
  const horn = taperedCapsule(point, [0.08, 1.35, 1.03], [0.19, 1.47, 1.07], [0.03, 0.017]);
  const front = leg(point, [[0.16, 0.85, 0.5], [0.16, 0.44, 0.53], [0.16, 0.06, 0.5]], [0.13, 0.066, 0.058]);
  const back = leg(point, [[0.17, 0.95, -0.62], [0.17, 0.5, -0.76], [0.17, 0.06, -0.7]], [0.18, 0.07, 0.058]);
  const udder = ellipsoid(point, [0, 0.66, -0.42], [0.15, 0.13, 0.19]);
  const tail = taperedCapsule(point, [0, 1.25, -0.88], [0, 0.55, -0.94], [0.026, 0.036]);
  const body = smoothUnion(smoothUnion(smoothUnion(barrel, rump, 0.12), shoulder, 0.14), smoothUnion(neck, smoothUnion(head, ear, 0.02), 0.08), 0.12);
  return Math.min(smoothUnion(smoothUnion(body, Math.min(front, back), 0.08), udder, 0.05), horn, tail);
};

const ANIMALS = {
  tarmac: {
    shape: { cell: 0.036, from: [-0.5, -0.08, -1.1], to: [0.5, 1.6, 1.6], distance: cowDistance },
    tint: `
        vec3 seed = vShape * vec3( 1.0, 3.1, 2.7 ) + vMood * 20.0;
        float spots = sin( seed.z + 1.7 * sin( seed.y * 1.3 ) ) + sin( seed.y * 1.1 + 2.1 * sin( seed.z * 0.8 + vMood.y * 6.0 ) );
        vec3 brown = mix( vec3( 0.2, 0.07, 0.03 ), vec3( 0.33, 0.17, 0.08 ), vMood.x );
        float pale = max( smoothstep( 0.35, 0.5, spots ), max( smoothstep( 0.6, 0.5, vShape.y ), smoothstep( 1.1, 1.16, vShape.z ) ) );
        vec3 coat = mix( brown, vec3( 0.6, 0.55, 0.47 ), pale );
        float udder = smoothstep( 0.68, 0.62, vShape.y ) * step( abs( vShape.z + 0.4 ), 0.2 ) * step( abs( vShape.x ), 0.13 );
        coat = mix( coat, vec3( 0.5, 0.27, 0.22 ), max( smoothstep( 1.4, 1.44, vShape.z ), udder ) );
        float bone = smoothstep( 1.37, 1.4, vShape.y ) * step( 0.9, vShape.z );
        float eye = smoothstep( 0.03, 0.02, length( vShape.yz - vec2( 1.24, 1.15 ) ) );
        diffuseColor.rgb = mix( mix( coat, vec3( 0.45, 0.4, 0.3 ), bone ), vec3( 0.012 ), max( eye, smoothstep( 0.1, 0.08, vShape.y ) ) );`,
  },
  sand: {
    shape: { cell: 0.042, from: [-0.5, -0.1, -1.15], to: [0.5, 2.35, 2.05], distance: camelDistance },
    tint: `
        vec3 fur = mix( vec3( 0.3, 0.17, 0.08 ), vec3( 0.47, 0.3, 0.16 ), vMood.x ) * ( 0.75 + 0.3 * smoothstep( 0.4, 1.7, vShape.y ) );
        fur *= mix( 1.0, 0.72, smoothstep( 1.25, 1.05, vShape.y ) * smoothstep( 0.6, 0.9, vShape.z ) );
        float rug = smoothstep( 0.42, 0.41, abs( vShape.z + 0.05 ) ) * smoothstep( 1.27, 1.28, vShape.y );
        float bands = fract( abs( vShape.z + 0.05 ) * 6.5 );
        vec3 cloth = mix( vec3( 0.3, 0.022, 0.026 ), vec3( 0.025, 0.05, 0.13 ), step( 0.5, vMood.y ) );
        cloth = mix( cloth, vec3( 0.55, 0.36, 0.12 ), smoothstep( 0.78, 0.8, bands ) * 0.85 );
        cloth = mix( cloth, vec3( 0.62, 0.56, 0.45 ), smoothstep( 0.4, 0.42, bands ) * smoothstep( 0.5, 0.48, bands ) );
        float eye = smoothstep( 0.03, 0.02, length( vShape.yz - vec2( 2.045, 1.53 ) ) );
        diffuseColor.rgb = mix( mix( fur, cloth, rug * step( 0.35, vMood.z ) ), vec3( 0.01 ), eye );`,
  },
  snow: {
    shape: { cell: 0.03, from: [-0.48, -0.08, -0.8], to: [0.48, 2.32, 1.24], distance: reindeerDistance },
    tint: `
        vec3 coat = mix( vec3( 0.13, 0.09, 0.065 ), vec3( 0.24, 0.19, 0.15 ), vMood.x );
        float pale = max( smoothstep( 0.35, 0.6, vShape.z ) * smoothstep( 1.36, 1.2, vShape.y ) * smoothstep( 0.7, 0.85, vShape.y ), smoothstep( - 0.5, - 0.57, vShape.z ) * step( 0.7, vShape.y ) );
        coat = mix( coat, vec3( 0.52, 0.48, 0.43 ), max( pale, smoothstep( 0.78, 0.68, vShape.y ) * 0.35 ) );
        float bone = smoothstep( 1.52, 1.56, vShape.y );
        float dark = max( max( smoothstep( 1.06, 1.1, vShape.z ), smoothstep( 0.08, 0.07, vShape.y ) ), smoothstep( 0.022, 0.014, length( vShape.yz - vec2( 1.42, 0.86 ) ) ) );
        diffuseColor.rgb = mix( mix( coat, vec3( 0.3, 0.21, 0.14 ), bone ), vec3( 0.012 ), dark );`,
  },
} satisfies Record<StageId, { shape: Parameters<typeof sculpt>[0]; tint: string }>;

export const createHerd = (stage: StageId, clock: Clock) => {
  const { shape, tint } = ANIMALS[stage];
  const geometry = sculpt(shape);
  const material = createPaintedMaterial({
    clock,
    roughness: 0.95,
    vertex: `
        float ahead = max( 0.0, position.z - 0.55 );
        transformed.y += ahead * 0.16 * sin( time * 0.9 + vMood.x * 6.283 );
        transformed.x += ahead * 0.3 * sin( time * 0.6 + vMood.y * 6.283 );`,
    tint,
  });

  const graze = (site: Site, colliders: TreeCollider[]) => {
    const random = randomFrom(site.index * 4337 + 19);
    const matrices: Matrix4[] = [];
    if (site.index < 2 || random() > 0.24) return new InstancedMesh(geometry, material, { matrices });
    const side = random() < 0.5 ? -1 : 1;
    const centre = { z: site.startZ + 8 + random() * 24, offset: side * (17 + random() * 12) };
    const facing = random() * Math.PI * 2;
    const count = 3 + Math.floor(random() * 4);
    for (let animal = 0; animal < count; animal++) {
      const z = centre.z + (animal - (count - 1) / 2) * 3.4 * Math.cos(facing) + (random() - 0.5) * 2.4;
      const offset = centre.offset + (animal - (count - 1) / 2) * 3.4 * Math.sin(facing) + (random() - 0.5) * 2.4;
      const position = site.placeAt(z, offset);
      const isCrowded = stage !== 'sand' && site.forestDensity(z, offset) > 0.02;
      if (isCrowded || site.clearance(position) < 6) continue;
      const size = 0.86 + random() * 0.24;
      position.y -= 0.03;
      const turn = new Quaternion().setFromAxisAngle(UP, facing + (random() - 0.5) * 0.9);
      matrices.push(new Matrix4().compose(position, turn, new Vector3(size, size, size)));
      colliders.push({ x: position.x + site.originX, z: position.z + site.startZ, radius: 0.5 });
    }
    return new InstancedMesh(geometry, material, { matrices, colors: matrices.map(() => new Color(0xffffff)) });
  };

  return { graze };
};
