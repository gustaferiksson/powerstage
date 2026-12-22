import type { BufferGeometry } from '../engine/geometry';
import { Texture } from '../engine/texture';
import type { Outline } from './shapes';

const SCALE = 480;
const WIDTH = 2944;
const HEIGHT = 2016;
const WHITE = '#dfe1e4';
const RED = '#c8060c';
const BLACK = '#0c0d10';

export const WHEEL_ARCHES = [
  { z: 1.563, y: 0.17, radius: 0.405 },
  { z: -0.982, y: 0.17, radius: 0.405 },
];

const VIEWS = {
  left: { x: 0, y: 0, place: (_x: number, y: number, z: number) => [2.45 - z, y + 0.05] },
  right: { x: 0, y: 640, place: (_x: number, y: number, z: number) => [z + 1.75, y + 0.05] },
  front: { x: 0, y: 1280, place: (x: number, y: number) => [x + 0.95, y + 0.05] },
  rear: { x: 920, y: 1280, place: (x: number, y: number) => [0.95 - x, y + 0.05] },
  top: { x: 2024, y: 0, place: (x: number, _y: number, z: number) => [x + 0.95, z + 1.75] },
};
type View = keyof typeof VIEWS;

export const projectLivery = (geometry: BufferGeometry, pick: (quad: number) => View) => {
  const flat = geometry.toNonIndexed();
  const { position, uv } = flat.attributes;
  for (let corner = 0; corner < position.count; corner += 3) {
    const name = pick(Math.floor(corner / 6));
    const view = VIEWS[name];
    for (const vertex of [corner, corner + 1, corner + 2]) {
      const [across, up] = view.place(position.getX(vertex), position.getY(vertex), position.getZ(vertex));
      const row = name === 'top' ? up * SCALE : 632 - up * SCALE;
      uv.setXY(vertex, (view.x + across * SCALE) / WIDTH, 1 - (view.y + row) / HEIGHT);
    }
  }
  return flat;
};

type Brush = {
  fill: (color: string, outline: Outline) => void;
  cut: (outline: Outline) => void;
  write: (text: string, options: { at: [number, number]; size: number; color: string; font?: string; angle?: number }) => void;
  context: CanvasRenderingContext2D;
};

const brushFor = (context: CanvasRenderingContext2D, name: View): Brush => {
  const view = VIEWS[name];
  const toPixel = ([a, b]: [number, number]): [number, number] => {
    if (name === 'top') return [view.x + (a + 0.95) * SCALE, view.y + (b + 1.75) * SCALE];
    const isFlank = name === 'left' || name === 'right';
    const [across, up] = isFlank ? view.place(0, b, a) : view.place(a, b, 0);
    return [view.x + across * SCALE, view.y + 632 - up * SCALE];
  };
  const trace = (outline: Outline) => {
    context.beginPath();
    for (const point of outline) context.lineTo(...toPixel(point));
    context.closePath();
  };
  const fill = (color: string, outline: Outline) => {
    context.fillStyle = color;
    trace(outline);
    context.fill();
  };
  const cut = (outline: Outline) => {
    context.globalCompositeOperation = 'destination-out';
    fill('#000', outline);
    context.globalCompositeOperation = 'source-over';
  };
  const write: Brush['write'] = (text, { at, size, color, font = 'italic 800', angle = 0 }) => {
    context.save();
    context.translate(...toPixel(at));
    context.rotate(angle);
    context.font = `${font} ${size * SCALE}px "Helvetica Neue", Arial, sans-serif`;
    context.textAlign = 'center';
    context.textBaseline = 'middle';
    context.fillStyle = color;
    context.fillText(text, 0, 0);
    context.restore();
  };
  return { fill, cut, write, context };
};

const circle = (centre: [number, number], radius: number): Outline =>
  Array.from({ length: 64 }, (_, step) => [centre[0] + Math.cos(step / 10.186) * radius, centre[1] + Math.sin(step / 10.186) * radius]);
const mirror = (outline: Outline): Outline => outline.map(([x, y]) => [-x, y]);
const box = (left: number, bottom: number, right: number, top: number): Outline => [[left, bottom], [right, bottom], [right, top], [left, top]];

const FRONT_WINDOW: Outline = [[1.0, 0.765], [0.86, 0.85], [0.7, 0.945], [0.5, 1.04], [0.28, 1.1], [0, 1.125], [-0.02, 1.0], [-0.03, 0.825], [0.5, 0.785]];
const REAR_WINDOW: Outline = [[-0.09, 1.12], [-0.32, 1.105], [-0.5, 1.06], [-0.62, 0.98], [-0.6, 0.92], [-0.48, 0.875], [-0.12, 0.83]];
const grow = (outline: Outline, amount: number): Outline => {
  const [x, y] = [0, 1].map((axis) => outline.reduce((sum, point) => sum + point[axis], 0) / outline.length);
  return outline.map(([a, b]) => [a + Math.sign(a - x) * amount, b + Math.sign(b - y) * amount]);
};

const paintFlank = (brush: Brush, isLeft: boolean) => {
  const { fill, cut, write, context } = brush;
  const tail = isLeft ? RED : BLACK;
  fill(WHITE, box(-1.75, -0.05, 2.45, 1.3));
  if (isLeft) fill(BLACK, [[2.02, -0.05], [1.95, 0.5], [1.75, 0.64], [1.02, 0.69], [1.02, 0.76], [2.45, 0.76], [2.45, -0.05]]);
  fill(BLACK, [[1.35, 0.72], [0.9, 0.76], [0.22, 1.08], [0.22, 1.3], [1.35, 1.3]]);
  if (!isLeft) fill(RED, [[1.93, -0.05], [1.85, 0.42], [1.95, 0.6], [2.45, 0.6], [2.45, -0.05]]);
  fill(isLeft ? RED : BLACK, [[0.05, 1.12], [0.05, 1.3], [-1.75, 1.3], [-1.75, 0.95], [-0.95, 0.88], [-0.55, 0.9]]);
  fill(RED, [[0.55, 0.77], [-0.12, 0.815], [-0.2, 0.75], [0.48, 0.7]]);
  fill(tail, [[-1.27, -0.05], [-1.27, 0.5], [-1.18, 0.6], [-1.24, 0.78], [-1.75, 0.8], [-1.75, -0.05]]);
  fill(BLACK, [[1.12, -0.05], [1.12, 0.2], [0.72, 0.235], [0.05, 0.27], [0.2, -0.05]]);
  fill(RED, [[0.8, 0.235], [0.76, 0.265], [-0.1, 0.315], [0.1, -0.05], [0.3, -0.05], [0.13, 0.255]]);
  fill(RED, [[-0.3, 0.34], [-0.62, 0.37], [-0.62, 0.17]]);
  fill(BLACK, box(1.12, -0.05, -0.6, 0.035));

  write('DENSO', { at: [0.13, 0.555], size: 0.15, color: RED });
  write('TOYOTA GAZOO Racing', { at: [0.27, 0.37], size: 0.05, color: '#15161a' });
  fill('#101114', box(0.52, 0.47, 1.0, 0.66));
  fill(RED, box(0.52, 0.52, 0.66, 0.66));
  write('ARCTIC', { at: [0.83, 0.61], size: 0.075, color: '#fff', font: '700' });
  write('POWERSTAGE', { at: [0.83, 0.545], size: 0.04, color: '#fff', font: '600' });
  write('69', { at: [0.59, 0.59], size: 0.1, color: '#fff', font: '800' });
  write('Mobil 1', { at: [-1.02, 0.65], size: 0.055, color: isLeft ? '#15161a' : '#fff', font: '800' });

  fill(BLACK, box(-0.11, 0.82, 0, 1.14));
  for (const pane of [FRONT_WINDOW, REAR_WINDOW]) {
    fill(BLACK, grow(pane, 0.03));
    cut(pane);
  }
  fill('#17191d', [[-0.2, 0.68], [-0.36, 0.8], [-0.62, 0.79], [-0.6, 0.71]]);
  fill('#050506', [[-0.34, 0.52], [-0.38, 0.58], [-0.55, 0.57], [-0.52, 0.51]]);
  fill('#050506', [[-0.02, 0.695], [0.16, 0.695], [0.18, 0.73], [0, 0.735]]);

  context.strokeStyle = 'rgba(20,22,26,0.7)';
  context.lineWidth = 2.5;
  const seam: Outline = [[1.08, 0.74], [1.12, 0.4], [1.08, 0.08], [0.0, 0.06], [-0.13, 0.3], [-0.12, 0.6], [-0.04, 0.81]];
  const view = isLeft ? VIEWS.left : VIEWS.right;
  context.beginPath();
  for (const [z, y] of seam) {
    const [across, up] = view.place(0, y, z);
    context.lineTo(view.x + across * SCALE, view.y + 632 - up * SCALE);
  }
  context.stroke();
  fill(BLACK, FLANK_LAMP_HOUSING);
  cut(box(-1.75, -0.05, -1.2, 0.185));
  for (const { z, y, radius } of WHEEL_ARCHES) {
    fill(BLACK, circle([z, y], radius + 0.018));
    cut(circle([z, y], radius));
    cut(box(z - radius, -0.05, z + radius, y));
  }
};

const paintTop = ({ fill, cut, write }: Brush) => {
  fill(WHITE, box(-0.95, -1.75, 0.95, 2.45));
  fill(BLACK, [[0.95, 2.45], [0.95, 1.0], [0.68, 1.0], [0.64, 1.5], [0.5, 1.95], [0.36, 2.45]]);
  fill(RED, [[-0.95, 2.45], [-0.95, 1.95], [-0.5, 1.95], [-0.36, 1.87], [0.3, 1.87], [0.3, 2.15], [0.12, 2.45]]);
  fill(RED, box(-0.3, 1.5, 0.3, 1.7));
  write('POWERSTAGE', { at: [0, 1.6], size: 0.08, color: '#fff', font: '800' });
  write('DENSO', { at: [0, 1.775], size: 0.14, color: RED });

  const screen: Outline = [[-0.7, 1.08], [-0.55, 1.33], [-0.3, 1.46], [0, 1.5], [0.3, 1.46], [0.55, 1.33], [0.7, 1.08], [0.535, 0.74], [0.3, 0.71], [0, 0.7], [-0.3, 0.71], [-0.535, 0.74]];
  fill(BLACK, grow(screen, 0.07));
  cut(screen);
  fill(RED, [[-0.62, 0.66], [-0.62, 0.22], [0.3, 0.22], [0.3, 0.66]]);
  fill(RED, [[0.42, 0.1], [0.7, 0.1], [0.7, -1.1], [0.42, -1.1]]);
  fill(BLACK, [[-0.7, 0.1], [-0.56, 0.1], [-0.56, -1.1], [-0.7, -1.1]]);
  fill('#f4f4f4', box(-0.2, -0.38, 0.2, 0.05));
  write('69', { at: [0, -0.16], size: 0.32, color: '#111', font: '800' });
  const hatch: Outline = [[-0.5, -0.93], [0.5, -0.93], [0.56, -1.33], [-0.56, -1.33]];
  fill(BLACK, box(-0.95, -1.75, 0.95, -0.9));
  cut(hatch);
  for (const side of [1, -1]) {
    const vent: Outline = [[0.36, 1.53], [0.6, 1.36], [0.6, 1.58], [0.46, 1.7]];
    const placed = side > 0 ? vent : mirror(vent);
    fill('#08090a', placed);
    for (let slat = 0; slat < 4; slat++) fill('#2b2e33', box(side * 0.44, 1.47 + slat * 0.05, side * 0.58, 1.48 + slat * 0.05));
  }
};

const LOWER_GRILLE: Outline = [[-0.55, 0.335], [0.55, 0.335], [0.5, 0.2], [0.42, 0.075], [-0.42, 0.075], [-0.5, 0.2]];
const HEADLIGHT: Outline = [[0.415, 0.525], [0.57, 0.6], [0.72, 0.665], [0.78, 0.66], [0.785, 0.55], [0.7, 0.505], [0.53, 0.475]];

const paintFront = ({ fill, cut, write }: Brush) => {
  fill(WHITE, box(-0.95, -0.05, 0.95, 1.2));
  fill(BLACK, [[0.6, -0.05], [0.56, 0.42], [0.4, 0.55], [0.36, 1.2], [0.95, 1.2], [0.95, -0.05]]);
  fill(RED, [[-0.95, -0.05], [-0.95, 0.42], [-0.7, 0.44], [-0.36, 0.52], [-0.36, 0.67], [0.3, 0.67], [0.24, 0.45], [0.1, 0.33], [0.1, -0.05]]);
  fill(BLACK, [[-0.42, 0.495], [-0.12, 0.475], [0.12, 0.475], [0.42, 0.495], [0.42, 0.455], [0.12, 0.44], [-0.12, 0.44], [-0.42, 0.455]]);
  fill('#0c4a9a', box(-0.5, 0.36, -0.2, 0.42));
  fill('#0c4a9a', box(0.2, 0.36, 0.5, 0.42));
  for (const x of [-0.35, 0.35]) write('CCI', { at: [x, 0.39], size: 0.05, color: '#fff', font: '600' });
  fill(BLACK, grow(LOWER_GRILLE, 0.025));
  cut(LOWER_GRILLE);
  for (const side of [1, -1]) {
    const lamp = side > 0 ? HEADLIGHT : mirror(HEADLIGHT);
    fill('#050607', grow(lamp, 0.012));
    fill('#1d2126', lamp);
    fill('#4b525c', [[side * 0.55, 0.51], [side * 0.6, 0.575], [side * 0.7, 0.615], [side * 0.735, 0.6], [side * 0.735, 0.555], [side * 0.68, 0.53]]);
    for (const x of [0.595, 0.67]) fill('#a9b4c2', box(side * x, 0.535, side * (x + 0.045), 0.575));
    fill('#d5dde8', [[side * 0.43, 0.522], [side * 0.535, 0.483], [side * 0.7, 0.513], [side * 0.775, 0.553], [side * 0.765, 0.556], [side * 0.695, 0.521], [side * 0.535, 0.491]]);
    fill('#e8b800', box(side * 0.6, 0.385, side * 0.8, 0.43));
    write('PIRELLI', { at: [side * 0.7, 0.408], size: 0.036, color: RED, font: '800' });
  }
};

const paintRear = ({ fill, cut, write }: Brush) => {
  fill(BLACK, box(-0.95, -0.05, 0.95, 1.2));
  fill(RED, [[0.95, -0.05], [0.95, 0.8], [0.4, 0.78], [0.4, 0.42], [0.52, 0.42], [0.52, -0.05]]);
  fill(WHITE, [[-0.4, 0.735], [-0.52, 0.665], [-0.55, 0.62], [-0.52, 0.42], [0.42, 0.42], [0.36, 0.7], [0.28, 0.735]]);
  fill(WHITE, [[0.52, 0.32], [0.72, 0.2], [0.52, 0.2]]);
  fill(WHITE, box(-0.6, 0.2, -0.575, 0.47));
  fill(BLACK, [[-0.72, 0.77], [-0.52, 0.665], [-0.4, 0.745], [0.28, 0.745], [0.4, 0.71], [0.52, 0.665], [0.72, 0.77], [0.6, 0.96], [-0.6, 0.96]]);
  fill(BLACK, box(-0.95, -0.05, 0.95, 0.2));
  const opening: Outline = [[-0.56, 0.425], [0.56, 0.425], [0.54, 0.29], [0.48, 0.235], [-0.48, 0.235], [-0.54, 0.29]];
  fill(BLACK, grow(opening, 0.012));
  cut(opening);
  write('69', { at: [0, 0.64], size: 0.12, color: '#111', font: '800' });
  write('TOYOTA GAZOO Racing', { at: [-0.06, 0.535], size: 0.05, color: '#15161a' });
  write('GR YARIS', { at: [-0.4, 0.8], size: 0.034, color: '#c9ccd1' });
  for (const side of [1, -1]) {
    fill(BLACK, [[side * 0.5, 0.9], [side * 0.8, 0.9], [side * 0.8, 0.7], [side * 0.66, 0.655], [side * 0.5, 0.655]]);
    cut([[side * 0.6, -0.05], [side * 0.6, 0.185], [side * 0.95, 0.185], [side * 0.95, -0.05]]);
    fill('#e8b800', box(side * 0.68, 0.36, side * 0.84, 0.41));
    write('PIRELLI', { at: [side * 0.76, 0.385], size: 0.032, color: RED, font: '800' });
    for (const y of [0.742, 0.776]) fill('#8f979f', [[side * 0.535, y], [side * 0.6, y], [side * 0.615, y + 0.026], [side * 0.535, y + 0.026]]);
  }
};

const TAIL_LAMP: Outline = [[0.53, 0.85], [0.8, 0.85], [0.8, 0.74], [0.69, 0.71], [0.63, 0.683], [0.53, 0.68], [0.53, 0.72], [0.6, 0.724], [0.632, 0.75], [0.648, 0.79], [0.65, 0.815], [0.53, 0.82]];
const TAIL_LAMP_CORE: Outline = [[0.54, 0.842], [0.69, 0.842], [0.678, 0.775], [0.65, 0.718], [0.61, 0.698], [0.54, 0.694], [0.54, 0.705], [0.605, 0.709], [0.64, 0.73], [0.662, 0.78], [0.67, 0.832], [0.54, 0.832]];
const FLANK_LAMP: Outline = [[-1.01, 0.815], [-1.2, 0.842], [-1.45, 0.85], [-1.45, 0.685], [-1.34, 0.71], [-1.23, 0.79]];
const FLANK_LAMP_CORE: Outline = [[-1.12, 0.822], [-1.25, 0.836], [-1.45, 0.84], [-1.45, 0.815], [-1.27, 0.818]];
const FLANK_LAMP_HOUSING: Outline = [[-0.885, 0.785], [-1.05, 0.835], [-1.25, 0.875], [-1.45, 0.885], [-1.45, 0.65], [-1.32, 0.675], [-1.18, 0.755], [-1.02, 0.765]];

const paintLamps = (context: CanvasRenderingContext2D, colors: { lens: string; core: string }) => {
  const rear = brushFor(context, 'rear');
  const flanks = [brushFor(context, 'left'), brushFor(context, 'right')];
  for (const place of [(outline: Outline) => outline, mirror]) {
    rear.fill(colors.lens, place(TAIL_LAMP));
    rear.fill(colors.core, place(TAIL_LAMP_CORE));
  }
  for (const flank of flanks) {
    flank.fill(colors.lens, FLANK_LAMP);
    flank.fill(colors.core, FLANK_LAMP_CORE);
  }
};

const createSheet = () => {
  const canvas = document.createElement('canvas');
  canvas.width = WIDTH;
  canvas.height = HEIGHT;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  return { canvas, context };
};

export const paintLivery = () => {
  const paint = createSheet();
  paintFlank(brushFor(paint.context, 'left'), true);
  paintFlank(brushFor(paint.context, 'right'), false);
  paintTop(brushFor(paint.context, 'top'));
  paintFront(brushFor(paint.context, 'front'));
  paintRear(brushFor(paint.context, 'rear'));
  paintLamps(paint.context, { lens: '#8c0508', core: '#c4100c' });

  const glow = createSheet();
  glow.context.fillStyle = '#000';
  glow.context.fillRect(0, 0, WIDTH, HEIGHT);
  paintLamps(glow.context, { lens: '#2c2c2c', core: '#b0b0b0' });
  return { map: new Texture(paint.canvas, { isSrgb: true, anisotropy: 8 }), glow: new Texture(glow.canvas, { anisotropy: 4 }) };
};
