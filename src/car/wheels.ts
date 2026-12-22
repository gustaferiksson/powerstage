import { type BufferGeometry, createBox, createCylinder, createPlane, mergeGeometries } from '../engine/geometry';
import { createMaterial } from '../engine/material';
import { Color } from '../engine/math';
import { Mesh } from '../engine/scene';
import { Texture } from '../engine/texture';
import { createRevolved, createSidePanel, type Outline, smoothOutline } from './shapes';

const SPOKES = 12;
const TREAD_ROWS = [-0.105, -0.063, -0.021, 0.021, 0.063, 0.105];
const TREAD_BLOCKS = 52;

const paintSidewall = () => {
  const canvas = document.createElement('canvas');
  canvas.width = 1024;
  canvas.height = 1024;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  context.font = 'italic 800 74px "Helvetica Neue", Arial, sans-serif';
  context.textAlign = 'center';
  context.textBaseline = 'middle';
  context.fillStyle = '#e0b400';
  for (const [text, start] of [['P ZERO', 0], ['PIRELLI', Math.PI]] as const) {
    [...text].forEach((letter, index) => {
      context.save();
      context.translate(512, 512);
      context.rotate(start + (index - (text.length - 1) / 2) * 0.125);
      context.fillText(letter, 0, -440);
      context.restore();
    });
  }
  return new Texture(canvas, { isSrgb: true, anisotropy: 4 });
};

const buildTyre = () => {
  const profile: Outline = [[0.215, -0.1], [0.232, -0.132], [0.27, -0.146], [0.31, -0.14], [0.331, -0.122], [0.335, 0], [0.331, 0.122], [0.31, 0.14], [0.27, 0.146], [0.232, 0.132], [0.215, 0.1]];
  const blocks = TREAD_ROWS.flatMap((x, row) =>
    Array.from({ length: TREAD_BLOCKS }, (_, block) => {
      const isShoulder = row === 0 || row === TREAD_ROWS.length - 1;
      const geometry = createBox(0.035, 0.012, 0.03);
      geometry.rotateY(row < 3 ? 0.3 : -0.3).translate(x, isShoulder ? 0.331 : 0.335, 0);
      return geometry.rotateX(((block + (row % 2) / 2) / TREAD_BLOCKS) * Math.PI * 2);
    }),
  );
  return mergeGeometries([createRevolved(profile.toReversed(), 72), ...blocks]);
};

const buildRim = () => {
  const barrel: Outline = [[0.222, 0.128], [0.228, 0.118], [0.214, 0.1], [0.2, 0.04], [0.196, -0.11], [0.222, -0.128]];
  const spokeOutline: Outline = [[-0.013, 0.05], [0.013, 0.05], [0.009, 0.12], [0.014, 0.212], [-0.014, 0.212], [-0.009, 0.12]];
  const spokes = Array.from({ length: SPOKES }, (_, index) =>
    createSidePanel(spokeOutline, { x: 0.088, width: 0.024, bevel: 0.004 }).rotateX((index / SPOKES) * Math.PI * 2),
  );
  const hub: Outline = [[0, 0.112], [0.028, 0.11], [0.034, 0.1], [0.062, 0.096], [0.068, 0.07], [0.068, -0.05]];
  return mergeGeometries([createRevolved(barrel.toReversed(), 64), createRevolved(hub, 32), ...spokes]);
};

export const createWheels = () => {
  const rubber = createMaterial({ color: new Color(0x0d0e10), roughness: 0.92 });
  const alloy = createMaterial({ color: new Color(0x17181b), roughness: 0.42, metalness: 0.5, isDoubleSided: true });
  const steel = createMaterial({ color: new Color(0x8d8a86), roughness: 0.35, metalness: 0.9 });
  const caliper = createMaterial({ color: new Color(0x6a0c10), roughness: 0.6 });
  const label = createMaterial({ map: paintSidewall(), isTransparent: true, writesDepth: false, roughness: 0.8, polygonOffset: -2 });

  const tyre = buildTyre();
  const rim = buildRim();
  const disc = createCylinder({ top: 0.165, bottom: 0.165, height: 0.024, sides: 48 }).rotateX(Math.PI / 2).rotateY(Math.PI / 2).translate(0.03, 0, 0);
  const grip = createSidePanel(smoothOutline([[-0.05, 0.09], [0.05, 0.09], [0.075, 0.17], [-0.075, 0.17]], 6), { x: 0.032, width: 0.07, bevel: 0.008 });
  const lettering = createPlane({ width: 0.66, height: 0.66 }).rotateY(Math.PI / 2).translate(0.149, 0, 0);

  return (side: 1 | -1) => {
    const face = (geometry: BufferGeometry) => (side > 0 ? geometry : mergeGeometries([geometry]).rotateY(Math.PI));
    const spinning = [new Mesh(tyre, rubber), new Mesh(face(rim), alloy), new Mesh(face(disc), steel), new Mesh(face(lettering), label)];
    const fixed = [new Mesh(face(grip), caliper)];
    for (const mesh of [...spinning, ...fixed]) {
      mesh.receiveShadow = true;
      mesh.castShadow = mesh.material === rubber;
    }
    return { spinning, fixed };
  };
};
