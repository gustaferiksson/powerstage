import { type BufferGeometry, createBox, createCylinder, createPlane, mergeGeometries } from '../engine/geometry';
import { createMaterial } from '../engine/material';
import { Color, Vector3 } from '../engine/math';
import { Mesh } from '../engine/scene';
import { Texture } from '../engine/texture';
import { WHEEL_ARCHES } from './livery';
import { createFloorPanel, createGrid, createSidePanel, createTube, type Outline } from './shapes';

const SIDES = [1, -1];

const paintSignature = () => {
  const canvas = document.createElement('canvas');
  canvas.width = 1024;
  canvas.height = 96;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  context.fillStyle = '#0c0d10';
  context.fillRect(0, 0, 1024, 96);
  context.font = '800 74px "Helvetica Neue", Arial, sans-serif';
  context.textAlign = 'center';
  context.textBaseline = 'middle';
  context.fillStyle = '#eceef0';
  context.fillText('Panasonic', 512, 50);
  return new Texture(canvas, { isSrgb: true, anisotropy: 8 });
};

const paintMesh = () => {
  const canvas = document.createElement('canvas');
  canvas.width = 1024;
  canvas.height = 512;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  context.fillStyle = '#030304';
  context.fillRect(0, 0, 1024, 512);
  context.strokeStyle = '#4a4e55';
  context.lineWidth = 3;
  for (let row = 0; row < 34; row++) {
    for (let column = 0; column < 58; column++) {
      const x = column * 18 + (row % 2) * 9;
      const y = row * 15.6;
      context.beginPath();
      for (let corner = 0; corner <= 6; corner++) context.lineTo(x + Math.sin((corner * Math.PI) / 3) * 10, y + Math.cos((corner * Math.PI) / 3) * 10);
      context.stroke();
    }
  }
  return new Texture(canvas, { isSrgb: true, anisotropy: 8 });
};

const buildBlade = (options: { front: number; rear: number; y: number; rise: number; span: number; drop: number }) => {
  const { front, rear, y, rise, span, drop } = options;
  const chord = front - rear;
  const section: Outline = [[0, 0], [0.04, 0.016], [0.3, 0.022], [0.7, rise * 0.55 + 0.012], [1, rise + 0.004], [1, rise - 0.004], [0.7, rise * 0.5 - 0.006], [0.3, -0.014], [0.04, -0.012], [0, 0]];
  const corner = 0.13;
  const path = Array.from({ length: 41 }, (_, step) => {
    const across = (step / 40) * 2 - 1;
    const excess = Math.max(0, Math.abs(across) * span - (span - corner));
    const bend = excess / corner;
    return { x: across * span, y: -drop * (1 - Math.sqrt(Math.max(0, 1 - bend * bend))) };
  });
  return createGrid(path.map(({ x, y: dip }) => section.map(([along, height]) => new Vector3(x, y + dip + height, front - along * chord))));
};

const buildCarbon = (): BufferGeometry[] => {
  const splitter: Outline = [[-0.92, 1.99], [-0.92, 2.13], [-0.88, 2.24], [-0.78, 2.36], [-0.6, 2.47], [-0.35, 2.51], [0, 2.52], [0.35, 2.51], [0.6, 2.47], [0.78, 2.36], [0.88, 2.24], [0.92, 2.13], [0.92, 1.99]];
  const endplate: Outline = [[-0.93, 1.1], [-1.1, 1.165], [-1.32, 1.19], [-1.37, 1.245], [-1.6, 1.25], [-1.655, 1.2], [-1.65, 1.02], [-1.6, 0.9], [-1.32, 0.89], [-1.15, 0.96]];
  const strut: Outline = [[-1.0, 1.1], [-1.22, 1.15], [-1.36, 1.24], [-1.5, 1.24], [-1.42, 1.1], [-1.3, 0.96], [-1.12, 1.0]];
  return [
    createFloorPanel(splitter, { y: -0.055, height: 0.03, bevel: 0.006 }),
    createFloorPanel([[-0.91, -1.36], [0.91, -1.36], [0.9, -1.5], [0.78, -1.64], [0.4, -1.7], [-0.4, -1.7], [-0.78, -1.64], [-0.9, -1.5]], { y: 0.185, height: 0.014, bevel: 0.005 }),
    createFloorPanel([[-0.86, 1.1], [0.86, 1.1], [0.86, -0.55], [-0.86, -0.55]], { y: -0.02, height: 0.03, bevel: 0.004 }),
    buildBlade({ front: -1.27, rear: -1.66, y: 1.215, rise: 0.045, span: 0.795, drop: 0.12 }),
    buildBlade({ front: -1.3, rear: -1.6, y: 0.965, rise: 0.075, span: 0.7, drop: 0 }),
    createBox(1.36, 0.095, 0.012).translate(0, 1.218, -1.655),
    createBox(1.2, 0.012, 0.16).translate(0, 0.432, -1.57),
    createBox(0.94, 0.012, 0.1).translate(0, 0.232, -1.57),
    createBox(0.03, 0.2, 0.12).translate(0, 0.33, -1.585),
    ...SIDES.map((side) => createTube(Array.from({ length: 17 }, (_, step) => [side * 0.17 + Math.cos((step / 8) * Math.PI) * 0.088, 0.332 + Math.sin((step / 8) * Math.PI) * 0.088, -1.56]), 0.008)),
    ...SIDES.map((side) => createGrid([[2.4, 0.0], [2.26, 0.01], [2.13, 0.06], [2.04, 0.15]].map(([z, y]) => [0.76, 0.84, 0.925].map((x) => new Vector3(side * x, y, z - (x - 0.76) * 0.5))))),
    ...SIDES.flatMap((side) => [
      createSidePanel(endplate, { x: side * 0.79, width: 0.014, bevel: 0.004 }),
      createSidePanel(strut, { x: side * 0.33, width: 0.016, bevel: 0.004 }),
      createSidePanel([[1.12, 0.045], [1.12, -0.02], [-0.55, -0.02], [-0.55, 0.045]], { x: side * 0.87, width: 0.07, bevel: 0.012 }),
      createSidePanel([[1.05, 0.8], [1.07, 0.9], [1.05, 0.925], [0.99, 0.93], [0.975, 0.91], [0.975, 0.81], [1.0, 0.79]], { x: side * 0.92, width: 0.085, bevel: 0.012 }),
      createTube([[side * 0.7, 0.79, 0.99], [side * 0.78, 0.83, 0.99], [side * 0.87, 0.86, 1.0]], 0.013),
    ]),
    ...[-0.5, -0.25, 0, 0.25, 0.5].map((x) => createSidePanel([[-1.25, 0.14], [-1.62, 0.2], [-1.6, 0.06], [-1.3, 0.04]], { x, width: 0.012, bevel: 0.003 })),
    ...[-0.17, 0.17].map((x) => createBox(0.014, 0.25, 0.03).translate(x * 2, 0.15, 2.36)),
    createTube([[0, 1.24, -0.3], [0, 1.34, -0.33], [0, 1.44, -0.36]], 0.004),
  ];
};

const buildCabin = (): BufferGeometry[] => {
  const seat: Outline = [[0.1, 0.12], [0.1, 0.28], [-0.22, 0.24], [-0.42, 0.88], [-0.52, 0.88], [-0.4, 0.12]];
  const liners = WHEEL_ARCHES.flatMap(({ z, y, radius }) =>
    SIDES.map((side) =>
      createGrid(
        Array.from({ length: 25 }, (_, step) => {
          const angle = -0.35 + (step / 24) * (Math.PI + 0.7);
          return [0.5, 0.925].map((x) => new Vector3(side * x, y + Math.sin(angle) * radius * 1.01, z + Math.cos(angle) * radius * 1.01));
        }),
      ),
    ),
  );
  const walls = WHEEL_ARCHES.flatMap(({ z }) => SIDES.map((side) => createBox(0.02, 0.62, 0.82).translate(side * 0.5, 0.28, z)));
  return [
    ...liners,
    ...walls,
    createBox(1.6, 0.03, 2.6).translate(0, 0.04, 0.1),
    createBox(1.44, 0.2, 0.42).translate(0, 0.68, 0.95),
    createBox(1.3, 0.7, 0.03).translate(0, 0.42, -0.95),
    ...SIDES.map((side) => createSidePanel(seat, { x: side * 0.36, width: 0.46, bevel: 0.03 })),
  ];
};

const buildCage = () => [
  ...SIDES.flatMap((side) => [
    createTube([[side * 0.64, 0.1, 0.92], [side * 0.6, 0.74, 0.88], [side * 0.47, 1.06, 0.48], [side * 0.46, 1.12, -0.1], [side * 0.45, 1.07, -0.6], [side * 0.5, 0.6, -0.96]], 0.02),
    createTube([[side * 0.68, 0.1, -0.08], [side * 0.6, 0.8, -0.08], [side * 0.46, 1.12, -0.08]], 0.02),
    createTube([[side * 0.46, 1.1, -0.1], [side * -0.45, 0.4, -0.85]], 0.018),
  ]),
  createTube([[-0.46, 1.12, -0.08], [0.46, 1.12, -0.08]], 0.02),
  createTube([[-0.47, 1.06, 0.48], [0.47, 1.06, 0.48]], 0.018),
];

export const createFittings = () => {
  const carbon = createMaterial({ color: new Color(0x0e0f12), roughness: 0.6, isDoubleSided: true });
  const cabin = createMaterial({ color: new Color(0x0b0c0e), roughness: 0.9, isDoubleSided: true });
  const cage = createMaterial({ color: new Color(0x9ba0a6), roughness: 0.5 });
  const sign = createMaterial({ map: paintSignature(), roughness: 0.4 });
  const mesh = createMaterial({ map: paintMesh(), roughness: 0.6 });
  const chrome = createMaterial({ color: new Color(0xb8bcc2), roughness: 0.22, metalness: 1, isDoubleSided: true });
  const emblem = [
    [0.075, 0.05],
    [0.03, 0.048],
    [0.055, 0.02],
  ].map(([rx, ry], ring) => createTube(Array.from({ length: 13 }, (_, step) => [Math.cos((step / 6) * Math.PI) * rx, Math.sin((step / 6) * Math.PI) * ry + (ring === 2 ? 0.02 : 0), 0]), 0.006));
  const badge = mergeGeometries(emblem);

  return [
    new Mesh(mergeGeometries(buildCarbon()), carbon),
    new Mesh(mergeGeometries(buildCabin()), cabin),
    new Mesh(mergeGeometries(buildCage()), cage),
    new Mesh(createPlane({ width: 0.95, height: 0.089 }).rotateY(Math.PI).translate(0, 1.218, -1.663), sign),
    new Mesh(createPlane({ width: 1.12, height: 0.27 }).translate(0, 0.15, 2.34), mesh),
    new Mesh(createPlane({ width: 1.2, height: 0.24 }).rotateY(Math.PI).translate(0, 0.33, -1.53), mesh),
    new Mesh(mergeGeometries([badge]).rotateX(-0.42).translate(0, 0.415, 2.395), chrome),
    new Mesh(mergeGeometries([badge]).rotateY(Math.PI).translate(0, 0.795, -1.478), chrome),
    new Mesh(createCylinder({ top: 0.045, bottom: 0.045, height: 0.2, sides: 24, isOpen: true }).rotateX(Math.PI / 2).translate(-0.52, 0.17, -1.58), chrome),
  ];
};
