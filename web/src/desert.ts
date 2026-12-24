import { BufferAttribute, BufferGeometry } from './engine/geometry';
import { createMaterial } from './engine/material';
import { Color, Matrix4, Quaternion, Vector3 } from './engine/math';
import { Group, InstancedMesh } from './engine/scene';
import { noise, type Road } from './road';
import { paintTexture } from './scenery/shared';
import { CHUNK_LENGTH } from './terrain';
import { randomFrom, type TreeCollider } from './trees';

const UP = new Vector3(0, 1, 0);
const SHRUBS = 210;
const SHRUB_DISTANCE = 260;
const FRONDS = 20;

const collectQuads = () => {
  const [positions, normals, uvs, indices]: number[][] = [[], [], [], []];
  const addStrip = (rows: { left: Vector3; right: Vector3; normal: Vector3; v: number }[], [u0, u1]: [number, number]) => {
    const base = positions.length / 3;
    rows.forEach(({ left, right, normal, v }, row) => {
      positions.push(...left.toArray(), ...right.toArray());
      normals.push(...normal.toArray(), ...normal.toArray());
      uvs.push(u0, v, u1, v);
      if (row === 0) return;
      const corner = base + row * 2;
      indices.push(corner - 2, corner - 1, corner, corner - 1, corner + 1, corner);
    });
  };
  const build = () => {
    const geometry = new BufferGeometry();
    geometry.setAttribute('position', new BufferAttribute(new Float32Array(positions), 3));
    geometry.setAttribute('normal', new BufferAttribute(new Float32Array(normals), 3));
    geometry.setAttribute('uv', new BufferAttribute(new Float32Array(uvs), 2));
    geometry.setIndex(indices);
    return geometry;
  };
  return { addStrip, build };
};

const paintShrub = (context: CanvasRenderingContext2D) => {
  const random = randomFrom(31);
  context.lineCap = 'round';
  const grow = (x: number, y: number, options: { angle: number; length: number; width: number }) => {
    const { angle, length, width } = options;
    const endX = x + Math.sin(angle) * length;
    const endY = y - Math.cos(angle) * length;
    const tone = 70 + random() * 45;
    context.strokeStyle = `rgb(${tone + 18},${tone},${tone * 0.66})`;
    context.lineWidth = width;
    context.beginPath();
    context.moveTo(x, y);
    context.quadraticCurveTo(x + Math.sin(angle * 0.5) * length * 0.5, y - length * 0.4, endX, endY);
    context.stroke();
    if (width > 1.6) {
      for (let branch = 0; branch < 3; branch++) grow(endX, endY, { angle: angle + (random() - 0.5) * 1.5, length: length * (0.55 + random() * 0.3), width: width * 0.6 });
      return;
    }
    for (let leaf = 0; leaf < 7; leaf++) {
      const green = 95 + random() * 60;
      context.fillStyle = `rgb(${green * 1.02},${green},${green * 0.56})`;
      context.beginPath();
      context.ellipse(endX + (random() - 0.5) * 34, endY + (random() - 0.5) * 34, 3 + random() * 5, 2 + random() * 2.5, random() * 3, 0, Math.PI * 2);
      context.fill();
    }
  };
  for (let stem = 0; stem < 17; stem++) grow(256 + (random() - 0.5) * 60, 508, { angle: (stem / 16 - 0.5) * 2.3, length: 120 + random() * 70, width: 7 });
};

const paintFrond = (context: CanvasRenderingContext2D) => {
  const random = randomFrom(12);
  context.lineCap = 'round';
  for (let leaflet = 0; leaflet < 150; leaflet++) {
    const along = leaflet / 149;
    const y = 1010 - along * 960;
    const reach = 118 * Math.sin(Math.min(1, along * 2.2 + 0.18) * Math.PI * 0.5) * (1 - along ** 4 * 0.75);
    for (const side of [-1, 1]) {
      const green = 66 + random() * 52;
      const isDry = random() < 0.1;
      context.strokeStyle = isDry ? '#9c8450' : `rgb(${green * 0.86},${green},${green * 0.45})`;
      context.lineWidth = 4 + random() * 2;
      context.beginPath();
      context.moveTo(128, y);
      context.quadraticCurveTo(128 + side * reach * 0.55, y - 28, 128 + side * reach * (0.85 + random() * 0.15), y - 40 - random() * 26);
      context.stroke();
    }
  }
  context.strokeStyle = '#8f8a4e';
  context.lineWidth = 7;
  context.beginPath();
  context.moveTo(128, 1024);
  context.lineTo(128, 40);
  context.stroke();
};

const paintPalmBark = (context: CanvasRenderingContext2D) => {
  const random = randomFrom(8);
  context.fillStyle = '#7d6648';
  context.fillRect(0, 0, 256, 256);
  for (let row = 0; row < 8; row++) {
    for (let scale = 0; scale < 9; scale++) {
      const x = scale * 32 + (row % 2) * 16 - 16;
      const shade = 70 + random() * 45;
      context.fillStyle = `rgb(${shade * 1.25},${shade},${shade * 0.7})`;
      context.beginPath();
      context.moveTo(x, row * 32);
      context.lineTo(x + 30, row * 32);
      context.lineTo(x + 15, row * 32 + 30);
      context.fill();
    }
  }
};

const buildShrub = () => {
  const quads = collectQuads();
  for (let blade = 0; blade < 4; blade++) {
    const angle = (blade / 4) * Math.PI + 0.3;
    const across = new Vector3(Math.cos(angle), 0, Math.sin(angle));
    const lean = new Vector3(-Math.sin(angle), 0, Math.cos(angle)).multiplyScalar(0.12 * (blade % 2 === 0 ? 1 : -1));
    const rows = [0, 1].map((v) => {
      const centre = lean.clone().multiplyScalar(v).add(new Vector3(0, v * 0.85 - 0.04, 0));
      return { left: centre.clone().addScaledVector(across, -0.65), right: centre.clone().addScaledVector(across, 0.65), normal: UP, v };
    });
    quads.addStrip(rows, [0, 1]);
  }
  return quads.build();
};

const buildPalm = (seed: number) => {
  const random = randomFrom(seed);
  const sway = new Vector3(0.5 + random() * 0.8, 0, (random() - 0.5) * 0.8);
  const height = 6.4 + random() * 2;
  const trunkAt = (along: number) => sway.clone().multiplyScalar(along * along).add(new Vector3(0, along * height, 0));

  const trunk = collectQuads();
  const sides = 9;
  for (let side = 0; side < sides; side++) {
    const directions = [side + 1, side].map((turn) => new Vector3(Math.cos((turn / sides) * Math.PI * 2), 0, Math.sin((turn / sides) * Math.PI * 2)));
    const rows = Array.from({ length: 11 }, (_, step) => {
      const along = step / 10;
      const radius = 0.15 + 0.1 * (1 - along) ** 6 + 0.02 * (1 - along);
      const [left, right] = directions.map((direction) => trunkAt(along).addScaledVector(direction, radius).add(new Vector3(0, step === 0 ? -0.5 : 0, 0)));
      return { left, right, normal: directions[0].clone().add(directions[1]).normalize(), v: along * 9 };
    });
    trunk.addStrip(rows, [side / 3, (side + 1) / 3]);
  }

  const crown = collectQuads();
  const top = trunkAt(1);
  for (let frond = 0; frond < FRONDS; frond++) {
    const angle = frond * 2.4 + random() * 0.3;
    const lift = 1.05 - (frond / FRONDS) * 1.5;
    const reach = 2.5 + random() * 0.7;
    const outward = new Vector3(Math.cos(angle), 0, Math.sin(angle));
    const across = new Vector3(-outward.z, 0, outward.x);
    const spine = Array.from({ length: 7 }, (_, step) => {
      const along = step / 6;
      return top.clone().addScaledVector(outward, along * reach * Math.cos(lift * 0.6)).add(new Vector3(0, along * reach * Math.sin(lift) - along * along * 1.75, 0));
    });
    for (const side of [-1, 1]) {
      const rows = spine.map((centre, step) => {
        const edge = centre.clone().addScaledVector(across, side * 0.42).add(new Vector3(0, -0.2, 0));
        const normal = new Vector3(0, 1, 0).addScaledVector(across, side * 0.4).addScaledVector(outward, 0.3).normalize();
        return { left: side < 0 ? edge : centre, right: side < 0 ? centre : edge, normal, v: step / 6 };
      });
      crown.addStrip(rows, side < 0 ? [0, 0.5] : [0.5, 1]);
    }
  }
  return { trunk: trunk.build(), crown: crown.build() };
};

export const createDesert = (road: Road) => {
  const foliage = { alphaTest: 0.35, hasAlphaToCoverage: true, isDoubleSided: true, roughness: 0.95 };
  const shrubMaterial = createMaterial({ ...foliage, map: paintTexture({ width: 512, height: 512, colors: 'srgb', paint: paintShrub }) });
  const frondMaterial = createMaterial({ ...foliage, map: paintTexture({ width: 256, height: 1024, colors: 'srgb', paint: paintFrond }) });
  const bark = paintTexture({ width: 256, height: 256, colors: 'srgb', paint: paintPalmBark });
  const barkMaterial = createMaterial({ map: bark, bumpMap: bark, bumpScale: 2, roughness: 0.95 });
  const shrub = buildShrub();
  const palms = [3, 14, 27].map(buildPalm);

  const createDesertChunk = (index: number) => {
    const random = randomFrom(index * 7919 + 47);
    const startZ = index * CHUNK_LENGTH;
    const originX = road.at(startZ).x;
    const group = new Group();
    group.position.set(originX, 0, startZ);
    const colliders: TreeCollider[] = [];

    const stand = (x: number, z: number, options: { size: number; clearance: number; sink: number }) => {
      const place = road.locate(x, z);
      if (place.distance < place.row.halfWidth + options.clearance || road.isOpenGround(place)) return null;
      const position = new Vector3(x - originX, road.heightFrom(place, x, z, 1) - options.sink, z - startZ);
      const spin = new Quaternion().setFromAxisAngle(UP, random() * Math.PI * 2);
      const height = options.size * (0.8 + random() * 0.4);
      return new Matrix4().compose(position, spin, new Vector3(options.size, height, options.size));
    };

    const shrubs: Matrix4[] = [];
    for (let attempt = 0; attempt < SHRUBS; attempt++) {
      const side = random() < 0.5 ? -1 : 1;
      const x = originX + side * (5 + random() ** 1.6 * 150);
      const z = startZ + random() * CHUNK_LENGTH;
      if (noise(x / 42 + 9, z / 42) + 0.5 * noise(x / 11, z / 11) < random() * 0.9 - 0.15) continue;
      const matrix = stand(x, z, { size: 0.5 + random() ** 2 * 1.5, clearance: 1.9, sink: 0.05 });
      if (matrix) shrubs.push(matrix);
    }

    const groves: Matrix4[][] = palms.map(() => []);
    if (random() < 0.34) {
      const side = random() < 0.5 ? -1 : 1;
      const centre = { x: road.at(startZ + CHUNK_LENGTH / 2).x + side * (16 + random() * 34), z: startZ + random() * CHUNK_LENGTH };
      const count = 2 + Math.floor(random() * 7);
      for (let palm = 0; palm < count; palm++) {
        const x = centre.x + (random() - 0.5) * 20;
        const z = centre.z + (random() - 0.5) * 20;
        const matrix = stand(x, z, { size: 0.75 + random() * 0.45, clearance: 4.3, sink: 0.1 });
        if (!matrix) continue;
        groves[Math.floor(random() * palms.length)].push(matrix);
        colliders.push({ x, z, radius: 0.25 });
      }
    }

    const shrubMesh = new InstancedMesh(shrub, shrubMaterial, {
      matrices: shrubs,
      colors: shrubs.map((_, instance) => {
        const tone = 0.75 + 0.45 * Math.abs(Math.sin(instance * 7.3));
        return new Color(tone * 1.08, tone, tone * 0.86);
      }),
    });
    const palmMeshes = groves.flatMap((matrices, kind) => [
      new InstancedMesh(palms[kind].trunk, barkMaterial, { matrices }),
      new InstancedMesh(palms[kind].crown, frondMaterial, { matrices }),
    ]);
    const meshes = [shrubMesh, ...palmMeshes];
    for (const mesh of meshes) {
      mesh.receiveShadow = true;
      mesh.castShadow = true;
    }
    group.add(...meshes);

    const setDistance = (distance: number) => {
      shrubMesh.visible = distance < SHRUB_DISTANCE;
      for (const mesh of meshes) mesh.castShadow = distance < 150;
    };
    const dispose = () => {
      for (const mesh of meshes) mesh.dispose();
    };
    return { group, colliders, setDistance, dispose };
  };

  return { createChunk: createDesertChunk };
};
