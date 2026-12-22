import { BackSide, BoxGeometry, CylinderGeometry, DoubleSide, Group, MeshBasicMaterial, MeshPhysicalMaterial, MeshStandardMaterial, PlaneGeometry, SphereGeometry, TorusGeometry, Vector3 } from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { add, addFlank, faceShape, flush, fromPositions, planShape, project, sideShape, tube, type Bucket } from './car/kit';
import { cap, patch, range, ring, stations, FRONT, REAR, AXLE } from './car/shell';
import { carbonTexture, createLivery, meshTexture, wordTexture, type Projection } from './car/textures';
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
  const paint = (projection: Projection) =>
    new MeshPhysicalMaterial({ map: livery[projection], roughness: 0.52, metalness: 0.05, specularIntensity: 0.5, clearcoat: 0.3, clearcoatRoughness: 0.22 });
  const carbon = carbonTexture();
  return {
    paint: { left: paint('left'), right: paint('right'), top: paint('top'), front: paint('front'), rear: paint('rear') },
    inner: new MeshStandardMaterial({ color: 0x0c0d0e, roughness: 0.95, side: BackSide }),
    glass: new MeshPhysicalMaterial({ color: 0x0b1218, roughness: 0.04, metalness: 0.2, clearcoat: 1, transparent: true, opacity: 0.58, depthWrite: false }),
    carbon: new MeshPhysicalMaterial({ map: carbon, roughness: 0.42, metalness: 0.3, clearcoat: 0.7, clearcoatRoughness: 0.2, side: DoubleSide }),
    black: new MeshStandardMaterial({ color: 0x08090a, roughness: 0.75, side: DoubleSide }),
    mesh: new MeshStandardMaterial({ map: meshTexture(), roughness: 0.6, metalness: 0.4 }),
    chrome: new MeshStandardMaterial({ color: 0xc8cdd3, roughness: 0.22, metalness: 1 }),
    cage: new MeshStandardMaterial({ color: 0x9aa0a6, roughness: 0.45, metalness: 0.6 }),
    suit: new MeshStandardMaterial({ color: 0x6b1418, roughness: 0.8 }),
    helmet: new MeshPhysicalMaterial({ color: 0xdde1e5, roughness: 0.25, clearcoat: 1 }),
    lens: new MeshPhysicalMaterial({ color: 0x9fb2c4, roughness: 0.03, metalness: 0.6, transparent: true, opacity: 0.45 }),
    led: new MeshStandardMaterial({ color: 0xffffff, emissive: 0xeaf4ff, emissiveIntensity: 2.2 }),
    brake: new MeshStandardMaterial({ color: 0x5a0306, emissive: 0xff0a12, emissiveIntensity: 0.9, roughness: 0.25 }),
    banner: new MeshBasicMaterial({ map: wordTexture('GR  TOYOTA GAZOO Racing', 1024, 96, '#08090b', '#f2f3f4', 'italic 700'), side: DoubleSide }),
    decal: new MeshStandardMaterial({ color: 0xd8141c, roughness: 0.5 }),
    endplate: new MeshStandardMaterial({ map: wordTexture('Stilo', 384, 128, '#15171a', '#f2f3f4', 'italic 900'), roughness: 0.4 }),
    wingWord: new MeshStandardMaterial({ map: wordTexture('Panasonic', 1024, 96, '#101114', '#f2f3f4', '700'), roughness: 0.35 }),
  };
};

type Materials = ReturnType<typeof createMaterials>;

const buildShell = (bucket: Bucket, m: Materials) => {
  const rows = [8, 7, 8, 12, 12];
  const ss = rows.flatMap((n, segment) => range(segment + (segment ? 1e-6 : 0), segment + 1 - 1e-6, n));
  const segmentStart = rows.map((_, i) => rows.slice(0, i).reduce((sum, n) => sum + n + 1, 0));
  const pick = (z: number, row: number) => {
    const segment = segmentStart.filter((start) => row >= start).length - 1;
    const local = row - segmentStart[segment];
    if (segment === 3 && local >= 1 && local <= 10 && z < 0.74 && z > -1.08 && !(z < -0.42 && z > -0.56)) return 'glass';
    if (segment === 4 && z > 0.45 && z < 0.91 && local >= 1) return 'glass';
    if (segment === 4 && z > -1.8 && z < -1.45 && local >= 2) return 'glass';
    return segment >= 3 ? 'upper' : 'lower';
  };
  [1, -1].forEach((side) => {
    patch(stations, () => ss, side, 0, pick).forEach(({ positions, normals }, key) => {
      if (key === 'glass') return add(bucket, m.glass, fromPositions(positions, normals));
      addFlank(bucket, m.paint, side, fromPositions(positions, normals));
      add(bucket, m.inner, fromPositions(positions, normals));
    });
  });
  add(bucket, m.paint.front, project(cap(FRONT, 0.06, 1), 'front'));
  add(bucket, m.paint.rear, project(cap(REAR, 0.03, -1), 'rear'));
};

const buildFront = (bucket: Bucket, m: Materials) => {
  add(bucket, m.mesh, faceShape([[-0.56, 0.21], [0.56, 0.21], [0.62, 0.44], [-0.62, 0.44]], 2.19, 0.012));
  add(bucket, m.carbon, tube([[-0.64, 0.45, 2.17], [-0.3, 0.455, 2.205], [0.3, 0.455, 2.205], [0.64, 0.45, 2.17]], 0.014));
  add(bucket, m.black, faceShape([[-0.48, 0.583], [-0.09, 0.565], [0.09, 0.565], [0.48, 0.583], [0.44, 0.615], [-0.44, 0.615]], 2.196, 0.012));
  add(bucket, m.carbon, planShape([[-0.93, 1.78], [-0.92, 2.02], [-0.72, 2.18], [-0.35, 2.22], [0.35, 2.22], [0.72, 2.18], [0.92, 2.02], [0.93, 1.78]], 0.135, 0.035));
  [1, -1].forEach((side) => {
    add(bucket, m.mesh, faceShape([[side * 0.62, 0.25], [side * 0.7, 0.27], [side * 0.71, 0.45], [side * 0.65, 0.44]], 2.15, 0.014));
    add(bucket, m.carbon, sideShape([[2.18, 0.14], [2.13, 0.24], [1.97, 0.26], [1.86, 0.15]], side * 0.885, 0.022, 0.008));
    const zs = range(1.66, 2.1, 20);
    const from = (z: number) => 2.45 + ((z - 1.66) / 0.44) * 0.1;
    const span = (z: number) => from(z) + 0.1 + Math.sin((Math.min(1, (z - 1.66) / 0.5) * Math.PI) / 1.25) * 1.3;
    patch(zs, (z) => range(from(z), span(z), 8), side, 0.006, () => 'a').forEach((q) => add(bucket, m.chrome, fromPositions(q.positions, q.normals)));
    patch(zs.slice(1, -1), (z) => range(from(z) + 0.06, span(z) - 0.05, 8), side, 0.016, () => 'a').forEach((q) => add(bucket, m.lens, fromPositions(q.positions, q.normals)));
    [1.8, 1.89, 1.98].forEach((z) => {
      const p = ring(z, from(z) + 0.45, side);
      add(bucket, m.led, new SphereGeometry(0.022, 10, 8).translate(p.x, p.y + 0.008, p.z));
    });
    [0, 1].forEach((edge) => add(bucket, m.black, tube(zs.map((z) => ring(z, edge ? span(z) : from(z), side).add(new Vector3(side * 0.006, 0.01, 0)).toArray()), 0.011)));
    add(bucket, m.led, tube(range(1.74, 2.07, 6).map((z) => ring(z, from(z) + 0.14, side).add(new Vector3(side * 0.012, 0.012, 0)).toArray()), 0.007));
    patch(range(0.99, 1.47, 10), (z) => range(3.2 + (z - 0.99) * 0.25, 4.22 - (z - 0.99) * 0.35, 6), side, 0.011, () => 'a').forEach((q) => add(bucket, m.carbon, fromPositions(q.positions, q.normals)));
    range(1.06, 1.39, 3).forEach((z) => patch([z - 0.028, z, z + 0.028], () => range(3.32, 4.02, 6), side, 0.022, () => 'a').forEach((q) => add(bucket, m.black, fromPositions(q.positions, q.normals))));
    add(bucket, m.black, tube([[side * 0.04, 0.975, 0.93], [side * 0.3, 1.04, 0.78], [side * 0.55, 1.07, 0.72]], 0.012));
    add(bucket, m.carbon, tube([[side * 0.8, 0.97, 0.66], [side * 1.0, 1.02, 0.62]], 0.022));
    add(bucket, m.carbon, new RoundedBoxGeometry(0.085, 0.17, 0.11, 3, 0.035).translate(side * 1.02, 1.07, 0.62));
    add(bucket, m.chrome, new PlaneGeometry(0.065, 0.14).rotateY(Math.PI).translate(side * 1.02, 1.07, 0.562));
  });
  [[0.085, 0.052], [0.03, 0.05], [0.07, 0.022]].forEach(([rx, ry], i) => {
    const oval = new TorusGeometry(1, 0.11, 6, 40).scale(rx, ry, 0.05);
    add(bucket, m.chrome, oval.translate(0, 0.585 + (i === 2 ? 0.014 : 0), 2.215));
  });
  add(bucket, m.black, new SphereGeometry(1, 24, 12).scale(0.095, 0.062, 0.02).translate(0, 0.585, 2.198));
  add(bucket, m.chrome, tube([[-0.66, 0.3, 2.165], [-0.62, 0.47, 2.185], [-0.34, 0.482, 2.215], [0.34, 0.482, 2.215], [0.62, 0.47, 2.185], [0.66, 0.3, 2.165]], 0.004, 80));
  [0.36, -0.36].forEach((x) => add(bucket, m.carbon, faceShape([[x - 0.09, 0.21], [x + 0.09, 0.21], [x + 0.09, 0.44], [x - 0.09, 0.44]], 2.198, 0.008)));
  add(bucket, m.decal, faceShape([[-0.53, 0.3], [-0.49, 0.3], [-0.49, 0.25], [-0.46, 0.25], [-0.51, 0.2], [-0.56, 0.25], [-0.53, 0.25]], 2.215, 0.008));
};

const buildRear = (bucket: Bucket, m: Materials) => {
  const bumper = planShape([[-0.93, -1.7], [-0.94, -1.84], [-0.905, -1.945], [-0.81, -2.008], [-0.62, -2.035], [0.62, -2.035], [0.81, -2.008], [0.905, -1.945], [0.94, -1.84], [0.93, -1.7]], 0.36, 0.22, 0.035);
  add(bucket, m.paint.rear, project(bumper, 'rear'));
  add(bucket, m.black, faceShape([[-0.53, 0.385], [0.53, 0.385], [0.57, 0.53], [-0.57, 0.53]], -2.065, 0.012));
  add(bucket, m.mesh, faceShape([[-0.5, 0.405], [0.5, 0.405], [0.53, 0.515], [-0.53, 0.515]], -2.074, 0.006, 0.002));
  add(bucket, m.carbon, planShape([[-0.78, -1.68], [-0.74, -2.05], [0.74, -2.05], [0.78, -1.68]], 0.27, 0.025));
  range(-0.6, 0.6, 6).forEach((x) => add(bucket, m.carbon, sideShape([[-1.8, 0.28], [-2.07, 0.28], [-2.05, 0.19], [-1.9, 0.24]], x, 0.014, 0.003)));
  add(bucket, m.chrome, new CylinderGeometry(0.056, 0.056, 0.2, 24, 1, true).rotateX(Math.PI / 2).translate(-0.56, 0.315, -2.01));
  add(bucket, m.black, new CylinderGeometry(0.048, 0.048, 0.19, 24).rotateX(Math.PI / 2).translate(-0.56, 0.315, -2.0));

  add(bucket, m.black, faceShape([[-0.79, 0.93], [-0.74, 0.855], [-0.44, 0.815], [0.44, 0.815], [0.74, 0.855], [0.79, 0.93], [0.5, 0.915], [-0.5, 0.915]], -1.985, 0.02));
  add(bucket, m.carbon, sideShape([[-1.5, 1.262], [-1.66, 1.255], [-1.7, 1.225], [-1.56, 1.215]], 0, 1.1, 0.008));
  add(bucket, m.brake, tube([[-0.77, 0.915, -1.995], [-0.56, 0.885, -2.0], [-0.42, 0.86, -2.008], [0, 0.858, -2.012], [0.42, 0.86, -2.008], [0.56, 0.885, -2.0], [0.77, 0.915, -1.995]], 0.011, 64));
  [1, -1].forEach((side) => {
    const mirrored = (points: [number, number][]) => points.map(([x, y]): [number, number] => [side * x, y]);
    const ordered = (points: [number, number][]) => (side > 0 ? mirrored(points) : mirrored(points).reverse());
    add(bucket, m.black, faceShape(ordered([[0.46, 0.93], [0.8, 0.965], [0.82, 0.88], [0.76, 0.81], [0.54, 0.81]]), -1.986, 0.02));
    const shape = ordered([[0.46, 0.918], [0.79, 0.953], [0.8, 0.882], [0.755, 0.828], [0.57, 0.822], [0.58, 0.846], [0.725, 0.85], [0.735, 0.908], [0.5, 0.897]]);
    add(bucket, m.brake, faceShape(shape, -2.006, 0.012));
    add(bucket, m.lens, faceShape(ordered([[0.6, 0.86], [0.71, 0.862], [0.715, 0.897], [0.58, 0.89]]), -2.01, 0.01));
    patch(range(-1.95, -1.66, 10), (z) => range(2.72 - (z + 1.95) * 0.1, 3.04 - (z + 1.95) * 0.75, 4), side, 0.012, () => 'a').forEach((q) => add(bucket, m.brake, fromPositions(q.positions, q.normals)));
    [[AXLE - 0.47, 0.84], [-AXLE - 0.46, 0.83]].forEach(([z, x]) => add(bucket, m.black, new BoxGeometry(0.27, 0.4, 0.018).rotateX(0.12).translate(side * x, 0.285, z)));
  });

  const wing = (z: number, y: number, chord: number, span: number) =>
    sideShape([[z + chord / 2, y - 0.005], [z + chord * 0.3, y + 0.022], [z - chord / 2, y + 0.052], [z - chord / 2, y + 0.04], [z - chord * 0.1, y - 0.012], [z + chord * 0.4, y - 0.022]], 0, span, 0.004);
  add(bucket, m.carbon, wing(-1.78, 1.45, 0.45, 1.6));
  add(bucket, m.carbon, wing(-1.9, 1.22, 0.24, 1.36));
  add(bucket, m.wingWord, new PlaneGeometry(1.45, 0.14).rotateY(Math.PI).translate(0, 1.455, -2.022));
  add(bucket, m.carbon, new BoxGeometry(1.6, 0.15, 0.012).translate(0, 1.455, -2.01));
  [1, -1].forEach((side) => {
    add(bucket, m.carbon, sideShape([[-1.48, 1.45], [-1.62, 1.5], [-1.95, 1.54], [-2.06, 1.49], [-2.07, 1.3], [-2.01, 1.18], [-1.92, 1.16], [-1.86, 1.26], [-1.76, 1.36], [-1.56, 1.39]], side * 0.81, 0.014, 0.004));
    add(bucket, m.carbon, sideShape([[-1.3, 1.3], [-1.52, 1.29], [-1.86, 1.42], [-1.68, 1.445]], side * 0.34, 0.025));
    add(bucket, m.carbon, sideShape([[-1.55, 1.12], [-1.95, 1.0], [-1.98, 1.22], [-1.82, 1.24]], side * 0.66, 0.018));
  });
  [[0.05, 0.034], [0.019, 0.033], [0.043, 0.014]].forEach(([rx, ry], i) => {
    add(bucket, m.chrome, new TorusGeometry(1, 0.11, 6, 32).scale(rx, ry, 0.04).translate(0, 0.91 + (i === 2 ? 0.01 : 0), -1.99));
  });
  [1, -1].forEach((side) => {
    add(bucket, m.endplate, new PlaneGeometry(0.26, 0.085).rotateY((side * Math.PI) / 2).translate(side * 0.824, 1.4, -1.86));
  });
  add(bucket, m.black, tube([[0, 1.39, -0.85], [0, 1.64, -0.95]], 0.006));
};

const buildDetails = (bucket: Bucket, m: Materials) => {
  [1, -1].forEach((side) => {
    add(bucket, m.carbon, sideShape([[0.88, 0.16], [0.88, 0.27], [0.6, 0.29], [-0.85, 0.29], [-0.9, 0.18]], side * 0.855, 0.075, 0.015));
    add(bucket, m.black, new RoundedBoxGeometry(0.025, 0.028, 0.17, 2, 0.01).translate(side * 0.862, 0.85, -0.3));
    [AXLE, -AXLE].forEach((z) => {
      const liner = new CylinderGeometry(0.425, 0.425, 0.5, 32, 1, true, 0, Math.PI).rotateZ(Math.PI / 2).rotateX(-Math.PI / 2);
      add(bucket, m.black, liner.translate(side * 0.66, 0.325, z));
      add(bucket, m.black, new CylinderGeometry(0.425, 0.425, 0.02, 32).rotateZ(Math.PI / 2).translate(side * 0.41, 0.33, z));
      const crown = z > 0 ? 0.868 : 0.895;
      const arc = range(-1.45, 1.45, 24).map((a): [number, number] => [z + Math.sin(a) * 0.41, 0.325 + Math.cos(a) * 0.41]);
      const outline: [number, number][] = [...arc, [z + 0.53, 0.27], [z + 0.49, 0.62], [z + 0.34, crown - 0.02], [z + 0.2, crown], [z - 0.24, crown], [z - 0.4, crown - 0.04], [z - 0.5, 0.64], [z - 0.54, 0.27]];
      addFlank(bucket, m.paint, side, sideShape(outline, side * 0.9, 0.11, 0.022));
      add(bucket, m.carbon, tube(arc.map(([az, ay]): [number, number, number] => [side * 0.978, ay, az]), 0.013, 48));
    });
  });
  add(bucket, m.black, new BoxGeometry(1.5, 0.04, 2.0).translate(0, 0.24, 0));
  add(bucket, m.black, new BoxGeometry(1.2, 0.3, 0.3).translate(0, 0.35, 1.9));
  add(bucket, m.black, new BoxGeometry(1.4, 0.45, 0.25).translate(0, 0.62, -1.78));

  add(bucket, m.paint.top, project(sideShape([[0.36, 1.37], [0.32, 1.458], [0.0, 1.452], [-0.35, 1.4]], 0, 0.34, 0.015), 'top'));
  add(bucket, m.black, new BoxGeometry(0.33, 0.055, 0.02).translate(0, 1.418, 0.35));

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
    const a = corner({ side, k }, 0.56);
    const b = corner(next, 0.56);
    const c = corner(next, 0.45);
    const d = corner({ side, k }, 0.45);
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
    add(bucket, m.helmet, new SphereGeometry(0.125, 24, 16).translate(x, 1.16, -0.4));
    add(bucket, m.black, new SphereGeometry(0.128, 24, 8, 0.9, 1.35, 1.3, 0.45).translate(x, 1.16, -0.4));
  });
  add(bucket, m.black, new TorusGeometry(0.15, 0.022, 8, 32).rotateX(-0.3).translate(0.34, 0.92, 0.33));
  [1, -1].forEach((side) => {
    add(bucket, m.cage, tube([[side * 0.7, 0.35, 0.85], [side * 0.68, 0.95, 0.76], [side * 0.5, 1.29, 0.4], [side * 0.5, 1.31, -0.75], [side * 0.62, 0.9, -1.3], [side * 0.62, 0.45, -1.4]], 0.025, 64));
    add(bucket, m.cage, tube([[side * 0.72, 0.4, -0.72], [side * 0.66, 1.0, -0.72], [side * 0.5, 1.31, -0.72]], 0.025));
    add(bucket, m.cage, tube([[side * 0.5, 1.3, -0.75], [-side * 0.62, 0.55, -1.38]], 0.02));
  });
  add(bucket, m.cage, tube([[-0.5, 1.31, -0.72], [0.5, 1.31, -0.72]], 0.025));
  add(bucket, m.cage, tube([[-0.5, 1.295, 0.39], [0.5, 1.295, 0.39]], 0.022));
};

export const createCar = (): Car => {
  const materials = createMaterials();
  const root = new Group();
  const body = new Group();
  root.add(body);

  const bucket: Bucket = new Map();
  [buildShell, buildFront, buildRear, buildDetails, buildInterior].forEach((build) => build(bucket, materials));
  flush(bucket, body, true);

  const wheel = createWheelFactory();
  const wheels = { fl: wheel(0.81, AXLE), fr: wheel(-0.81, AXLE), rl: wheel(0.81, -AXLE), rr: wheel(-0.81, -AXLE) };
  Object.values(wheels).forEach(({ steer }) => root.add(steer));

  return { root, body, wheels, brakeLight: materials.brake };
};
