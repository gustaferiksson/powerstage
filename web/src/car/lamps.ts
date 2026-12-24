import { BufferAttribute, type BufferGeometry, mergeGeometries } from '../engine/geometry';
import { createMaterial } from '../engine/material';
import { Color, Vector3 } from '../engine/math';
import { Mesh } from '../engine/scene';
import { Texture } from '../engine/texture';
import { createGrid, type Outline, smoothOutline } from './shapes';
import { flankPoint, hatchPoint, nosePoint, range } from './shell';

const PIXELS_PER_METRE = 2600;
const HEADLIGHT = { left: 0.36, bottom: 0.38, width: 0.44, height: 0.27 };
const TAIL = { inner: 0.5, corner: 0.22, length: 0.76, bottom: 0.63, height: 0.27, end: -1.4 };

const createSheet = (width: number, height: number, origin: [number, number]) => {
  const canvas = document.createElement('canvas');
  canvas.width = Math.round(width * PIXELS_PER_METRE);
  canvas.height = Math.round(height * PIXELS_PER_METRE);
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  context.lineCap = 'round';
  context.lineJoin = 'round';
  context.setTransform(PIXELS_PER_METRE, 0, 0, -PIXELS_PER_METRE, -origin[0] * PIXELS_PER_METRE, canvas.height + origin[1] * PIXELS_PER_METRE);
  return { canvas, context };
};

const trace = (context: CanvasRenderingContext2D, outline: Outline) => {
  context.beginPath();
  for (const point of outline) context.lineTo(...point);
};

const fill = (context: CanvasRenderingContext2D, outline: Outline, style: string | CanvasGradient) => {
  context.fillStyle = style;
  trace(context, outline);
  context.fill();
};

const stroke = (context: CanvasRenderingContext2D, outline: Outline, options: { color: string; width: number }) => {
  context.strokeStyle = options.color;
  context.lineWidth = options.width;
  trace(context, outline);
  context.stroke();
};

const blend = (context: CanvasRenderingContext2D, line: [number, number, number, number], colors: string[]) => {
  const gradient = context.createLinearGradient(...line);
  colors.forEach((color, index) => gradient.addColorStop(index / (colors.length - 1), color));
  return gradient;
};

const HEADLIGHT_LENS: Outline = [[0.385, 0.462], [0.5, 0.53], [0.62, 0.592], [0.72, 0.632], [0.775, 0.636], [0.768, 0.56], [0.735, 0.48], [0.66, 0.432], [0.55, 0.408], [0.5, 0.41]];
const DAYLIGHT: Outline = [[0.425, 0.458], [0.51, 0.426], [0.58, 0.43], [0.66, 0.45], [0.718, 0.49], [0.745, 0.55]];
const REFLECTORS: Outline[] = [
  [[0.475, 0.468], [0.535, 0.452], [0.555, 0.53], [0.54, 0.535], [0.47, 0.492]],
  [[0.55, 0.452], [0.615, 0.462], [0.635, 0.57], [0.572, 0.545]],
  [[0.632, 0.468], [0.685, 0.488], [0.72, 0.598], [0.652, 0.576]],
];

const paintHeadlight = () => {
  const { left, bottom, width, height } = HEADLIGHT;
  const lens = createSheet(width, height, [left, bottom]);
  const glow = createSheet(width, height, [left, bottom]);
  glow.context.fillRect(left, bottom, width, height);
  const outline = smoothOutline(HEADLIGHT_LENS, 6);
  const { context } = lens;
  fill(context, outline, blend(context, [0.5, 0.4, 0.6, 0.62], ['#1a1e23', '#0b0d10', '#22272d']));
  context.save();
  trace(context, outline);
  context.clip();
  stroke(context, [[0.385, 0.462], [0.5, 0.526], [0.62, 0.588], [0.72, 0.628], [0.775, 0.632]], { color: '#7d868f', width: 0.007 });
  for (const cell of REFLECTORS) {
    const [x, y] = cell[0];
    fill(context, cell, blend(context, [x, y, x + 0.09, y + 0.09], ['#e6edf5', '#59636e', '#cfd8e2', '#2c333b', '#a9b4c0']));
    stroke(context, [...cell, cell[0]], { color: '#0a0b0d', width: 0.005 });
    const bulb = context.createRadialGradient(x + 0.045, y + 0.038, 0, x + 0.045, y + 0.038, 0.027);
    bulb.addColorStop(0, '#ffffff');
    bulb.addColorStop(0.45, '#b9c6d6');
    bulb.addColorStop(0.55, '#171a1e');
    bulb.addColorStop(1, 'rgba(160,175,190,0.5)');
    context.fillStyle = bulb;
    context.beginPath();
    context.arc(x + 0.045, y + 0.038, 0.027, 0, Math.PI * 2);
    context.fill();
    glow.context.fillStyle = '#5a5f66';
    glow.context.beginPath();
    glow.context.arc(x + 0.045, y + 0.038, 0.012, 0, Math.PI * 2);
    glow.context.fill();
  }
  for (const sheet of [context, glow.context]) stroke(sheet, DAYLIGHT, { color: '#f4f8ff', width: 0.008 });
  context.restore();
  stroke(context, [...outline, outline[0]], { color: '#050607', width: 0.007 });
  return { map: new Texture(lens.canvas, { isSrgb: true, anisotropy: 8 }), glow: new Texture(glow.canvas, { anisotropy: 4 }) };
};

const TAIL_HOUSING: Outline = [[0.012, 0.878], [0.2, 0.888], [0.4, 0.868], [0.6, 0.83], [0.735, 0.79], [0.6, 0.765], [0.45, 0.752], [0.34, 0.69], [0.24, 0.655], [0.12, 0.645], [0.012, 0.65]];
const TAIL_LENS: Outline = [[0.03, 0.858], [0.2, 0.866], [0.38, 0.847], [0.6, 0.813], [0.45, 0.793], [0.375, 0.775], [0.3, 0.715], [0.22, 0.68], [0.12, 0.667], [0.03, 0.67], [0.03, 0.71], [0.1, 0.712], [0.135, 0.735], [0.152, 0.778], [0.155, 0.818], [0.03, 0.82]];
const TAIL_BAR: Outline = [[0.04, 0.842], [0.17, 0.845], [0.186, 0.826], [0.182, 0.772], [0.162, 0.72], [0.12, 0.692], [0.04, 0.689]];
const TAIL_SPEAR: Outline = [[0.19, 0.846], [0.36, 0.834], [0.54, 0.814]];

const paintTailLamp = () => {
  const { length, height, bottom } = TAIL;
  const lens = createSheet(length, height, [0, bottom]);
  const glow = createSheet(length, height, [0, bottom]);
  const relief = createSheet(length, height, [0, bottom]);
  for (const { context: sheet } of [glow, relief]) sheet.fillRect(0, bottom, length, height);
  const { context } = lens;
  fill(context, TAIL_HOUSING, '#08090b');
  stroke(context, [...TAIL_HOUSING, TAIL_HOUSING[0]], { color: '#08090b', width: 0.012 });
  fill(context, TAIL_LENS, blend(context, [0.03, 0.86, 0.3, 0.68], ['#7a0508', '#3a0204', '#820709', '#2e0103']));
  fill(glow.context, TAIL_LENS, '#0d0d0d');
  fill(relief.context, TAIL_LENS, '#8a8a8a');
  context.save();
  trace(context, TAIL_LENS);
  context.clip();
  for (const y of range(0.66, 0.87, 30)) stroke(context, [[0, y], [0.7, y]], { color: 'rgba(0,0,0,0.42)', width: 0.0022 });
  context.restore();
  for (const line of [TAIL_BAR, TAIL_SPEAR]) {
    stroke(context, line, { color: '#0b0102', width: 0.03 });
    stroke(glow.context, line, { color: '#000000', width: 0.03 });
    stroke(relief.context, line, { color: '#202020', width: 0.03 });
    for (const { context: sheet } of [lens, glow, relief]) {
      sheet.lineCap = 'butt';
      sheet.setLineDash([0.0175, 0.0045]);
    }
    stroke(context, line, { color: '#d8140f', width: 0.019 });
    stroke(context, line, { color: '#ff6b4d', width: 0.007 });
    stroke(glow.context, line, { color: '#7c7c7c', width: 0.019 });
    stroke(glow.context, line, { color: '#ffffff', width: 0.007 });
    stroke(relief.context, line, { color: '#ffffff', width: 0.019 });
    for (const { context: sheet } of [lens, glow, relief]) sheet.setLineDash([]);
  }
  for (const [width, color, height] of [[0.009, '#050506', '#000000'], [0.0022, '#c2433c', '#ffffff']] as const) {
    stroke(context, [...TAIL_LENS, TAIL_LENS[0]], { color, width });
    stroke(relief.context, [...TAIL_LENS, TAIL_LENS[0]], { color: height, width });
  }
  for (const y of [0.732, 0.772]) {
    const block: Outline = [[0.032, y], [0.108 + (y - 0.732) * 0.4, y], [0.125 + (y - 0.732) * 0.3, y + 0.031], [0.032, y + 0.031]];
    fill(context, block, blend(context, [0.03, y, 0.05, y + 0.031], ['#4d545c', '#c3cad2', '#6d757e']));
    context.save();
    trace(context, block);
    context.clip();
    for (const x of range(0.03, 0.13, 20)) stroke(context, [[x, y], [x, y + 0.031]], { color: 'rgba(20,24,28,0.45)', width: 0.0012 });
    for (const up of range(0, 0.031, 6)) stroke(context, [[0.03, y + up], [0.13, y + up]], { color: 'rgba(20,24,28,0.45)', width: 0.0012 });
    context.restore();
  }
  return { map: new Texture(lens.canvas, { isSrgb: true, anisotropy: 8 }), glow: new Texture(glow.canvas, { anisotropy: 4 }), relief: new Texture(relief.canvas, { anisotropy: 4 }) };
};

const soften = (rows: Vector3[][]) =>
  rows.map((row) => row.map((point, column) => {
    const before = row[Math.max(0, column - 1)];
    const after = row[Math.min(row.length - 1, column + 1)];
    return before.clone().add(after).addScaledVector(point, 2).multiplyScalar(0.25);
  }));

const buildLens = (rows: Vector3[][], options: { uv: [number, number][][]; lift: number }) => {
  const { uv, lift } = options;
  const smooth = soften(soften(rows));
  const { normal } = createGrid(smooth).attributes;
  const columns = rows[0].length;
  const raised = smooth.map((row, up) =>
    row.map((point, column) => {
      const vertex = up * columns + column;
      return point.clone().addScaledVector(new Vector3(normal.getX(vertex), normal.getY(vertex), normal.getZ(vertex)), lift);
    }),
  );
  const sides = [raised, raised.map((row) => row.map(({ x, y, z }) => new Vector3(-x, y, z)).toReversed())];
  const parts: BufferGeometry[] = sides.map((side, index) => {
    const coordinates = index === 0 ? uv : uv.map((row) => row.toReversed());
    return createGrid(side).setAttribute('uv', new BufferAttribute(Float32Array.from(coordinates.flat(2)), 2));
  });
  return mergeGeometries(parts);
};

const buildHeadlights = () => {
  const { left, bottom, width, height } = HEADLIGHT;
  const [across, up] = [range(0, 1, 36), range(0, 1, 20)];
  const rows = up.map((v) => across.map((u) => nosePoint(left + u * width, bottom + v * height)));
  return buildLens(rows, { uv: up.map((v) => across.map((u) => [u, v])), lift: 0.005 });
};

const buildTailLamps = () => {
  const { inner, corner, length, bottom, height, end } = TAIL;
  const up = range(0, 1, 14);
  const hatch = range(0, corner, 14).slice(0, -1);
  const flank = range(corner, length, 34);
  const across = [...hatch, ...flank].toReversed();
  const rows = up.map((v) => {
    const y = bottom + v * height;
    const edge = flankPoint(y, end).x;
    return across.map((along) => {
      if (along >= corner) return flankPoint(y, end + along - corner);
      return hatchPoint(inner + (along / corner) * (edge - inner), y);
    });
  });
  return buildLens(rows, { uv: up.map((v) => across.map((along) => [along / length, v])), lift: 0.014 });
};

export const createLamps = () => {
  const headlight = paintHeadlight();
  const tail = paintTailLamp();
  const lens = { roughness: 0.3, clearcoat: 1, clearcoatRoughness: 0.03, alphaTest: 0.5, hasAlphaToCoverage: true };
  const front = createMaterial({ ...lens, map: headlight.map, emissive: new Color(0xdfeaff), emissiveMap: headlight.glow, emissiveIntensity: 1.6 });
  const brakeLight = createMaterial({ ...lens, map: tail.map, bumpMap: tail.relief, bumpScale: 2, emissive: new Color(0xff1408), emissiveMap: tail.glow });
  return { meshes: [new Mesh(buildHeadlights(), front), new Mesh(buildTailLamps(), brakeLight)], brakeLight };
};
