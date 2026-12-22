import { BackSide, BoxGeometry, type BufferGeometry, CircleGeometry, CylinderGeometry, DoubleSide, Group, MeshPhysicalMaterial, MeshStandardMaterial, PlaneGeometry, SphereGeometry, TorusGeometry, Vector3 } from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { add, addFlank, faceShape, flush, fromPositions, planShape, project, rounded, sideShape, smooth, sweep, tube, type Bucket } from './car/kit';
import { cap, noseDepth, patch, range, ring, stations, FRONT, REAR, AXLE, ARCH } from './car/shell';
import { carbonTexture, createLivery, createRelief, meshTexture, wordTexture, type Projection } from './car/textures';
import { createWheelFactory } from './car/wheels';

export type CarWheel = { steer: Group; spin: Group };
export type Car = {
  root: Group;
  body: Group;
  wheels: { fl: CarWheel; fr: CarWheel; rl: CarWheel; rr: CarWheel };
  brakeLight: MeshStandardMaterial;
};

const createMaterials = () => {
  const livery = createLivery();
  const relief = createRelief();
  const paint = (projection: Projection) =>
    new MeshPhysicalMaterial({ map: livery[projection], bumpMap: relief[projection], bumpScale: 1.6, roughness: 0.4, metalness: 0.45, specularIntensity: 0.6, clearcoat: 0.6, clearcoatRoughness: 0.2 });
  const carbon = carbonTexture();
  return {
    paint: { left: paint('left'), right: paint('right'), top: paint('top'), front: paint('front'), rear: paint('rear') },
    inner: new MeshStandardMaterial({ color: 0x0c0d0e, roughness: 0.95, side: BackSide }),
    glass: new MeshPhysicalMaterial({ color: 0x04070a, roughness: 0.02, metalness: 0.55, clearcoat: 1, transparent: true, opacity: 0.74, depthWrite: false }),
    carbon: new MeshPhysicalMaterial({ map: carbon, roughness: 0.42, metalness: 0.3, clearcoat: 0.7, clearcoatRoughness: 0.2, side: DoubleSide }),
    black: new MeshStandardMaterial({ color: 0x08090a, roughness: 0.75, side: DoubleSide }),
    mesh: new MeshStandardMaterial({ map: meshTexture(), roughness: 0.6, metalness: 0.4 }),
    chrome: new MeshStandardMaterial({ color: 0xc8cdd3, roughness: 0.22, metalness: 1 }),
    cage: new MeshStandardMaterial({ color: 0x9aa0a6, roughness: 0.45, metalness: 0.6 }),
    suit: new MeshStandardMaterial({ color: 0x6b1418, roughness: 0.8 }),
    helmet: new MeshPhysicalMaterial({ color: 0xdde1e5, roughness: 0.25, clearcoat: 1 }),
    lamp: new MeshStandardMaterial({ color: 0x9aa5b0, emissive: 0xdfeaff, emissiveIntensity: 0.28, roughness: 0.3, metalness: 0.5 }),
    led: new MeshStandardMaterial({ color: 0xffffff, emissive: 0xeaf4ff, emissiveIntensity: 1.6 }),
    cheek: new MeshStandardMaterial({ color: 0x0a0b0c, roughness: 0.45, side: DoubleSide }),
    smoke: new MeshPhysicalMaterial({ color: 0x0b0f13, roughness: 0.04, metalness: 0.2, clearcoat: 1, transparent: true, opacity: 0.42, depthWrite: false }),
    brake: new MeshStandardMaterial({ color: 0x1c0002, emissive: 0x8c0006, emissiveIntensity: 0.9, roughness: 0.3 }),
    tail: new MeshPhysicalMaterial({ color: 0xa8050e, emissive: 0x6a0006, roughness: 0.3, clearcoat: 0.35, clearcoatRoughness: 0.1 }),
    gloss: new MeshPhysicalMaterial({ color: 0x0a0b0d, roughness: 0.14, metalness: 0.4, clearcoat: 1 }),
    banner: new MeshStandardMaterial({ map: wordTexture({ word: 'GR  TOYOTA GAZOO Racing', width: 1024, height: 96, background: '#08090b', font: 'italic 700' }), roughness: 0.5, side: DoubleSide }),
    decal: new MeshStandardMaterial({ color: 0xd8141c, roughness: 0.5 }),
    endplate: new MeshStandardMaterial({ map: wordTexture({ word: 'Stilo', width: 384, height: 128, background: '#15171a', font: 'italic 900' }), roughness: 0.4 }),
    wingWord: new MeshStandardMaterial({ map: wordTexture({ word: 'Panasonic', width: 1024, height: 96, background: '#101114', font: '700' }), roughness: 0.35 }),
  };
};

const TAIL_SHIFT = 0.12;

type Materials = ReturnType<typeof createMaterials>;

const buildShell = (bucket: Bucket, m: Materials) => {
  const rows = [8, 7, 8, 12, 12];
  const ss = rows.flatMap((n, segment) => range(segment + (segment ? 1e-6 : 0), segment + 1 - 1e-6, n));
  const segmentStart = rows.map((_, i) => rows.slice(0, i).reduce((sum, n) => sum + n + 1, 0));
  const pick = (z: number, row: number) => {
    const segment = segmentStart.filter((start) => row >= start).length - 1;
    const local = row - segmentStart[segment];
    if (segment === 3 && local >= 1 && local <= 10 && z < 0.72 && z > -1.04 && !(z < -0.42 && z > -0.56)) return 'glass';
    if (segment === 4 && z > 0.32 && z < 0.87 && local >= 1) return 'glass';
    if (segment === 4 && z > -1.7 && z < -1.38 && local >= 2) return 'glass';
    return segment >= 3 ? 'upper' : 'lower';
  };
  [1, -1].forEach((side) => {
    patch({ zs: stations, ss: () => ss, side, lift: 0, pick }).forEach(({ positions, normals }, key) => {
      if (key === 'glass') return add(bucket, m.glass, fromPositions(positions, normals));
      addFlank({ bucket, paint: m.paint, side, geometry: fromPositions(positions, normals) });
      add(bucket, m.inner, fromPositions(positions, normals));
    });
    const point = (z: number) => Math.min(1, Math.max(0, (-0.6 - z) / 0.42)) ** 1.6;
    const zs = range(-1.06, -0.6, 24);
    const corners = [(z: number) => range(3.9 - point(z) * 0.42, 3.96, 6), (z: number) => range(3.04, 3.08 + point(z) * 0.4, 6)];
    corners.forEach((ss) => patch({ zs, ss, side, lift: 0.003 }).forEach((q) => addFlank({ bucket, paint: m.paint, side, geometry: fromPositions(q.positions, q.normals) })));
  });
  add(bucket, m.paint.front, project(cap(FRONT, 0.02, 1), 'front'));
  add(bucket, m.paint.rear, project(cap(REAR, 0.03, -1), 'rear'));
};

const buildFront = (bucket: Bucket, m: Materials) => {
  const centre: [number, number][] = [[-0.34, 0.2], [0.34, 0.2], [0.31, 0.51], [-0.31, 0.51]];
  add(bucket, m.gloss, faceShape({ points: centre, z: 2.142, depth: 0.05 }));
  add(bucket, m.mesh, faceShape({ points: centre.map(([x, y]) => [x * 0.93, 0.355 + (y - 0.355) * 0.9]), z: 2.176, depth: 0.003, bevel: 0.001 }));
  const jaw = sweep(
    [[-0.945, 1.76], [-0.935, 1.86], [-0.85, 2.0], [-0.5, 2.12], [0, 2.15], [0.5, 2.12], [0.85, 2.0], [0.935, 1.86], [0.945, 1.76]],
    [[-0.03, 0.17], [0, 0.185], [0, 0.35], [0.008, 0.5], [0.014, 0.565], [0.002, 0.59], [-0.04, 0.604], [-0.24, 0.625]],
  );
  const jawPosition = jaw.getAttribute('position');
  for (let i = 0; i < jawPosition.count; i++) {
    const [x, y] = [jawPosition.getX(i), jawPosition.getY(i)];
    jawPosition.setY(i, y + 0.075 * Math.min(1, x * x) * Math.max(0, (y - 0.4) / 0.2));
  }
  jaw.computeVertexNormals();
  add(bucket, m.paint.front, project(jaw, 'front'));
  const slot = new PlaneGeometry(1.14, 0.075, 60, 6);
  const slotPosition = slot.getAttribute('position');
  for (let i = 0; i < slotPosition.count; i++) {
    const [x, v] = [slotPosition.getX(i), slotPosition.getY(i)];
    const y = 0.655 + 0.04 * (x / 0.5) ** 2 + v;
    slotPosition.setXYZ(i, x, y, noseDepth(x, y) + 0.008);
  }
  slot.computeVertexNormals();
  add(bucket, m.cheek, slot);
  const lip = range(-0.56, 0.56, 40).map((x): [number, number, number] => {
    const y = 0.697 + 0.04 * (x / 0.5) ** 2;
    return [x, y, noseDepth(x, y) + 0.012];
  });
  add(bucket, m.paint.top, project(tube(lip, 0.019, 80), 'top'));
  add(bucket, m.black, planShape({ points: smooth([[-0.95, 1.76], [-0.94, 1.92], [-0.83, 2.06], [-0.5, 2.18], [0, 2.215], [0.5, 2.18], [0.83, 2.06], [0.94, 1.92], [0.95, 1.76], [0, 1.8]], 96), y: 0.115, height: 0.06 }));
  const outline: [number, number][] = [[-0.66, 0.205], [-0.63, 0.33], [-0.6, 0.45], [-0.47, 0.49], [-0.34, 0.522], [0, 0.524], [0.34, 0.522], [0.47, 0.49], [0.6, 0.45], [0.63, 0.33], [0.66, 0.205]];
  add(bucket, m.cage, tube(outline.map(([x, y]) => [x, y, Math.abs(x) < 0.4 ? 2.172 : 2.166 - 0.12 * x ** 2 - 0.13 * x ** 4]), 0.005, 160));
  [1, -1].forEach((side) => {
    const zs = range(1.46, 2.0, 44);
    const along = (z: number) => (z - 1.46) / 0.54;
    const from = (z: number) => 2.98 - along(z) ** 1.3 * 0.55;
    const to = (z: number) => 3.02 + Math.sin(along(z) * Math.PI * 0.5) * 0.9;
    const lamp = (material: MeshStandardMaterial, inset: number, lift: number) =>
      patch({ zs: zs.slice(inset * 2, zs.length - inset), ss: (z) => range(from(z) + inset * 0.035, to(z) - inset * 0.035, 14), side, lift }).forEach((q) => add(bucket, material, fromPositions(q.positions, q.normals)));
    lamp(m.black, 0, 0.005);
    lamp(m.smoke, 1, 0.022);
    add(bucket, m.led, tube(zs.slice(12, -2).map((z) => ring(z, from(z) + 0.13, side).add(new Vector3(side * 0.01, 0.012, 0.004)).toArray()), 0.005, 60));
    [[1.7, 1.755], [1.785, 1.84], [1.87, 1.925]].forEach(([near, far]) => {
      const inside = (z: number, k: number) => from(z) + (to(z) - from(z)) * k;
      patch({ zs: range(near, far, 4), ss: (z) => range(inside(z, 0.24), inside(z, 0.74), 10), side, lift: 0.012 }).forEach((q) => add(bucket, m.lamp, fromPositions(q.positions, q.normals)));
    });
    patch({ zs: range(0.99, 1.47, 10), ss: (z) => range(3.2 + (z - 0.99) * 0.25, 4.22 - (z - 0.99) * 0.35, 6), side, lift: 0.011 }).forEach((q) => add(bucket, m.carbon, fromPositions(q.positions, q.normals)));
    range(1.06, 1.39, 3).forEach((z) => patch({ zs: [z - 0.028, z, z + 0.028], ss: () => range(3.32, 4.02, 6), side, lift: 0.022 }).forEach((q) => add(bucket, m.black, fromPositions(q.positions, q.normals))));
    const sweepX = side > 0 ? 0 : -0.59;
    add(bucket, m.black, tube([[sweepX + 0.04, 1.055, 0.87], [sweepX + 0.3, 1.125, 0.76], [sweepX + 0.55, 1.15, 0.7]], 0.012));
    add(bucket, m.black, tube([[side * 0.72, 0, 0.64], [side * 0.84, 0.012, 0.632], [side * 0.94, 0.04, 0.612], [side * 0.965, 0.09, 0.6]], 0.02, 32).scale(1, 0.7, 1).translate(0, 0.985, 0));
    const [shell, mirror] = [new SphereGeometry(1, 40, 24, 0, Math.PI).scale(1, 1, 0.075), new CircleGeometry(0.9, 48).rotateY(Math.PI)];
    [shell, mirror].forEach((geometry) => {
      const position = geometry.getAttribute('position');
      for (let i = 0; i < position.count; i++) {
        const [x, y] = [position.getX(i), position.getY(i)].map((v) => Math.sign(v) * Math.abs(v) ** 0.68);
        position.setXY(i, side * 0.975 + x * (0.05 + y * 0.007) + side * y * 0.008, 1.095 + y * 0.088);
      }
      geometry.computeVertexNormals();
    });
    add(bucket, m.carbon, shell.translate(0, 0, 0.565));
    add(bucket, m.chrome, mirror.translate(0, 0, 0.568));
  });
  [[0.08, 0.052], [0.029, 0.05], [0.066, 0.022]].forEach(([rx, ry], i) => {
    const oval = new TorusGeometry(1, 0.11, 8, 48).scale(rx, ry, 0.045);
    add(bucket, m.chrome, oval.translate(0, i === 2 ? 0.013 : 0, 0).rotateX(-0.25).translate(0, 0.655, 2.09));
  });
  add(bucket, m.gloss, new SphereGeometry(1, 32, 16).scale(0.086, 0.057, 0.014).rotateX(-0.25).translate(0, 0.655, 2.08));
  add(bucket, m.decal, faceShape({ points: [[-0.56, 0.32], [-0.53, 0.32], [-0.53, 0.28], [-0.505, 0.28], [-0.545, 0.24], [-0.585, 0.28], [-0.56, 0.28]], z: 2.122, depth: 0.004, bevel: 0.002 }));
};

const seat = (geometry: BufferGeometry) => {
  const position = geometry.getAttribute('position');
  for (let i = 0; i < position.count; i++) position.setZ(i, position.getZ(i) + 0.03 * Math.min(1, (Math.abs(position.getX(i)) / 0.74) ** 4));
  geometry.computeVertexNormals();
  return geometry;
};

const buildRear = (bucket: Bucket, m: Materials) => {
  const bumper = sweep(
    [[0.93, -1.845], [0.925, -1.88], [0.9, -1.95], [0.78, -2.01], [0.4, -2.035], [0, -2.042], [-0.4, -2.035], [-0.78, -2.01], [-0.9, -1.95], [-0.925, -1.88], [-0.93, -1.845]],
    [[-0.06, 0.3], [0.03, 0.298], [0.044, 0.312], [0.05, 0.4], [0.06, 0.52], [0.066, 0.598], [0.06, 0.614], [0.03, 0.628], [-0.03, 0.648], [-0.12, 0.675]],
  );
  const bumperPosition = bumper.getAttribute('position');
  for (let i = 0; i < bumperPosition.count; i++) {
    const [x, y] = [bumperPosition.getX(i), bumperPosition.getY(i)];
    bumperPosition.setY(i, y - 0.06 * Math.max(0, 1 - (x / 0.86) ** 2) * Math.max(0, (y - 0.4) / 0.2));
  }
  bumper.computeVertexNormals();
  add(bucket, m.paint.rear, project(bumper, 'rear'));
  const vent: [number, number][] = [[-0.6, 0.525], [0.6, 0.525], [0.54, 0.42], [0.4, 0.375], [-0.4, 0.375], [-0.54, 0.42]];
  add(bucket, m.black, faceShape({ points: rounded(vent, 0.03), z: -2.088, depth: 0.03, bevel: 0.005 }));
  add(bucket, m.mesh, faceShape({ points: rounded(vent.map(([x, y]) => [x * 0.95, 0.455 + (y - 0.455) * 0.86]), 0.025), z: -2.11, depth: 0.003, bevel: 0.001 }));
  add(bucket, m.black, new BoxGeometry(0.02, 0.14, 0.01).translate(0, 0.45, -2.112));
  add(bucket, m.carbon, sideShape({ points: [[-1.6, 0.245], [-1.8, 0.255], [-1.96, 0.29], [-2.075, 0.325], [-2.07, 0.305], [-1.96, 0.268], [-1.8, 0.233], [-1.6, 0.223]], x: 0, width: 1.4, bevel: 0.004 }));
  [-0.54, -0.27, 0, 0.27, 0.54].forEach((x) => add(bucket, m.carbon, sideShape({ points: [[-1.68, 0.235], [-1.85, 0.245], [-1.98, 0.28], [-2.085, 0.32], [-2.08, 0.268], [-1.96, 0.215], [-1.82, 0.192], [-1.68, 0.195]], x, width: 0.012, bevel: 0.003 })));
  add(bucket, m.chrome, new CylinderGeometry(0.056, 0.056, 0.18, 32, 1, true).rotateX(Math.PI / 2).translate(-0.62, 0.285, -2.02));
  add(bucket, m.black, new CylinderGeometry(0.047, 0.047, 0.16, 32).rotateX(Math.PI / 2).translate(-0.62, 0.285, -2.005));

  const hatch = rounded([[-0.5, 0.79], [-0.45, 0.675], [-0.39, 0.655], [0.39, 0.655], [0.45, 0.675], [0.5, 0.79], [0.44, 0.815], [0.33, 0.87], [-0.33, 0.87], [-0.44, 0.815]], 0.03);
  add(bucket, m.paint.rear, project(seat(faceShape({ points: hatch, z: -2.01, depth: 0.012, bevel: 0.01 })), 'rear'));
  const line = range(-0.525, 0.525, 60).map((x) => {
    const rise = 1 - Math.min(1, Math.max(0, (Math.abs(x) - 0.33) / 0.15));
    const eased = rise * rise * (3 - 2 * rise);
    return { x, y: 0.83 + eased * 0.068, half: 0.018 - eased * 0.012 };
  });
  const strip = [...line.map(({ x, y, half }): [number, number] => [x, y + half]), ...line.toReversed().map(({ x, y, half }): [number, number] => [x, y - half])];
  add(bucket, m.decal, seat(faceShape({ points: strip, z: -2.012, depth: 0.003, bevel: 0.001 })));
  add(bucket, m.gloss, new SphereGeometry(1, 32, 16).scale(0.05, 0.034, 0.008).translate(0, 0.898, -2.016));
  [1, -1].forEach((side) => {
    const mirrored = (points: [number, number][]) => points.map(([x, y]): [number, number] => [side * x, y]);
    const ordered = (points: [number, number][]) => (side > 0 ? mirrored(points) : mirrored(points).reverse());
    add(bucket, m.gloss, seat(faceShape({ points: ordered(rounded([[0.535, 0.968], [0.668, 0.966], [0.702, 0.94], [0.742, 0.87], [0.742, 0.83], [0.705, 0.806], [0.535, 0.802]], 0.03)), z: -2.012, depth: 0.012, bevel: 0.004 })));
    add(bucket, m.tail, seat(faceShape({ points: ordered(rounded([[0.54, 0.963], [0.666, 0.961], [0.697, 0.938], [0.737, 0.868], [0.736, 0.834], [0.7, 0.812], [0.54, 0.808], [0.54, 0.846], [0.645, 0.852], [0.668, 0.872], [0.648, 0.918], [0.625, 0.93], [0.54, 0.932]], 0.018)), z: -2.021, depth: 0.004, bevel: 0.004 })));
    add(bucket, m.brake, seat(tube([[side * 0.55, 0.949, -2.027], [side * 0.655, 0.947, -2.027], [side * 0.68, 0.928, -2.027], [side * 0.709, 0.872, -2.027], [side * 0.7, 0.838, -2.027], [side * 0.675, 0.829, -2.027], [side * 0.55, 0.825, -2.027]], 0.0045, 72)));
    [[0.897, 0.918], [0.868, 0.889]].forEach(([low, high]) => add(bucket, m.cage, seat(faceShape({ points: ordered(rounded([[0.555, low], [0.632, low], [0.622, high], [0.555, high]], 0.005)), z: -2.018, depth: 0.003, bevel: 0.002 }))));
    add(bucket, m.decal, seat(faceShape({ points: ordered([[0.525, 0.962], [0.4, 0.962], [0.385, 0.936], [0.525, 0.936]]), z: -2.012, depth: 0.003, bevel: 0.001 })));
    const back = (z: number) => (z - REAR) / 0.2;
    patch({ zs: range(REAR, REAR + 0.2, 16), ss: (z) => range(2.25 + back(z) * 0.3, 2.97 - back(z) * 0.38, 8), side, lift: 0.006 }).forEach((q) => add(bucket, m.tail, fromPositions(q.positions, q.normals).translate(0, 0, -TAIL_SHIFT)));
    [[AXLE - 0.59, 0.84], [-AXLE - 0.58, 0.83]].forEach(([z, x]) => add(bucket, m.black, new BoxGeometry(0.27, 0.4, 0.018).rotateX(0.12).translate(side * x, 0.285, z)));
  });

  add(bucket, m.carbon, sideShape({ points: [[-1.34, 1.325], [-1.55, 1.315], [-1.62, 1.27], [-1.48, 1.24]], x: 0, width: 1.08, bevel: 0.008 }));
  const wing = (z: number, y: number, chord: number, span: number) =>
    sideShape({
      points: smooth(([[0.5, 0], [0.42, 0.024], [0.18, 0.03], [-0.15, 0.028], [-0.5, 0.062], [-0.49, 0.048], [-0.15, -0.012], [0.18, -0.03], [0.43, -0.022]] as [number, number][]).map(([u, v]) => [z + u * chord, y + v]), 64),
      x: 0,
      width: span,
      bevel: 0.004,
    });
  add(bucket, m.carbon, wing(-1.85, 1.445, 0.4, 1.56));
  add(bucket, m.carbon, wing(-1.95, 1.23, 0.22, 1.34));
  add(bucket, m.wingWord, new PlaneGeometry(1.4, 0.12).rotateY(Math.PI).translate(0, 1.475, -2.075));
  add(bucket, m.carbon, new RoundedBoxGeometry(1.56, 0.13, 0.014, 2, 0.006).translate(0, 1.475, -2.063));
  [1, -1].forEach((side) => {
    add(bucket, m.carbon, sideShape({ points: smooth([[-1.6, 1.44], [-1.74, 1.515], [-1.95, 1.55], [-2.08, 1.52], [-2.095, 1.36], [-2.075, 1.19], [-2.01, 1.15], [-1.95, 1.22], [-1.86, 1.34], [-1.68, 1.39]], 80), x: side * 0.79, width: 0.012, bevel: 0.004 }));
    add(bucket, m.carbon, sideShape({ points: smooth([[-1.44, 1.3], [-1.62, 1.33], [-1.75, 1.46], [-1.82, 1.525], [-1.93, 1.515], [-1.92, 1.49], [-1.84, 1.492], [-1.77, 1.42], [-1.68, 1.29], [-1.54, 1.27]], 64), x: side * 0.33, width: 0.022, bevel: 0.004 }));
    add(bucket, m.endplate, new PlaneGeometry(0.24, 0.08).rotateY((side * Math.PI) / 2).translate(side * 0.803, 1.43, -1.92));
  });
  [[0.046, 0.03], [0.017, 0.029], [0.039, 0.013]].forEach(([rx, ry], i) => {
    add(bucket, m.chrome, new TorusGeometry(1, 0.11, 8, 36).scale(rx, ry, 0.035).translate(0, 0.898 + (i === 2 ? 0.009 : 0), -2.026));
  });
  add(bucket, m.black, tube([[0, 1.39, -0.85], [0, 1.64, -0.95]], 0.006));
};

const buildDetails = (bucket: Bucket, m: Materials) => {
  [1, -1].forEach((side) => {
    add(bucket, m.carbon, sideShape({ points: [[0.88, 0.16], [0.88, 0.27], [0.6, 0.29], [-0.85, 0.29], [-0.9, 0.18]], x: side * 0.835, width: 0.075, bevel: 0.015 }));
    add(bucket, m.black, new RoundedBoxGeometry(0.018, 0.022, 0.12, 2, 0.008).translate(side * 0.828, 0.86, -0.3));
    [AXLE, -AXLE].forEach((z) => {
      const liner = new CylinderGeometry(0.425, 0.425, 0.5, 40, 1, true, 0, Math.PI).rotateZ(Math.PI / 2);
      add(bucket, m.black, liner.translate(side * 0.66, 0.325, z));
      add(bucket, m.black, new BoxGeometry(0.02, 0.5, 0.85).translate(side * 0.41, 0.5, z));
      add(bucket, m.carbon, tube(range(z - ARCH + 0.002, z + ARCH - 0.002, 40).map((at) => ring(at, 0, side).add(new Vector3(side * 0.008, 0, 0)).toArray()), 0.016, 80));
    });
  });
  add(bucket, m.black, new BoxGeometry(1.5, 0.04, 2.0).translate(0, 0.24, 0));
  add(bucket, m.black, new BoxGeometry(1.2, 0.3, 0.3).translate(0, 0.35, 1.9));
  add(bucket, m.black, new BoxGeometry(1.4, 0.45, 0.25).translate(0, 0.62, -1.66));

  add(bucket, m.paint.top, project(sideShape({ points: rounded([[0.29, 1.36], [0.25, 1.478], [-0.04, 1.476], [-0.5, 1.42]], 0.04), x: 0, width: 0.34, bevel: 0.015 }), 'top'));
  add(bucket, m.black, new BoxGeometry(0.33, 0.055, 0.02).translate(0, 1.426, 0.282));

  const half = range(0, 1, 10);
  const banner = [-1, 1].flatMap((side) => half.map((k) => ({ side, k })));
  const positions: number[] = [];
  const uvs: number[] = [];
  banner.forEach(({ side, k }, i) => {
    if (i % half.length === half.length - 1) return;
    const next = banner[i + 1];
    const corner = (c: { side: number; k: number }, z: number) => {
      const p = ring(z, 5 - c.k * 0.94, c.side);
      return { p, u: (p.x + 0.6) / 1.2 };
    };
    const a = corner({ side, k }, 0.44);
    const b = corner(next, 0.44);
    const c = corner(next, 0.335);
    const d = corner({ side, k }, 0.335);
    [[a, 0], [b, 0], [c, 1], [a, 0], [c, 1], [d, 1]].forEach((entry) => {
      const [{ p, u }, v] = entry as [{ p: Vector3; u: number }, number];
      positions.push(p.x, p.y + 0.008, p.z);
      uvs.push(u, v);
    });
  });
  const strip = fromPositions(positions);
  strip.getAttribute('uv').array.set(uvs);
  add(bucket, m.banner, strip);
};

const buildInterior = (bucket: Bucket, m: Materials) => {
  add(bucket, m.black, new BoxGeometry(1.5, 0.22, 0.3).translate(0, 0.83, 0.68));
  [0.34, -0.34].forEach((x) => {
    add(bucket, m.black, new RoundedBoxGeometry(0.44, 0.75, 0.14, 3, 0.06).rotateX(-0.2).translate(x, 0.78, -0.52));
    add(bucket, m.black, new RoundedBoxGeometry(0.44, 0.12, 0.45, 3, 0.05).translate(x, 0.45, -0.28));
    add(bucket, m.suit, new RoundedBoxGeometry(0.34, 0.46, 0.2, 3, 0.09).rotateX(-0.2).translate(x, 0.82, -0.4));
    add(bucket, m.helmet, new SphereGeometry(0.125, 32, 20).translate(x, 1.14, -0.4));
    add(bucket, m.decal, new SphereGeometry(0.127, 32, 8, 0, Math.PI * 2, 0, 0.75).translate(x, 1.14, -0.4));
    add(bucket, m.decal, new SphereGeometry(0.127, 32, 4, 0, Math.PI * 2, 2.1, 0.35).translate(x, 1.14, -0.4));
    add(bucket, m.gloss, new SphereGeometry(0.129, 24, 10, Math.PI / 2 - 0.85, 1.7, 1.2, 0.55).translate(x, 1.14, -0.4));
  });
  add(bucket, m.black, new TorusGeometry(0.15, 0.022, 8, 32).rotateX(-0.3).translate(0.34, 0.92, 0.33));
  [1, -1].forEach((side) => {
    add(bucket, m.cage, tube([[side * 0.7, 0.35, 0.85], [side * 0.68, 0.98, 0.74], [side * 0.5, 1.28, 0.28], [side * 0.5, 1.31, -0.75], [side * 0.62, 0.9, -1.3], [side * 0.62, 0.45, -1.4]], 0.025, 64));
    add(bucket, m.cage, tube([[side * 0.72, 0.4, -0.72], [side * 0.66, 1.0, -0.72], [side * 0.5, 1.31, -0.72]], 0.025));
    add(bucket, m.cage, tube([[side * 0.5, 1.3, -0.75], [-side * 0.62, 0.55, -1.38]], 0.02));
  });
  add(bucket, m.cage, tube([[-0.5, 1.31, -0.72], [0.5, 1.31, -0.72]], 0.025));
  add(bucket, m.cage, tube([[-0.5, 1.28, 0.27], [0.5, 1.28, 0.27]], 0.022));
};

export const createCar = (): Car => {
  const materials = createMaterials();
  const root = new Group();
  const body = new Group();
  root.add(body);

  const bucket: Bucket = new Map();
  [buildShell, buildFront, buildDetails, buildInterior].forEach((build) => build(bucket, materials));
  const rear: Bucket = new Map();
  buildRear(rear, materials);
  rear.forEach((geometries, material) => geometries.forEach((geometry) => add(bucket, material, geometry.translate(0, 0, TAIL_SHIFT))));
  flush(bucket, body, true);

  const wheel = createWheelFactory();
  const wheels = { fl: wheel(0.81, AXLE), fr: wheel(-0.81, AXLE), rl: wheel(0.81, -AXLE), rr: wheel(-0.81, -AXLE) };
  Object.values(wheels).forEach(({ steer }) => root.add(steer));

  return { root, body, wheels, brakeLight: materials.brake };
};
