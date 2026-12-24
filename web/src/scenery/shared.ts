import { BufferAttribute, type BufferGeometry } from '../engine/geometry';
import { Matrix4, Quaternion, Vector3 } from '../engine/math';
import { Texture } from '../engine/texture';
import { noise, type Road } from '../road';
import { CHUNK_LENGTH } from '../terrain';
import { forestDensityAt, randomFrom } from '../trees';

const UP = new Vector3(0, 1, 0);

export type Site = ReturnType<typeof createSite>;

export const createSite = (road: Road, index: number) => {
  const startZ = index * CHUNK_LENGTH;
  const endZ = startZ + CHUNK_LENGTH;
  const originX = road.at(startZ).x;

  const placeAt = (z: number, offset: number) => {
    const { x, z: placedZ } = road.place(road.at(z).arc, offset);
    return new Vector3(x - originX, road.heightAt(x, placedZ), placedZ - startZ);
  };

  const settleAt = (z: number, offset: number, yaw: number) => {
    const middle = placeAt(z, offset);
    const slopeX = road.heightAt(middle.x + originX + 1.6, middle.z + startZ) - road.heightAt(middle.x + originX - 1.6, middle.z + startZ);
    const slopeZ = road.heightAt(middle.x + originX, middle.z + startZ + 1.6) - road.heightAt(middle.x + originX, middle.z + startZ - 1.6);
    const tilt = new Quaternion().setFromUnitVectors(UP, new Vector3(-slopeX / 3.2, 1, -slopeZ / 3.2).normalize());
    return new Matrix4().compose(middle, new Quaternion().setFromAxisAngle(UP, yaw).premultiply(tilt), new Vector3(1, 1, 1));
  };

  const clearance = ({ x, z }: Vector3) => {
    const place = road.locate(x + originX, z + startZ);
    return road.isOpenGround(place) ? 0 : place.distance - place.row.halfWidth;
  };

  const forestDensity = (z: number, offset: number) => {
    const place = road.place(road.at(z).arc, offset);
    return forestDensityAt(place.x, place.z);
  };

  return { road, index, startZ, endZ, originX, placeAt, settleAt, clearance, forestDensity };
};

export const paintTexture = (options: {
  width: number;
  height: number;
  colors: 'srgb' | 'linear';
  repeat?: [number, number];
  paint: (context: CanvasRenderingContext2D) => void;
}) => {
  const canvas = document.createElement('canvas');
  canvas.width = options.width;
  canvas.height = options.height;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  options.paint(context);
  return new Texture(canvas, { isSrgb: options.colors === 'srgb', isRepeating: true, anisotropy: 8, repeat: options.repeat ?? [1, 1] });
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
    const facesUp = Math.abs(normal.getY(vertex)) > 0.35;
    uvs[vertex * 2] = facesSide ? position.getZ(vertex) : position.getX(vertex);
    uvs[vertex * 2 + 1] = facesUp ? position.getZ(vertex) : position.getY(vertex);
  }
  geometry.setAttribute('uv', new BufferAttribute(uvs, 2));
  return geometry;
};
