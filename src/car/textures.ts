import { CanvasTexture, NoColorSpace, RepeatWrapping, SRGBColorSpace } from 'three';

export type Projection = 'left' | 'right' | 'top' | 'front' | 'rear';

type Draw = CanvasRenderingContext2D;

const PAINT = '#17191c';
const RED = '#d8141c';
const WHITE = '#e9ebed';

export const bounds: Record<Projection, (x: number, y: number, z: number) => [number, number]> = {
  left: (_x, y, z) => [(2.3 - z) / 4.6, y / 1.5],
  right: (_x, y, z) => [(z + 2.3) / 4.6, y / 1.5],
  top: (x, _y, z) => [(x + 1) / 2, 1 - (z + 2.3) / 4.6],
  front: (x, y) => [(x + 1) / 2, y / 1.5],
  rear: (x, y) => [(1 - x) / 2, y / 1.5],
};

const texture = (width: number, height: number, draw: (g: Draw) => void) => {
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  draw(canvas.getContext('2d')!);
  const result = new CanvasTexture(canvas);
  result.colorSpace = SRGBColorSpace;
  result.anisotropy = 8;
  return result;
};

type Label = { text: string; u: number; v: number; height: number; colour?: string; turn?: number; font?: string; box?: string; maxWidth?: number };

const makeLabel = (g: Draw, ppx: number, ppy: number) => ({ text, u, v, height, colour = WHITE, turn = 0, font = '700', box, maxWidth }: Label) => {
  g.save();
  g.translate(u, v);
  g.scale(ppx / 100, ppy / 100);
  g.rotate(turn);
  g.font = font + ' ' + height * 100 + 'px Arial, Helvetica, sans-serif';
  g.textAlign = 'center';
  g.textBaseline = 'middle';
  const width = Math.min(g.measureText(text).width, (maxWidth ?? 9) * 100);
  if (box) {
    g.fillStyle = box;
    g.fillRect(-width / 2 - height * 18, -height * 62, width + height * 36, height * 124);
  }
  g.fillStyle = colour;
  g.fillText(text, 0, 0, (maxWidth ?? 9) * 100);
  g.restore();
};

const poly = (g: Draw, colour: string, points: [number, number][], map: (a: number, b: number) => [number, number]) => {
  g.fillStyle = colour;
  g.beginPath();
  points.forEach(([a, b], i) => (i ? g.lineTo(...map(a, b)) : g.moveTo(...map(a, b))));
  g.closePath();
  g.fill();
};

const line = (g: Draw, width: number, points: [number, number][], map: (a: number, b: number) => [number, number]) => {
  g.strokeStyle = 'rgba(0,0,0,0.85)';
  g.lineWidth = width;
  g.beginPath();
  points.forEach(([a, b], i) => (i ? g.lineTo(...map(a, b)) : g.moveTo(...map(a, b))));
  g.stroke();
  g.strokeStyle = 'rgba(255,255,255,0.12)';
  g.lineWidth = width * 0.5;
  g.translate(width, width);
  g.stroke();
  g.translate(-width, -width);
};

const spray = (g: Draw, width: number, height: number, from: number, strength: number) => {
  const fade = g.createLinearGradient(0, from, 0, height);
  fade.addColorStop(0, 'rgba(215,222,230,0)');
  fade.addColorStop(1, 'rgba(215,222,230,' + strength + ')');
  g.fillStyle = fade;
  g.fillRect(0, from, width, height - from);
  Array.from({ length: 9000 }, (_, i) => {
    const t = Math.abs(Math.sin(i * 12.9898) * 43758.5453) % 1;
    const s = Math.abs(Math.sin(i * 78.233) * 12515.873) % 1;
    g.fillStyle = 'rgba(228,234,240,' + 0.55 * s * strength + ')';
    g.beginPath();
    g.arc(t * width, height - (height - from) * s * s, 0.6 + 2.2 * ((t * 7) % 1) * s, 0, 7);
    g.fill();
  });
};

const sideTexture = (side: 'left' | 'right') =>
  texture(2048, 1024, (g) => {
    const at = (z: number, y: number): [number, number] => {
      const [u, v] = bounds[side](0, y, z);
      return [u * 2048, (1 - v) * 1024];
    };
    const label = makeLabel(g, 2048 / 4.6, 1024 / 1.5);
    const text = (z: number, y: number, rest: Omit<Label, 'u' | 'v'>) => label({ ...rest, u: at(z, y)[0], v: at(z, y)[1] });
    g.fillStyle = PAINT;
    g.fillRect(0, 0, 2048, 1024);

    poly(g, RED, [[-0.55, 0.62], [-0.95, 0.62], [-1.62, 1.12], [-1.28, 1.17], [-0.9, 0.98], [-0.62, 1.05]], at);
    poly(g, '#8e0f16', [[-0.75, 0.45], [-1.0, 0.45], [-1.2, 0.72], [-0.92, 0.72]], at);
    poly(g, RED, [[-1.5, 0.86], [-2.1, 0.98], [-2.1, 0.9], [-1.62, 0.8]], at);
    const [gu, gv] = at(-0.4, 0.62);
    g.save();
    g.translate(gu, gv);
    g.transform(1, 0, -0.5, 1, 0, 0);
    g.font = '900 100px Arial, Helvetica, sans-serif';
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    g.scale((1.25 * 2048) / 4.6 / g.measureText('GR').width, (0.47 * 1024) / 1.5 / 72);
    g.lineWidth = 7;
    g.strokeStyle = WHITE;
    g.textAlign = 'left';
    const full = g.measureText('GR').width;
    const gw = g.measureText('G').width;
    g.fillStyle = WHITE;
    g.strokeText('G', -full / 2, 0);
    g.fillText('G', -full / 2, 0);
    g.fillText('R', -full / 2 + gw, 0);
    g.strokeText('R', -full / 2 + gw, 0);
    g.restore();

    flankSeams.forEach((seam) => line(g, 3, seam, at));

    const [hx, hy] = at(-0.95, 0.96);
    g.save();
    g.beginPath();
    g.ellipse(hx, hy, 55, 30, side === 'left' ? 0.25 : -0.25, 0, 7);
    g.clip();
    g.fillStyle = '#08090a';
    g.fillRect(hx - 120, hy - 70, 240, 140);
    g.strokeStyle = '#4a4d52';
    g.lineWidth = 3;
    Array.from({ length: 120 }, (_, i) => {
      g.beginPath();
      g.arc(hx - 110 + (i % 12) * 20 + (Math.floor(i / 12) % 2) * 10, hy - 75 + Math.floor(i / 12) * 17, 10, 0, 6.3);
      g.stroke();
    });
    g.restore();

    poly(g, '#f4f5f6', [[0.7, 0.72], [0.18, 0.72], [0.18, 0.92], [0.7, 0.92]], at);
    g.shadowColor = '#000';
    g.shadowBlur = 8;
    text(side === 'left' ? 0.54 : 0.34, 0.82, { text: '33', height: 0.17, colour: '#f6c400', font: '900' });
    g.shadowBlur = 0;
    text(side === 'left' ? 0.3 : 0.58, 0.82, { text: 'WRC', height: 0.06, colour: '#111', font: 'italic 900' });
    text(0.44, 0.695, { text: 'FIA World Rally Championship', height: 0.036, box: RED });
    const [dx, dy] = at(-0.3, 0.86);
    g.fillStyle = '#030304';
    g.beginPath();
    g.roundRect(dx - 34, dy - 16, 68, 32, 14);
    g.fill();
    text(0.45, 0.56, { text: 'CCi', height: 0.14, colour: RED });
    text(0.42, 0.41, { text: '[ FIT-EASY ]', height: 0.085, font: '900' });
    text(0.05, 0.27, { text: 'GR TOYOTA GAZOO Racing', height: 0.06, font: 'italic 700' });
    text(-1.52, 1.1, { text: 'NISULA', height: 0.06 });
    text(-1.52, 1.18, { text: 'IBC', height: 0.06 });
    text(-1.5, 1.02, { text: 'Microsoft', height: 0.052 });
    text(-1.68, 0.64, { text: 'ENDLESS', height: 0.065, font: 'italic 900' });
    text(0.99, 0.79, { text: 'PIAA', height: 0.05, font: '900' });
    text(1.93, 0.45, { text: 'OMP', height: 0.07, box: '#000' });
    text(1.8, 0.58, { text: 'PIRELLI', height: 0.06, colour: '#c8101a', box: '#f5d20a', font: 'italic 900' });
    text(-1.78, 0.52, { text: 'PIRELLI', height: 0.06, colour: '#c8101a', box: '#f5d20a', font: 'italic 900' });
    spray(g, 2048, 1024, at(0, 0.62)[1], 0.34);
  });

const topTexture = () =>
  texture(1024, 2048, (g) => {
    const at = (x: number, z: number): [number, number] => [((x + 1) / 2) * 1024, ((z + 2.3) / 4.6) * 2048];
    const label = makeLabel(g, 512, 2048 / 4.6);
    const text = (x: number, z: number, rest: Omit<Label, 'u' | 'v'>) => label({ ...rest, u: at(x, z)[0], v: at(x, z)[1] });
    g.fillStyle = PAINT;
    g.fillRect(0, 0, 1024, 2048);
    poly(g, RED, [[0.36, 0.98], [0.66, 0.98], [0.46, 1.27], [0.38, 1.27], [0.45, 1.08]], at);
    text(-0.17, 1.14, { text: 'G', height: 0.42, font: 'italic 900' });
    text(0.16, 1.14, { text: 'R', height: 0.42, font: 'italic 900', colour: RED });
    poly(g, WHITE, [[-0.62, 1.28], [-0.28, 1.0], [-0.02, 0.98], [-0.3, 1.1], [-0.5, 1.3]], at);
    text(0, 1.45, { text: 'DENSO', height: 0.17, colour: RED, font: 'italic 900' });
    text(0, 1.66, { text: '[ FIT-EASY ]', height: 0.1, font: '900' });
    text(-0.858, 1.33, { text: 'Panasonic', height: 0.125, turn: Math.PI / 2 });
    text(0.858, 1.33, { text: 'Panasonic', height: 0.125, turn: -Math.PI / 2 });
    text(0, -0.55, { text: '33', height: 0.4, font: '900', turn: Math.PI });
    poly(g, RED, [[-0.62, -0.9], [-0.3, -0.9], [-0.05, -1.3], [-0.45, -1.3]], at);
    line(g, 3, [[-0.66, 0.9], [-0.62, 1.55], [-0.45, 2.0], [0.45, 2.0], [0.62, 1.55], [0.66, 0.9]], at);
    text(-0.45, 1.83, { text: 'FIT-EASY', height: 0.045, turn: 0.7 });
    text(0.45, 1.83, { text: 'FIT-EASY', height: 0.045, turn: -0.7 });
  });

const frontTexture = () =>
  texture(1024, 768, (g) => {
    const label = makeLabel(g, 512, 512);
    const text = (x: number, y: number, rest: Omit<Label, 'u' | 'v'>) => label({ ...rest, u: ((x + 1) / 2) * 1024, v: (1 - y / 1.5) * 768 });
    g.fillStyle = PAINT;
    g.fillRect(0, 0, 1024, 768);
    text(-0.34, 0.535, { text: 'CCi', height: 0.11 });
    text(0.34, 0.535, { text: 'CCi', height: 0.11 });
    text(-0.575, 0.53, { text: 'HANKOOK', height: 0.04, colour: '#111', box: WHITE, font: 'italic 900' });
    text(0.575, 0.53, { text: 'HANKOOK', height: 0.04, colour: '#111', box: WHITE, font: 'italic 900' });
    spray(g, 1024, 768, 560, 0.3);
  });

const rearTexture = () =>
  texture(2048, 1536, (g) => {
    const label = makeLabel(g, 1024, 1024);
    const at = (x: number, y: number): [number, number] => [((1 - x) / 2) * 2048, (1 - y / 1.5) * 1536];
    const text = (x: number, y: number, rest: Omit<Label, 'u' | 'v'>) => label({ ...rest, u: at(x, y)[0], v: at(x, y)[1] });
    g.fillStyle = PAINT;
    g.fillRect(0, 0, 2048, 1536);
    text(0.6, 0.71, { text: 'CCi', height: 0.12 });
    text(-0.6, 0.71, { text: 'CCi', height: 0.12 });
    text(0, 0.765, { text: 'Mobil 1', height: 0.085, font: '900' });
    text(0, 0.675, { text: 'NISULA', height: 0.06 });
    text(0, 0.63, { text: 'FOREST.COM', height: 0.034, colour: RED });
    text(0.3, 0.7, { text: 'TGR-WRT', height: 0.038, font: 'italic 700' });
    text(-0.3, 0.7, { text: 'GR YARIS', height: 0.044, font: 'italic 900' });
    text(0.77, 0.5, { text: 'PIRELLI', height: 0.065, colour: '#c8101a', box: '#f5d20a', font: 'italic 900' });
    text(-0.77, 0.5, { text: 'PIRELLI', height: 0.065, colour: '#c8101a', box: '#f5d20a', font: 'italic 900' });
    poly(g, RED, [[0.43, 0.44], [0.4, 0.47], [0.37, 0.43], [0.35, 0.45], [0.34, 0.38], [0.41, 0.385], [0.39, 0.405]], at);
    g.strokeStyle = 'rgba(0,0,0,0.9)';
    g.lineWidth = 6;
    g.beginPath();
    g.roundRect(at(0.5, 0.87)[0], at(0.5, 0.87)[1], 1024, 280, 40);
    g.stroke();
    spray(g, 2048, 1536, at(0, 0.85)[1], 0.42);
  });

export const createLivery = (): Record<Projection, CanvasTexture> => ({
  left: sideTexture('left'),
  right: sideTexture('right'),
  top: topTexture(),
  front: frontTexture(),
  rear: rearTexture(),
});

const relief = (width: number, height: number, toUv: (a: number, b: number) => [number, number], seams: [number, number][][]) => {
  const result = texture(width, height, (g) => {
    g.fillStyle = '#808080';
    g.fillRect(0, 0, width, height);
    const at = ([a, b]: [number, number]): [number, number] => {
      const [u, v] = toUv(a, b);
      return [u * width, (1 - v) * height];
    };
    g.lineJoin = g.lineCap = 'round';
    seams.forEach((seam) => {
      g.strokeStyle = '#202020';
      g.lineWidth = 4;
      g.beginPath();
      seam.forEach((point, i) => (i ? g.lineTo(...at(point)) : g.moveTo(...at(point))));
      g.stroke();
      seam.slice(1).forEach(([a, b], i) => {
        const [pa, pb] = seam[i];
        const count = Math.floor(Math.hypot(a - pa, b - pb) / 0.13);
        Array.from({ length: count }, (_, n) => {
          const [x, y] = at([pa + ((a - pa) * (n + 0.5)) / count, pb + ((b - pb) * (n + 0.5)) / count]);
          g.fillStyle = '#f0f0f0';
          g.beginPath();
          g.arc(x, y + 11, 3.5, 0, 7);
          g.fill();
        });
      });
    });
  });
  result.colorSpace = NoColorSpace;
  return result;
};

const flankSeams: [number, number][][] = [
  [[0.78, 0.28], [0.78, 0.74], [0.74, 0.95], [0.3, 1.29], [-0.45, 1.31], [-0.55, 0.98], [-0.52, 0.28], [0.78, 0.28]],
  [[0.86, 0.3], [0.86, 0.72], [1.02, 0.86], [1.6, 0.86], [1.9, 0.66], [2.0, 0.3]],
  [[-0.82, 0.3], [-0.84, 0.72], [-1.02, 0.9], [-1.55, 0.92], [-1.95, 0.75]],
];

export const createRelief = (): Record<Projection, CanvasTexture> => ({
  left: relief(2048, 1024, (z, y) => bounds.left(0, y, z), flankSeams),
  right: relief(2048, 1024, (z, y) => bounds.right(0, y, z), flankSeams),
  top: relief(1024, 2048, (x, z) => bounds.top(x, 0, z), [
    [[-0.66, 0.9], [-0.62, 1.55], [-0.45, 1.98], [0.45, 1.98], [0.62, 1.55], [0.66, 0.9]],
    [[-0.55, -1.55], [0.55, -1.55]],
    [[-0.55, 0.22], [0.55, 0.22]],
  ]),
  front: relief(1024, 768, (x, y) => bounds.front(x, y, 0), [[[-0.66, 0.5], [0.66, 0.5]]]),
  rear: relief(2048, 1536, (x, y) => bounds.rear(x, y, 0), [
    [[-0.5, 0.8], [-0.5, 0.64], [0.5, 0.64], [0.5, 0.8]],
    [[-0.78, 0.6], [0.78, 0.6]],
  ]),
});

export const carbonTexture = () => {
  const result = texture(256, 256, (g) => {
    Array.from({ length: 256 }, (_, i) => {
      const x = i % 16;
      const y = Math.floor(i / 16);
      const warp = (x + y) % 4 < 2;
      const shade = g.createLinearGradient(x * 16, y * 16, x * 16 + (warp ? 16 : 0), y * 16 + (warp ? 0 : 16));
      shade.addColorStop(0, '#0b0c0e');
      shade.addColorStop(0.5, warp ? '#3a3e44' : '#22252a');
      shade.addColorStop(1, '#0b0c0e');
      g.fillStyle = shade;
      g.fillRect(x * 16, y * 16, 16, 16);
    });
  });
  result.wrapS = result.wrapT = RepeatWrapping;
  result.repeat.set(5, 5);
  return result;
};

export const meshTexture = () => {
  const result = texture(128, 128, (g) => {
    g.fillStyle = '#020203';
    g.fillRect(0, 0, 128, 128);
    g.strokeStyle = '#4b5056';
    g.lineWidth = 2.5;
    Array.from({ length: 17 }, (_, i) => {
      g.beginPath();
      g.moveTo(i * 16 - 128, 0);
      g.lineTo(i * 16, 128);
      g.moveTo(i * 16, 0);
      g.lineTo(i * 16 - 128, 128);
      g.stroke();
    });
  });
  result.wrapS = result.wrapT = RepeatWrapping;
  result.repeat.set(12, 4);
  return result;
};

type Word = { word: string; width: number; height: number; background: string; font: string };

export const wordTexture = ({ word, width, height, background, font }: Word) =>
  texture(width, height, (g) => {
    g.fillStyle = background;
    g.fillRect(0, 0, width, height);
    g.fillStyle = WHITE;
    g.font = font + ' ' + height * 0.66 + 'px Arial, Helvetica, sans-serif';
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    g.fillText(word, width / 2, height * 0.53, width * 0.94);
  });

export const sidewallTexture = () =>
  texture(1024, 1024, (g) => {
    g.fillStyle = '#e8c515';
    g.font = 'italic 900 62px Arial, Helvetica, sans-serif';
    g.textAlign = 'center';
    ([['PIRELLI', 0], ['SOTTOZERO', Math.PI]] as const).forEach(([word, start]) => {
      [...word].forEach((letter, i) => {
        g.save();
        g.translate(512, 512);
        g.rotate(start + (i - (word.length - 1) / 2) * 0.115);
        g.fillText(letter, 0, -418);
        g.restore();
      });
    });
  });
