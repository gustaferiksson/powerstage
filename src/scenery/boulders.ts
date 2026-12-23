import { Matrix4, Quaternion, Vector3 } from '../engine/math';
import { InstancedMesh } from '../engine/scene';
import boulderUrl from '../assets/boulder.glb' with { type: 'file' };
import { loadModel } from '../load-model';
import { randomFrom, type TreeCollider } from '../trees';
import type { StageId } from '../stages';
import type { Site } from './shared';

const SNOW_LINE = 0.24;
const DESERT_ROCK = {
  tint: `
        diffuseColor.rgb = mix( vec3( dot( diffuseColor.rgb, vec3( 0.3, 0.6, 0.1 ) ) ), diffuseColor.rgb, 0.4 ) * vec3( 1.75, 1.12, 0.74 );
      `,
};

const MOUNTAIN_ROCK = {
  tint: `
        diffuseColor.rgb = mix( vec3( dot( diffuseColor.rgb, vec3( 0.3, 0.6, 0.1 ) ) ), diffuseColor.rgb, 0.3 ) * vec3( 1.15, 1.13, 1.08 );
      `,
};

export const createBoulders = async (stage: StageId) => {
  const [model] = await loadModel(boulderUrl);
  const { geometry, material } = model.meshes[0];
  const { min, max } = geometry.boundingBox();
  geometry.translate(-(min.x + max.x) / 2, -min.y, -(min.z + max.z) / 2);
  geometry.scale(1 / (max.z - min.z));

  const frostedRock = {
    vertexDeclarations: `
        varying vec3 vRock;`,
    vertex: `
        vRock = position;
        transformed += normal * 0.03 * smoothstep( 0.35, 0.8, normal.y );`,
    declarations: `
        varying vec3 vRock;`,
    normal: `
        vec3 rockUp = toWorld( normal );
        vec3 smoothUp = toWorld( smoothNormal );
        float patchy = texture2D( map, vRock.xz * 1.1 + vRock.y * 0.7 ).g + texture2D( map, vRock.zx * 3.7 + vRock.y * 2.1 ).g * 0.6;
        float settled = mix( smoothUp.y, rockUp.y, 0.4 ) + ( patchy - 0.45 ) * 0.4;
        float drifted = 1.0 - smoothstep( 0.0, 0.08, vRock.y - ${SNOW_LINE.toFixed(2)} + ( patchy - 0.45 ) * 0.1 );
        float snow = max( smoothstep( 0.42, 0.56, settled ), drifted * smoothstep( -0.3, 0.3, smoothUp.y ) );
        float dusting = smoothstep( 0.1, 0.5, settled ) * 0.3;
        vec3 granite = mix( vec3( dot( diffuseColor.rgb, vec3( 0.3, 0.6, 0.1 ) ) ), diffuseColor.rgb, 0.45 ) * 0.9;
        diffuseColor.rgb = mix( granite, vec3( 0.84, 0.87, 0.92 ), max( snow, dusting ) );
        roughnessFactor = mix( roughnessFactor, 0.9, snow );
        normal = normalize( mix( normal, smoothNormal, snow * 0.75 ) );
      `,
  };

  material.hooks = { snow: frostedRock, sand: DESERT_ROCK, tarmac: MOUNTAIN_ROCK }[stage];

  const scatter = (site: Site, colliders: TreeCollider[]) => {
    const random = randomFrom(site.index * 5231 + 71);
    const count = Math.floor(random() * 5);
    if (count === 0) return [];

    const matrices: Matrix4[] = [];
    for (let instance = 0; instance < count; instance++) {
      const side = random() < 0.5 ? -1 : 1;
      const offset = side * (7 + random() * 33);
      const size = 0.6 + random() ** 2 * 1.5;
      const position = site.placeAt(site.startZ + random() * 40, offset);
      if (site.clearance(position) < 2.3 + size * 0.5) continue;
      const scale = new Vector3(size * (1 + random() * 0.3), size * (0.85 + random() * 0.4), size);
      const spin = new Quaternion().setFromAxisAngle(new Vector3(0, 1, 0), random() * Math.PI * 2);
      position.y -= SNOW_LINE * scale.y;
      matrices.push(new Matrix4().compose(position, spin, scale));
      colliders.push({ x: position.x + site.originX, z: position.z + site.startZ, radius: size * 0.42 });
    }
    const mesh = new InstancedMesh(geometry, material, { matrices });
    return [mesh];
  };

  return { scatter };
};
