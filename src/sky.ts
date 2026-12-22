import {
  AmbientLight,
  DirectionalLight,
  EquirectangularReflectionMapping,
  FogExp2,
  type Scene,
  ShaderChunk,
  Vector3,
} from 'three';
import { HDRLoader } from 'three/addons/loaders/HDRLoader.js';

const SUN_ELEVATION = 18.4 * (Math.PI / 180);
const SUN_AZIMUTH_IN_HDRI = 0.6409;
const SUN_AZIMUTH = 0.32;
const SHADOW_RADIUS = 95;
const SHADOW_MAP_SIZE = 4096;

export const SUN_DIRECTION = new Vector3(
  Math.cos(SUN_AZIMUTH) * Math.cos(SUN_ELEVATION),
  Math.sin(SUN_ELEVATION),
  Math.sin(SUN_AZIMUTH) * Math.cos(SUN_ELEVATION),
);

const sunLiteral = SUN_DIRECTION.toArray().map((value) => value.toFixed(5)).join(', ');

ShaderChunk.fog_pars_vertex = `
#ifdef USE_FOG
  varying float vFogDepth;
  varying vec3 vFogDirection;
#endif`;
ShaderChunk.fog_vertex = `
#ifdef USE_FOG
  vFogDepth = - mvPosition.z;
  vFogDirection = transpose( mat3( viewMatrix ) ) * mvPosition.xyz;
#endif`;
ShaderChunk.fog_pars_fragment = `
#ifdef USE_FOG
  uniform vec3 fogColor;
  uniform float fogDensity;
  varying float vFogDepth;
  varying vec3 vFogDirection;
#endif`;
ShaderChunk.fog_fragment = `
#ifdef USE_FOG
  float fogFactor = 1.0 - exp( - fogDensity * fogDensity * vFogDepth * vFogDepth );
  float sunward = pow( max( dot( normalize( vFogDirection ), vec3( ${sunLiteral} ) ), 0.0 ), 5.0 );
  gl_FragColor.rgb = mix( gl_FragColor.rgb, fogColor * mix( vec3( 1.0 ), vec3( 2.3, 2.1, 1.85 ), sunward ), fogFactor );
#endif`;

export const createSky = async (scene: Scene) => {
  const loader = new HDRLoader();
  const [background, environment] = await Promise.all([
    loader.loadAsync('/tex/sky_4k.hdr'),
    loader.loadAsync('/tex/sky_1k.hdr'),
  ]);
  background.mapping = EquirectangularReflectionMapping;

  const HALF_FLOAT_12 = 0x4a00;
  const softened = environment.image.data;
  if (!(softened instanceof Uint16Array)) throw new Error('Expected a half float environment map');
  softened.forEach((value, index) => {
    if (value > HALF_FLOAT_12) softened[index] = HALF_FLOAT_12;
  });
  environment.mapping = EquirectangularReflectionMapping;

  const rotation = SUN_AZIMUTH_IN_HDRI - SUN_AZIMUTH;
  scene.background = background;
  scene.environment = environment;
  scene.backgroundRotation.y = rotation;
  scene.environmentRotation.y = rotation;
  scene.fog = new FogExp2(0xffffff, 0.0021);
  scene.fog.color.setRGB(0.42, 0.56, 0.78);

  const sun = new DirectionalLight(0xffffff, 6);
  sun.color.setRGB(1, 0.86, 0.68);
  sun.castShadow = true;
  sun.shadow.mapSize.set(SHADOW_MAP_SIZE, SHADOW_MAP_SIZE);
  sun.shadow.camera.left = -SHADOW_RADIUS;
  sun.shadow.camera.right = SHADOW_RADIUS;
  sun.shadow.camera.top = SHADOW_RADIUS;
  sun.shadow.camera.bottom = -SHADOW_RADIUS;
  sun.shadow.camera.near = 1;
  sun.shadow.camera.far = 420;
  sun.shadow.bias = -0.0004;
  sun.shadow.normalBias = 0.05;
  scene.add(sun, sun.target, new AmbientLight(0x9fc4ff, 0.15));

  const right = new Vector3().crossVectors(new Vector3(0, 1, 0), SUN_DIRECTION).normalize();
  const up = new Vector3().crossVectors(SUN_DIRECTION, right);
  const texel = (SHADOW_RADIUS * 2) / SHADOW_MAP_SIZE;

  const followShadows = (focus: Vector3) => {
    const alongRight = Math.round(focus.dot(right) / texel) * texel;
    const alongUp = Math.round(focus.dot(up) / texel) * texel;
    sun.target.position
      .copy(SUN_DIRECTION)
      .multiplyScalar(focus.dot(SUN_DIRECTION))
      .addScaledVector(right, alongRight)
      .addScaledVector(up, alongUp);
    sun.position.copy(sun.target.position).addScaledVector(SUN_DIRECTION, 210);
  };

  return { sun, followShadows };
};
