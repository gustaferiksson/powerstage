import {
  BufferAttribute,
  BufferGeometry,
  Mesh,
  MeshStandardMaterial,
  RepeatWrapping,
  SRGBColorSpace,
  type Texture,
  TextureLoader,
} from 'three';
import snowColorUrl from './assets/snow-color.webp';
import snowNormalUrl from './assets/snow-normal.webp';
import { roadRow, terrainHeight } from './road';

export const CHUNK_LENGTH = 40;
const ROWS = 50;
const ROW_STEP = CHUNK_LENGTH / ROWS;
const UV_PERIOD = 120;
const MAX_OFFSET = 430;

const halfColumns: number[] = [];
for (let offset = 0, step = 0.2; offset < MAX_OFFSET; offset += step) {
  halfColumns.push(offset);
  if (offset > 6.4) step *= 1.13;
}
const columns = [...halfColumns.slice(1).reverse().map((offset) => -offset), ...halfColumns];

const indices: number[] = [];
for (let row = 0; row < ROWS; row++) {
  for (let column = 0; column < columns.length - 1; column++) {
    const a = row * columns.length + column;
    const c = a + columns.length;
    indices.push(a, c, a + 1, a + 1, c, c + 1);
  }
}
const sharedIndex = new BufferAttribute(new Uint32Array(indices), 1);

export const createTerrainMaterial = async (anisotropy: number) => {
  const loader = new TextureLoader();
  const [snowColor, snowNormal] = await Promise.all([
    loader.loadAsync(snowColorUrl),
    loader.loadAsync(snowNormalUrl),
  ]);
  const prepare = (texture: Texture) => {
    texture.wrapS = RepeatWrapping;
    texture.wrapT = RepeatWrapping;
    texture.anisotropy = anisotropy;
  };
  prepare(snowColor);
  prepare(snowNormal);
  snowColor.colorSpace = SRGBColorSpace;

  const material = new MeshStandardMaterial({ roughness: 0.85, envMapIntensity: 1 });
  material.onBeforeCompile = (shader) => {
    shader.uniforms.snowColor = { value: snowColor };
    shader.uniforms.snowNormal = { value: snowNormal };
    shader.vertexShader = shader.vertexShader
      .replace('#include <common>', `#include <common>
        attribute float roadOffset;
        attribute vec2 ground;
        varying float vRoadOffset;
        varying vec2 vGround;`)
      .replace('#include <begin_vertex>', `#include <begin_vertex>
        vRoadOffset = roadOffset;
        vGround = ground;`);
    shader.fragmentShader = shader.fragmentShader
      .replace('#include <common>', `#include <common>
        uniform sampler2D snowColor;
        uniform sampler2D snowNormal;
        varying float vRoadOffset;
        varying vec2 vGround;
        float packedSnow;
        float iceAmount;
        vec3 hash3( vec2 p ) {
          vec3 q = vec3( dot( p, vec2( 127.1, 311.7 ) ), dot( p, vec2( 269.5, 183.3 ) ), dot( p, vec2( 419.2, 371.9 ) ) );
          return fract( sin( q ) * 43758.5453 );
        }`)
      .replace('#include <map_fragment>', `
        float away = abs( vRoadOffset );
        float wobble = texture2D( snowColor, vGround / 24.0 ).r;
        packedSnow = 1.0 - smoothstep( 3.2, 4.0, away + ( wobble - 0.45 ) * 1.6 );
        float streaks = texture2D( snowColor, vec2( vRoadOffset / 1.7, vGround.y / 40.0 ) ).r;
        float streaksFine = texture2D( snowColor, vec2( vRoadOffset / 0.55, vGround.y / 15.0 ) ).r;
        float rut = exp( - pow( ( away - 0.8 ) / 0.42, 2.0 ) );
        float lineRut = exp( - pow( ( vRoadOffset - 1.9 + wobble ) / 0.35, 2.0 ) ) * 0.5;
        iceAmount = packedSnow * clamp( ( rut + lineRut ) * 0.95 + ( 0.45 - streaks ) * 2.2, 0.0, 1.0 );
        vec3 fine = texture2D( snowColor, vGround / 3.0 ).rgb;
        vec3 broad = texture2D( snowColor, vGround / 20.0 ).rgb;
        float detail = ( fine.g * 0.6 + broad.g * 0.4 ) / 0.42;
        vec3 freshSnow = vec3( 0.86, 0.89, 0.93 ) * mix( 1.0, detail, 0.35 );
        vec3 roadSnow = vec3( 0.74, 0.78, 0.84 ) * mix( 1.0, ( streaks * 0.5 + streaksFine * 0.5 ) / 0.42, 0.6 );
        vec3 ice = vec3( 0.36, 0.43, 0.52 ) * mix( 1.0, streaksFine / 0.42, 0.7 );
        diffuseColor.rgb = min( mix( mix( freshSnow, roadSnow, packedSnow ), ice, iceAmount * 0.92 ), vec3( 0.95 ) );
      `)
      .replace('#include <roughnessmap_fragment>', `
        float roughnessFactor = mix( mix( 0.9, 0.68, packedSnow ), 0.3, iceAmount * 0.8 );
      `)
      .replace('#include <normal_fragment_maps>', `
        vec2 bump = ( texture2D( snowNormal, vGround / 3.0 ).xy - 0.5 ) * 1.5
          + ( texture2D( snowNormal, vGround / 0.75 ).xy - 0.5 ) * 0.7
          + ( texture2D( snowNormal, vGround / 20.0 ).xy - 0.5 ) * 1.1;
        vec2 streakBump = ( texture2D( snowNormal, vec2( vRoadOffset / 1.1, vGround.y / 11.0 ) ).xy - 0.5 ) * vec2( 2.4, 0.35 );
        bump = mix( bump, streakBump + bump * 0.35, packedSnow );
        normal = normalize( normal + ( viewMatrix * vec4( bump.x, 0.0, bump.y, 0.0 ) ).xyz * 0.62 );
      `)
      .replace('#include <opaque_fragment>', `
        float nearness = 1.0 - smoothstep( 4.0, 26.0, length( vViewPosition ) );
        if ( nearness > 0.0 ) {
          vec3 crystal = hash3( floor( vGround * 240.0 ) );
          vec3 facet = normalize( crystal - 0.5 + normal * 0.6 );
          float glint = pow( max( dot( facet, normalize( normalize( vViewPosition ) + directionalLights[ 0 ].direction ) ), 0.0 ), 260.0 );
          outgoingLight += reflectedLight.directDiffuse * glint * 22.0 * nearness * ( 1.0 - packedSnow * 0.7 );
        }
        #include <opaque_fragment>
      `);
  };
  return material;
};

export const createTerrainChunk = (index: number, material: MeshStandardMaterial) => {
  const startZ = index * CHUNK_LENGTH;
  const originX = roadRow(startZ).x;
  const width = columns.length;
  const rows = Array.from({ length: ROWS + 3 }, (_, row) => roadRow(startZ + (row - 1) * ROW_STEP));

  const xs = new Float64Array(rows.length * width);
  const ys = new Float64Array(rows.length * width);
  rows.forEach((row, rowIndex) => {
    columns.forEach((offset, column) => {
      xs[rowIndex * width + column] = row.x + offset / row.cos - originX;
      ys[rowIndex * width + column] = terrainHeight(row, offset, 1);
    });
  });

  const count = (ROWS + 1) * width;
  const positions = new Float32Array(count * 3);
  const normals = new Float32Array(count * 3);
  const offsets = new Float32Array(count);
  const ground = new Float32Array(count * 2);
  const wrappedX = ((originX % UV_PERIOD) + UV_PERIOD) % UV_PERIOD;
  const wrappedZ = ((startZ % UV_PERIOD) + UV_PERIOD) % UV_PERIOD;

  for (let row = 0; row <= ROWS; row++) {
    for (let column = 0; column < width; column++) {
      const source = (row + 1) * width + column;
      const vertex = row * width + column;
      const left = column === 0 ? source : source - 1;
      const right = column === width - 1 ? source : source + 1;

      const alongX = (ys[right] - ys[left]) / (xs[right] - xs[left]);
      const shear = xs[source + width] - xs[source - width];
      const alongZ = (ys[source + width] - ys[source - width] - alongX * shear) / (2 * ROW_STEP);
      const length = Math.hypot(alongX, 1, alongZ);

      positions.set([xs[source], ys[source], row * ROW_STEP], vertex * 3);
      normals.set([-alongX / length, 1 / length, -alongZ / length], vertex * 3);
      offsets[vertex] = columns[column];
      ground.set([wrappedX + xs[source], wrappedZ + row * ROW_STEP], vertex * 2);
    }
  }

  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new BufferAttribute(positions, 3));
  geometry.setAttribute('normal', new BufferAttribute(normals, 3));
  geometry.setAttribute('roadOffset', new BufferAttribute(offsets, 1));
  geometry.setAttribute('ground', new BufferAttribute(ground, 2));
  geometry.setIndex(sharedIndex);

  const mesh = new Mesh(geometry, material);
  mesh.position.set(originX, 0, startZ);
  mesh.receiveShadow = true;
  return mesh;
};
