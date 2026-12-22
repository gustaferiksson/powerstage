import { BufferAttribute, type BufferGeometry, CanvasTexture, RepeatWrapping, SRGBColorSpace, Vector3 } from 'three';
import { noise, roadRow, terrainHeight } from '../road';
import { CHUNK_LENGTH } from '../terrain';

export type Site = ReturnType<typeof createSite>;

export const randomFrom = (seed: number) => {
  let state = seed | 0;
  return () => {
    state = (state + 0x6d2b79f5) | 0;
    const a = Math.imul(state ^ (state >>> 15), 1 | state);
    const b = (a + Math.imul(a ^ (a >>> 7), 61 | a)) ^ a;
    return ((b ^ (b >>> 14)) >>> 0) / 4294967296;
  };
};

export const createSite = (index: number) => {
  const startZ = index * CHUNK_LENGTH;
  const originX = roadRow(startZ).x;

  const placeAt = (z: number, offset: number) => {
    const row = roadRow(z);
    return new Vector3(row.x + offset / row.cos - originX, terrainHeight(row, offset, 1), z - startZ);
  };

  const forestDensity = (z: number, offset: number) => {
    const row = roadRow(z);
    const x = row.x + offset / row.cos;
    return noise(x / 85 + 40, z / 85) + 0.45 * noise(x / 24, z / 24) + 0.42;
  };

  return { index, startZ, originX, placeAt, forestDensity };
};

export const paintTexture = (options: {
  width: number;
  height: number;
  colors: 'srgb' | 'linear';
  paint: (context: CanvasRenderingContext2D) => void;
}) => {
  const canvas = document.createElement('canvas');
  canvas.width = options.width;
  canvas.height = options.height;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  options.paint(context);
  const texture = new CanvasTexture(canvas);
  if (options.colors === 'srgb') texture.colorSpace = SRGBColorSpace;
  texture.anisotropy = 8;
  texture.wrapS = RepeatWrapping;
  texture.wrapT = RepeatWrapping;
  return texture;
};

export const paintRoughGrain = () =>
  paintTexture({
    width: 256,
    height: 256,
    colors: 'linear',
    paint: (context) => {
      const pixels = context.createImageData(256, 256);
      const random = randomFrom(77);
      for (let pixel = 0; pixel < 256 * 256; pixel++) {
        const angleX = ((pixel % 256) / 128) * Math.PI;
        const angleY = (Math.floor(pixel / 256) / 128) * Math.PI;
        const soft = noise(Math.cos(angleX) * 3 + Math.sin(angleY) * 2, Math.sin(angleX) * 3 + Math.cos(angleY) * 2);
        const value = 128 + soft * 60 + (random() - 0.5) * 36;
        pixels.data.set([value, value, value, 255], pixel * 4);
      }
      context.putImageData(pixels, 0, 0);
    },
  });

export const projectMetreUvs = (geometry: BufferGeometry) => {
  const { position, normal } = geometry.attributes;
  const uvs = new Float32Array(position.count * 2);
  for (let vertex = 0; vertex < position.count; vertex++) {
    const facesSide = Math.abs(normal.getX(vertex)) > 0.7;
    const facesUp = Math.abs(normal.getY(vertex)) > 0.7;
    uvs[vertex * 2] = facesSide ? position.getZ(vertex) : position.getX(vertex);
    uvs[vertex * 2 + 1] = facesUp ? position.getZ(vertex) : position.getY(vertex);
  }
  geometry.setAttribute('uv', new BufferAttribute(uvs, 2));
  return geometry;
};
