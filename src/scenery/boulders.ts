import { InstancedMesh, Matrix4, Mesh, MeshStandardMaterial, Quaternion, Vector3 } from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import type { TreeCollider } from '../trees';
import { randomFrom, type Site } from './shared';

const SNOW_LINE = 0.2;

export const createBoulders = async () => {
  const model = await new GLTFLoader().loadAsync('/tex/scenery/rock_07/rock_07_1k.gltf');
  const rock = model.scene.getObjectByProperty('isMesh', true);
  if (!(rock instanceof Mesh) || !(rock.material instanceof MeshStandardMaterial)) throw new Error('Unexpected rock model');

  const { geometry, material } = rock;
  geometry.deleteAttribute('color');
  geometry.computeBoundingBox();
  const bounds = geometry.boundingBox;
  if (!bounds) throw new Error('Rock model has no bounds');
  const length = bounds.max.z - bounds.min.z;
  geometry.translate(-(bounds.min.x + bounds.max.x) / 2, -bounds.min.y, -(bounds.min.z + bounds.max.z) / 2);
  geometry.scale(1 / length, 1 / length, 1 / length);

  material.vertexColors = false;
  material.onBeforeCompile = (shader) => {
    shader.vertexShader = shader.vertexShader
      .replace('#include <common>', `#include <common>
        varying float vRockHeight;`)
      .replace('#include <begin_vertex>', `#include <begin_vertex>
        vRockHeight = position.y;
        transformed += normal * 0.03 * smoothstep( 0.35, 0.8, normal.y );`);
    shader.fragmentShader = shader.fragmentShader
      .replace('#include <common>', `#include <common>
        varying float vRockHeight;`)
      .replace('#include <normal_fragment_maps>', `#include <normal_fragment_maps>
        vec3 rockUp = inverseTransformDirection( normal, viewMatrix );
        vec3 smoothUp = inverseTransformDirection( nonPerturbedNormal, viewMatrix );
        float patchy = texture2D( map, vMapUv * 2.3 ).g + texture2D( map, vMapUv * 7.0 ).g * 0.6;
        float settled = mix( smoothUp.y, rockUp.y, 0.4 ) + ( patchy - 0.45 ) * 0.4;
        float drifted = 1.0 - smoothstep( 0.0, 0.13, vRockHeight - ${SNOW_LINE.toFixed(2)} + ( patchy - 0.45 ) * 0.1 );
        float snow = max( smoothstep( 0.42, 0.56, settled ), drifted * smoothstep( -0.3, 0.3, smoothUp.y ) );
        float dusting = smoothstep( 0.1, 0.5, settled ) * 0.3;
        diffuseColor.rgb = mix( diffuseColor.rgb * 0.8, vec3( 0.84, 0.87, 0.92 ), max( snow, dusting ) );
        roughnessFactor = mix( roughnessFactor, 0.9, snow );
        normal = normalize( mix( normal, nonPerturbedNormal, snow * 0.75 ) );
      `);
  };

  const scatter = (site: Site, colliders: TreeCollider[]) => {
    const random = randomFrom(site.index * 5231 + 71);
    const count = Math.floor(random() * 5);
    if (count === 0) return [];

    const mesh = new InstancedMesh(geometry, material, count);
    for (let instance = 0; instance < count; instance++) {
      const side = random() < 0.5 ? -1 : 1;
      const offset = side * (7 + random() * 33);
      const size = 0.5 + random() ** 2.4 * 2.6;
      const position = site.placeAt(site.startZ + random() * 40, offset);
      const scale = new Vector3(size * (1 + random() * 0.5), size * (0.85 + random() * 0.4), size);
      const spin = new Quaternion().setFromAxisAngle(new Vector3(0, 1, 0), random() * Math.PI * 2);
      position.y -= SNOW_LINE * scale.y;
      mesh.setMatrixAt(instance, new Matrix4().compose(position, spin, scale));
      colliders.push({ x: position.x + site.originX, z: position.z + site.startZ, radius: size * 0.42 });
    }
    mesh.name = 'boulders';
    return [mesh];
  };

  return { scatter };
};
