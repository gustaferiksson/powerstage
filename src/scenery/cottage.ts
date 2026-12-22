import {
  BoxGeometry,
  type BufferGeometry,
  ExtrudeGeometry,
  Group,
  Mesh,
  MeshStandardMaterial,
  PlaneGeometry,
  Shape,
  type Texture,
} from 'three';
import { mergeGeometries, toCreasedNormals } from 'three/addons/utils/BufferGeometryUtils.js';
import { noise, roadRow } from '../road';
import { randomFrom, type TreeCollider } from '../trees';
import { paintTexture, projectMetreUvs, type Site } from './shared';

const WIDTH = 8.2;
const DEPTH = 5.6;
const WALL = 2.75;
const RISE = 2.5;
const EAVE = 0.4;
const PITCH = Math.atan(RISE / (DEPTH / 2));

const paintBoards = (context: CanvasRenderingContext2D) => {
  const random = randomFrom(3);
  const board = 1024 / 12;
  for (let column = 0; column < 12; column++) {
    const x = column * board;
    const tone = 0.86 + random() * 0.2;
    context.fillStyle = `rgb(${112 * tone},${39 * tone},${29 * tone})`;
    context.fillRect(x, 0, board, 1024);
    for (let fibre = 0; fibre < 90; fibre++) {
      const isDark = random() < 0.6;
      context.fillStyle = isDark ? 'rgba(50,14,10,0.13)' : 'rgba(190,90,70,0.1)';
      context.fillRect(x + random() * board, random() * 1200 - 180, 1 + random() * 2, 100 + random() * 500);
    }
    context.fillStyle = 'rgba(22,6,4,0.75)';
    context.fillRect(x + board * 0.66, 0, 4, 1024);
    context.fillRect(x + board - 4, 0, 4, 1024);
    context.fillStyle = 'rgba(200,95,75,0.22)';
    context.fillRect(x + board * 0.66 + 4, 0, 3, 1024);
  }
};

const paintBoardRelief = (context: CanvasRenderingContext2D) => {
  const board = 1024 / 12;
  context.fillStyle = '#777';
  context.fillRect(0, 0, 1024, 1024);
  for (let column = 0; column < 12; column++) {
    context.fillStyle = '#eee';
    context.fillRect(column * board + board * 0.66 + 2, 0, board * 0.34 - 4, 1024);
  }
};

const paintPane = (context: CanvasRenderingContext2D) => {
  const glow = context.createRadialGradient(128, 150, 10, 128, 130, 190);
  glow.addColorStop(0, '#ffc878');
  glow.addColorStop(0.5, '#a8662c');
  glow.addColorStop(1, '#2a1a10');
  context.fillStyle = glow;
  context.fillRect(0, 0, 256, 256);
  for (const side of [0, 1]) {
    for (let fold = 0; fold < 6; fold++) {
      const x = side * 256 + (1 - side * 2) * fold * 9;
      context.fillStyle = fold % 2 === 0 ? 'rgba(236,220,196,0.8)' : 'rgba(196,172,140,0.8)';
      context.fillRect(x - side * 9, 0, 9, 256);
    }
  }
  context.fillStyle = '#3a2413';
  context.fillRect(70, 226, 116, 14);
  for (let candle = -3; candle <= 3; candle++) {
    const x = 128 + candle * 16;
    const y = 168 + Math.abs(candle) * 13;
    context.fillStyle = '#efe6d2';
    context.fillRect(x - 3, y, 6, 226 - y);
    const flame = context.createRadialGradient(x, y - 5, 1, x, y - 5, 11);
    flame.addColorStop(0, '#fffbe6');
    flame.addColorStop(1, 'rgba(255,214,130,0)');
    context.fillStyle = flame;
    context.fillRect(x - 12, y - 17, 24, 24);
  }
};

const paintMasonry = (context: CanvasRenderingContext2D) => {
  const random = randomFrom(8);
  context.fillStyle = '#8d8780';
  context.fillRect(0, 0, 512, 512);
  for (let course = 0; course < 13; course++) {
    for (let brick = -1; brick < 5; brick++) {
      const tone = 0.8 + random() * 0.35;
      context.fillStyle = `rgb(${122 * tone},${74 * tone},${60 * tone})`;
      context.fillRect(brick * 128 + (course % 2) * 64 + 4, course * 39.4 + 3, 120, 33);
    }
  }
};

const box = (width: number, height: number, depth: number, x: number, y: number, z: number) => {
  const geometry = new BoxGeometry(width, height, depth).toNonIndexed();
  geometry.translate(x, y, z);
  return geometry;
};

const extrudeAlongRidge = (shape: Shape, length: number, options: { steps: number; bevel: number }) => {
  const geometry = new ExtrudeGeometry(shape, {
    depth: length,
    steps: options.steps,
    bevelEnabled: options.bevel > 0,
    bevelSize: options.bevel,
    bevelThickness: options.bevel,
    bevelOffset: -options.bevel,
    bevelSegments: 5,
  });
  geometry.translate(0, 0, -length / 2);
  geometry.rotateY(Math.PI / 2);
  return geometry;
};

const drapeSnow = () => {
  const halfSpan = DEPTH / 2 + EAVE + 0.1;
  const top: [number, number][] = [];
  const bottom: [number, number][] = [];
  for (let step = 0; step <= 36; step++) {
    const across = (step / 36) * 2 - 1;
    const ridge = Math.sqrt(across * across + 0.012);
    const surface = WALL + RISE - (Math.abs(across) * halfSpan * RISE) / (DEPTH / 2) + 0.06;
    const rounded = WALL + RISE - (ridge * halfSpan * RISE) / (DEPTH / 2) + 0.06;
    bottom.push([across * halfSpan, surface]);
    top.push([across * halfSpan, rounded + 0.12 + 0.46 * (1 - Math.abs(across) ** 9) ** 0.5]);
  }
  const shape = new Shape();
  bottom.forEach(([x, y], step) => (step === 0 ? shape.moveTo(x, y) : shape.lineTo(x, y)));
  for (const [x, y] of top.reverse()) shape.lineTo(x, y);
  shape.closePath();

  const geometry = extrudeAlongRidge(shape, WIDTH + 0.75, { steps: 44, bevel: 0.1 });
  const { position } = geometry.attributes;
  for (let vertex = 0; vertex < position.count; vertex++) {
    const x = position.getX(vertex);
    const z = position.getZ(vertex);
    const droop = Math.max(0, Math.abs(z) - DEPTH / 2) * 0.35;
    position.setY(vertex, position.getY(vertex) + 0.09 * noise(x * 0.8, z * 0.8 + 3) + 0.03 * noise(x * 2.7, z * 2.7) - droop * (0.5 + 0.5 * noise(x * 1.1, 9)));
    position.setZ(vertex, z + Math.sign(z) * droop * 0.5 * noise(x * 1.3, 4));
  }
  return toCreasedNormals(geometry, 0.8);
};

const buildWindow = (x: number, y: number) => {
  const front = DEPTH / 2;
  const trim = [
    box(1.24, 0.13, 0.07, x, y + 0.67, front + 0.03),
    box(1.24, 0.13, 0.09, x, y - 0.67, front + 0.04),
    box(0.13, 1.24, 0.07, x - 0.555, y, front + 0.03),
    box(0.13, 1.24, 0.07, x + 0.555, y, front + 0.03),
    box(0.06, 1.24, 0.05, x, y, front + 0.025),
    box(0.98, 0.045, 0.04, x, y + 0.24, front + 0.02),
  ];
  const pane = new PlaneGeometry(1.0, 1.22).toNonIndexed();
  pane.translate(x, y, front + 0.012);
  const sill = box(1.22, 0.07, 0.13, x, y - 0.575, front + 0.075);
  return { trim, pane, sill };
};

const buildGableTrim = () => {
  const slope = DEPTH / 2 / Math.cos(PITCH) + EAVE / Math.cos(PITCH) + 0.05;
  return [-1, 1].flatMap((end) =>
    [-1, 1].map((side) => {
      const plank = new BoxGeometry(0.05, 0.2, slope).toNonIndexed();
      plank.translate(0, 0, (side * slope) / 2);
      plank.rotateX(side * PITCH);
      plank.translate(end * (WIDTH / 2 + 0.4), WALL + RISE - 0.03, 0);
      return plank;
    }),
  );
};

export const createCottages = (grain: Texture) => {
  const gable = new Shape();
  gable.moveTo(-DEPTH / 2, 0);
  gable.lineTo(DEPTH / 2, 0);
  gable.lineTo(DEPTH / 2, WALL);
  gable.lineTo(0, WALL + RISE);
  gable.lineTo(-DEPTH / 2, WALL);
  gable.closePath();

  const roof = [-1, 1].map((side) => {
    const slope = (DEPTH / 2 + EAVE - 0.14) / Math.cos(PITCH);
    const slab = new BoxGeometry(WIDTH + 0.7, 0.1, slope).toNonIndexed();
    slab.translate(0, 0, (side * slope) / 2);
    slab.rotateX(side * PITCH);
    slab.translate(0, WALL + RISE + 0.02, 0);
    return slab;
  });
  const windows = [buildWindow(-2.6, 1.5), buildWindow(2.6, 1.5)];
  const gableWindows = [-1, 1].map((end) => {
    const { trim, pane, sill } = buildWindow(0, 1.5);
    const reach = WIDTH / 2 - DEPTH / 2;
    for (const part of [...trim, pane, sill]) {
      part.translate(0, 0, reach);
      part.rotateY((end * Math.PI) / 2);
    }
    return { trim, pane, sill };
  });
  const corners = [-1, 1].flatMap((x) =>
    [-1, 1].map((z) => box(0.2, WALL - 0.1, 0.2, x * (WIDTH / 2 - 0.07), WALL / 2, z * (DEPTH / 2 - 0.07))),
  );
  const doorFront = DEPTH / 2;
  const doorFrame = [
    box(0.13, 2.15, 0.08, -0.56, 1.1, doorFront + 0.03),
    box(0.13, 2.15, 0.08, 0.56, 1.1, doorFront + 0.03),
    box(1.32, 0.15, 0.1, 0, 2.22, doorFront + 0.04),
  ];
  const door = [
    box(0.99, 2.12, 0.04, 0, 1.08, doorFront + 0.02),
    ...[0.45, 1.05, 1.65].map((y) => box(0.7, 0.42, 0.03, 0, y, doorFront + 0.045)),
  ];
  const chimneySnow = toCreasedNormals(
    new ExtrudeGeometry(new Shape().absarc(0, 0, 0.34, 0, Math.PI * 2), { depth: 0.08, bevelEnabled: true, bevelSize: 0.06, bevelThickness: 0.12, bevelSegments: 5 }),
    0.9,
  );
  chimneySnow.rotateX(-Math.PI / 2);
  chimneySnow.translate(1.7, WALL + RISE + 1.12, -0.5);

  const merge = (parts: BufferGeometry[]) => {
    const merged = mergeGeometries(parts);
    return projectMetreUvs(merged);
  };
  const panes = mergeGeometries([...windows, ...gableWindows].map(({ pane }) => pane));

  const boards = paintTexture({ width: 1024, height: 1024, colors: 'srgb', paint: paintBoards });
  const relief = paintTexture({ width: 1024, height: 1024, colors: 'linear', paint: paintBoardRelief });
  const masonry = paintTexture({ width: 512, height: 512, colors: 'srgb', paint: paintMasonry });
  const paneTexture = paintTexture({ width: 256, height: 256, colors: 'srgb', paint: paintPane });
  boards.repeat.set(0.45, 0.3);
  relief.repeat.set(0.45, 0.3);

  const parts = [
    {
      geometry: merge([extrudeAlongRidge(gable, WIDTH, { steps: 1, bevel: 0 })]),
      material: new MeshStandardMaterial({ map: boards, bumpMap: relief, bumpScale: 5, roughness: 0.92 }),
    },
    {
      geometry: merge([...corners, ...doorFrame, ...buildGableTrim(), ...[...windows, ...gableWindows].flatMap(({ trim }) => trim)]),
      material: new MeshStandardMaterial({ color: 0xdedbd2, roughness: 0.7, bumpMap: grain, bumpScale: 0.6 }),
    },
    {
      geometry: merge([drapeSnow(), chimneySnow, ...[...windows, ...gableWindows].map(({ sill }) => sill)]),
      material: new MeshStandardMaterial({ color: 0xe2e7ee, roughness: 0.9, bumpMap: grain, bumpScale: 1.2 }),
    },
    { geometry: merge(roof), material: new MeshStandardMaterial({ color: 0x2c2723, roughness: 0.9 }) },
    { geometry: merge(door), material: new MeshStandardMaterial({ color: 0x25402f, roughness: 0.6 }) },
    {
      geometry: merge([box(0.62, 2.4, 0.62, 1.7, WALL + RISE - 0.1, -0.5)]),
      material: new MeshStandardMaterial({ map: masonry, bumpMap: masonry, bumpScale: 2, roughness: 0.95 }),
    },
    {
      geometry: merge([box(WIDTH + 0.06, 1.8, DEPTH + 0.06, 0, -0.84, 0)]),
      material: new MeshStandardMaterial({ color: 0x77777a, bumpMap: grain, bumpScale: 2, roughness: 0.95 }),
    },
    {
      geometry: panes,
      material: new MeshStandardMaterial({ map: paneTexture, emissiveMap: paneTexture, emissive: 0xffffff, emissiveIntensity: 0.22, roughness: 0.08 }),
    },
  ];

  const findPlot = (site: Site) => {
    const random = randomFrom(site.index * 6007 + 101);
    if (random() > 0.22) return null;
    for (let attempt = 0; attempt < 14; attempt++) {
      const side = random() < 0.5 ? -1 : 1;
      const offset = side * (22 + random() * 21);
      const z = site.startZ + 8 + random() * 24;
      const corners = [[0, 0], [-4.5, -3.5], [4.5, -3.5], [-4.5, 3.5], [4.5, 3.5]].map(([along, out]) => ({ z: z + along, offset: offset + out }));
      if (corners.some((corner) => site.forestDensity(corner.z, corner.offset) > 0.05)) continue;
      const heights = corners.map((corner) => site.placeAt(corner.z, corner.offset).y);
      if (Math.max(...heights) - Math.min(...heights) > 1.3) continue;
      return { side, z, offset, floor: heights.reduce((sum, height) => sum + height, 0) / heights.length };
    }
    return null;
  };

  const settle = (site: Site, colliders: TreeCollider[]) => {
    const plot = findPlot(site);
    if (!plot) return [];
    const cottage = new Group();
    cottage.name = 'cottage';
    const { heading } = roadRow(plot.z);
    cottage.position.copy(site.placeAt(plot.z, plot.offset));
    cottage.position.y = plot.floor + 0.05;
    cottage.rotation.y = heading - (plot.side * Math.PI) / 2 + 0.3 * Math.sin(site.index * 7.3);
    for (const { geometry, material } of parts) cottage.add(new Mesh(geometry, material));
    for (const along of [-2.4, 0, 2.4]) {
      colliders.push({
        x: site.originX + cottage.position.x + Math.cos(cottage.rotation.y) * along,
        z: site.startZ + cottage.position.z - Math.sin(cottage.rotation.y) * along,
        radius: 2.9,
      });
    }
    return [cottage];
  };

  return { settle };
};
