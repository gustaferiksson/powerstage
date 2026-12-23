import { BufferAttribute, createPlane, mergeGeometries } from '../engine/geometry';
import { createMaterial } from '../engine/material';
import { Color, Matrix4, Quaternion, Vector3 } from '../engine/math';
import { InstancedMesh } from '../engine/scene';
import { randomFrom } from '../trees';
import type { Clock } from './sculpt';
import { paintTexture, type Site } from './shared';

const PUFFS = 18;
const FLARES = [0xe0451f, 0xf0a81c, 0x2f6fd0, 0xd8322a];

const paintPuff = (context: CanvasRenderingContext2D) => {
  const random = randomFrom(17);
  for (let blob = 0; blob < 200; blob++) {
    const angle = random() * Math.PI * 2;
    const reach = random() ** 0.7 * 80;
    const [x, y, radius] = [128 + Math.cos(angle) * reach, 128 + Math.sin(angle) * reach, 10 + random() * 34];
    const gradient = context.createRadialGradient(x, y, 0, x, y, radius);
    gradient.addColorStop(0, 'rgba(255,255,255,0.09)');
    gradient.addColorStop(1, 'rgba(255,255,255,0)');
    context.fillStyle = gradient;
    context.fillRect(x - radius, y - radius, radius * 2, radius * 2);
  }
};

const stackPuffs = () => {
  const random = randomFrom(5);
  const puffs = Array.from({ length: PUFFS }, (_, puff) => {
    const quad = createPlane({ width: 2, height: 2 }).translate(1.5 * (puff / PUFFS), (6 * puff) / PUFFS, 0);
    const seed = [puff / PUFFS, random(), random()];
    return quad.setAttribute('normal', new BufferAttribute(Float32Array.from({ length: 12 }, (_, index) => seed[index % 3]), 3));
  });
  return mergeGeometries(puffs);
};

export const createSmoke = (clock: Clock) => {
  const geometry = stackPuffs();
  const material = createMaterial({
    map: paintTexture({ width: 256, height: 256, colors: 'srgb', paint: paintPuff }),
    isUnlit: true,
    isTransparent: true,
    writesDepth: false,
    hooks: {
      uniforms: clock,
      vertexDeclarations: `
        uniform float time;
        varying float vFade;`,
      vertex: `
        float age = fract( normal.x + time * 0.13 );
        float turn = normal.y * 6.283 + age * 2.0;
        vec2 corner = mat2( cos( turn ), sin( turn ), - sin( turn ), cos( turn ) ) * ( uv - 0.5 ) * mix( 0.3, 3.2, sqrt( age ) );
        vec3 screenRight = vec3( viewMatrix[ 0 ][ 0 ], viewMatrix[ 1 ][ 0 ], viewMatrix[ 2 ][ 0 ] );
        vec3 screenUp = vec3( viewMatrix[ 0 ][ 1 ], viewMatrix[ 1 ][ 1 ], viewMatrix[ 2 ][ 1 ] );
        vec3 drift = vec3( age * age * 3.0 + ( normal.y - 0.5 ) * age * 1.4, age * 5.0, ( normal.z - 0.5 ) * age * 1.6 );
        transformed = drift + screenRight * corner.x + screenUp * corner.y;
        vFade = smoothstep( 0.0, 0.06, age ) * pow( 1.0 - age, 1.3 ) * 0.75;`,
      declarations: 'varying float vFade;',
      tint: `
        diffuseColor = vec4( vColor * ( 0.75 + 0.35 * diffuseColor.a ), diffuseColor.a * vFade );`,
    },
  });

  const rise = (site: Site, chimney: Vector3 | null) => {
    const { road } = site;
    const flares = [road.finishArc - 4, ...road.jumps.map(({ lip }) => lip + 11)].flatMap((arc, index) => {
      const z = road.zAtArc(arc);
      if (z < site.startZ || z >= site.endZ) return [];
      const side = index % 2 === 0 ? 1 : -1;
      const position = site.placeAt(z, side * (road.at(z).halfWidth + 5.4));
      position.y += 1;
      return [{ position, color: new Color(FLARES[index % FLARES.length]), size: 1 }];
    });
    const plumes = chimney ? [...flares, { position: chimney, color: new Color(0x8f98a8), size: 0.8 }] : flares;
    const matrices = plumes.map(({ position, size }) => new Matrix4().compose(position, new Quaternion(), new Vector3(size, size, size)));
    return new InstancedMesh(geometry, material, { matrices, colors: plumes.map(({ color }) => color) });
  };

  return { rise };
};
