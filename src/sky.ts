import { Color, Vector3 } from './engine/math';
import type { Sky } from './engine/scene';
import { loadImage, Texture } from './engine/texture';
import skyUrl from './assets/sky.jpg';

const SUN_ELEVATION = 18.4 * (Math.PI / 180);
const SUN_AZIMUTH_IN_HDRI = 0.6409;
const SUN_AZIMUTH = 0.32;
const PANORAMA_WHITE = 3;
const SHADOW_RADIUS = 95;
const SHADOW_MAP_SIZE = 4096;

export const SUN_DIRECTION = new Vector3(
  Math.cos(SUN_AZIMUTH) * Math.cos(SUN_ELEVATION),
  Math.sin(SUN_ELEVATION),
  Math.sin(SUN_AZIMUTH) * Math.cos(SUN_ELEVATION),
);

export const createSky = async () => {
  const image = await loadImage(skyUrl);
  const sky: Sky = {
    panorama: new Texture(image, { isSrgb: true, isRepeating: true }),
    rotation: SUN_AZIMUTH_IN_HDRI - SUN_AZIMUTH,
    intensity: PANORAMA_WHITE,
    ambient: new Color(0.052, 0.082, 0.15),
    fog: { color: new Color(0.42, 0.56, 0.78), sunTint: new Color(2.3, 2.1, 1.85), density: 0.0021 },
    sun: {
      direction: SUN_DIRECTION,
      color: new Color(6, 5.16, 4.08),
      target: new Vector3(),
      distance: 210,
      shadow: { size: SHADOW_MAP_SIZE, radius: SHADOW_RADIUS, far: 420, bias: -0.0004, normalBias: 0.05 },
    },
  };

  const right = new Vector3().crossVectors(new Vector3(0, 1, 0), SUN_DIRECTION).normalize();
  const up = new Vector3().crossVectors(SUN_DIRECTION, right);
  const texel = (SHADOW_RADIUS * 2) / SHADOW_MAP_SIZE;

  const followShadows = (focus: Vector3) => {
    const alongRight = Math.round(focus.dot(right) / texel) * texel;
    const alongUp = Math.round(focus.dot(up) / texel) * texel;
    sky.sun.target
      .copy(SUN_DIRECTION)
      .multiplyScalar(focus.dot(SUN_DIRECTION))
      .addScaledVector(right, alongRight)
      .addScaledVector(up, alongUp);
  };

  return { sky, followShadows };
};
