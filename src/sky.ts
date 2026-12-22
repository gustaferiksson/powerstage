import { Color, Vector3 } from './engine/math';
import type { Sky } from './engine/scene';
import { loadImage, Texture } from './engine/texture';
import type { StageDefinition } from './stages';

const SUN_AZIMUTH = 0.32;
const SHADOW_RADIUS = 95;
const SHADOW_MAP_SIZE = 4096;

export const createSky = async (look: StageDefinition['sky']) => {
  const image = await loadImage(look.url);
  const elevation = (look.sunElevation * Math.PI) / 180;
  const sunDirection = new Vector3(Math.cos(SUN_AZIMUTH) * Math.cos(elevation), Math.sin(elevation), Math.sin(SUN_AZIMUTH) * Math.cos(elevation));
  const sky: Sky = {
    panorama: new Texture(image, { isSrgb: true, isRepeating: true }),
    rotation: look.sunAzimuthInPanorama - SUN_AZIMUTH,
    intensity: look.intensity,
    ambient: new Color(...look.ambient),
    fog: { color: new Color(...look.fog.color), sunTint: new Color(...look.fog.sunTint), density: look.fog.density },
    sun: {
      direction: sunDirection,
      color: new Color(...look.sun),
      target: new Vector3(),
      distance: 210,
      shadow: { size: SHADOW_MAP_SIZE, radius: SHADOW_RADIUS, far: 420, bias: -0.0004, normalBias: 0.05 },
    },
  };

  const right = new Vector3().crossVectors(new Vector3(0, 1, 0), sunDirection).normalize();
  const up = new Vector3().crossVectors(sunDirection, right);
  const texel = (SHADOW_RADIUS * 2) / SHADOW_MAP_SIZE;

  const followShadows = (focus: Vector3) => {
    const alongRight = Math.round(focus.dot(right) / texel) * texel;
    const alongUp = Math.round(focus.dot(up) / texel) * texel;
    sky.sun.target
      .copy(sunDirection)
      .multiplyScalar(focus.dot(sunDirection))
      .addScaledVector(right, alongRight)
      .addScaledVector(up, alongUp);
  };

  return { sky, followShadows };
};
