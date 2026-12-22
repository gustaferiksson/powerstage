import {
  BufferAttribute,
  BufferGeometry,
  CanvasTexture,
  Color,
  CylinderGeometry,
  DoubleSide,
  Group,
  ImageLoader,
  InstancedMesh,
  type Material,
  Matrix4,
  MeshStandardMaterial,
  Quaternion,
  RepeatWrapping,
  SRGBColorSpace,
  TextureLoader,
  Vector3,
} from 'three';
import barkUrl from './assets/bark.jpg';
import twigUrl from './assets/fir-twig.webp';
import { noise, roadRow, smoothstep, terrainHeight } from './road';
import { CHUNK_LENGTH } from './terrain';

const TWIGS = [
  { x: 620, y: 805, width: 715, height: 785, stemX: 982, stemY: 1583 },
  { x: 1310, y: 920, width: 655, height: 780, stemX: 1613, stemY: 1697 },
  { x: 1330, y: 65, width: 595, height: 695, stemX: 1656, stemY: 752 },
];
const NEAR_TREES = 230;
const FAR_TREES = 240;
const NEAR_DISTANCE = 62;
const DETAIL_DISTANCE = 80;
const SPARSE_DISTANCE = 230;

export type TreeCollider = { x: number; z: number; radius: number };
export type Forest = Awaited<ReturnType<typeof createForest>>;

export const forestDensityAt = (x: number, z: number) =>
  noise(x / 85 + 40, z / 85) + 0.45 * noise(x / 24, z / 24) + 0.42;

export const randomFrom = (seed: number) => {
  let state = seed | 0;
  return () => {
    state = (state + 0x6d2b79f5) | 0;
    const a = Math.imul(state ^ (state >>> 15), 1 | state);
    const b = (a + Math.imul(a ^ (a >>> 7), 61 | a)) ^ a;
    return ((b ^ (b >>> 14)) >>> 0) / 4294967296;
  };
};

const paintBough = (twigs: HTMLImageElement) => {
  const canvas = document.createElement('canvas');
  canvas.width = 1024;
  canvas.height = 1024;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  const random = randomFrom(4);

  context.strokeStyle = '#3a2c20';
  context.lineCap = 'round';
  for (let segment = 0; segment < 20; segment++) {
    context.lineWidth = 15 - segment * 0.6;
    context.beginPath();
    context.moveTo(512, 1020 - segment * 48);
    context.lineTo(512, 1020 - (segment + 1) * 48);
    context.stroke();
  }

  for (let step = 0; step < 34; step++) {
    const along = step / 33;
    const side = step % 2 === 0 ? 1 : -1;
    const twig = TWIGS[step % TWIGS.length];
    const size = (1 - along) * 330 + 190;
    const scale = size / twig.height;
    context.save();
    context.translate(512, 960 - along * 760);
    context.rotate(side * (1.15 - along * 0.75 + (random() - 0.5) * 0.3));
    context.drawImage(
      twigs, twig.x, twig.y, twig.width, twig.height,
      (twig.x - twig.stemX) * scale, (twig.y - twig.stemY) * scale, twig.width * scale, size,
    );
    context.restore();
  }

  context.globalCompositeOperation = 'source-atop';
  for (let blob = 0; blob < 420; blob++) {
    const along = random();
    const spread = (1 - along) * 330 + 70;
    const x = 512 + (random() + random() - 1) * spread;
    const y = 960 - along * 860;
    const radius = 14 + random() * 38;
    const snow = context.createRadialGradient(x, y, 0, x, y, radius);
    snow.addColorStop(0, 'rgba(238,243,250,0.92)');
    snow.addColorStop(0.6, 'rgba(232,239,248,0.6)');
    snow.addColorStop(1, 'rgba(230,238,248,0)');
    context.fillStyle = snow;
    context.fillRect(x - radius, y - radius, radius * 2, radius * 2);
  }

  const texture = new CanvasTexture(canvas);
  texture.colorSpace = SRGBColorSpace;
  texture.premultiplyAlpha = true;
  texture.anisotropy = 4;
  return texture;
};

const buildBoughs = (options: { seed: number; slenderness: number; whorls: number; boughsPerWhorl: number; rows: number; widen: number }) => {
  const { seed, slenderness, whorls, boughsPerWhorl, rows, widen } = options;
  const random = randomFrom(seed);
  const positions: number[] = [];
  const normals: number[] = [];
  const uvs: number[] = [];
  const shades: number[] = [];
  const indices: number[] = [];

  for (let whorl = 0; whorl < whorls; whorl++) {
    const height = 0.04 + 0.95 * (1 - (1 - whorl / (whorls - 1)) ** 1.3);
    const reach = ((1 - height) ** 0.8 * slenderness + 0.022) * (0.8 + random() * 0.4);
    const twist = random() * Math.PI * 2;

    for (let bough = 0; bough < boughsPerWhorl; bough++) {
      const angle = twist + ((bough + random() * 0.5) / boughsPerWhorl) * Math.PI * 2;
      const length = reach * (0.75 + random() * 0.4);
      const outX = Math.cos(angle);
      const outZ = Math.sin(angle);
      const halfWidth = length * 0.4 * widen;
      const base = positions.length / 3;
      const lift = height * 0.75 - 0.12;
      const boughHeight = height + (random() - 0.5) * 0.02;

      for (let row = 0; row <= rows; row++) {
        const along = row / rows;
        for (let column = -1; column <= 1; column++) {
          const across = column * halfWidth;
          const sag = along * lift * length - along * along * length * 0.62 - Math.abs(column) * halfWidth * 0.5;
          positions.push(outX * along * length - outZ * across, boughHeight + sag, outZ * along * length + outX * across);
          const normal = new Vector3(outX * 0.75 - outZ * column * 0.45, 0.7, outZ * 0.75 + outX * column * 0.45).normalize();
          normals.push(normal.x, normal.y, normal.z);
          uvs.push(0.5 + column * 0.46, 0.03 + along * 0.95);
          const shade = (0.3 + 0.7 * along) * (0.75 + 0.25 * height);
          shades.push(shade, shade, shade);
        }
      }
      for (let row = 0; row < rows; row++) {
        for (let column = 0; column < 2; column++) {
          const corner = base + row * 3 + column;
          indices.push(corner, corner + 3, corner + 1, corner + 1, corner + 3, corner + 4);
        }
      }
    }
  }

  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new BufferAttribute(new Float32Array(positions), 3));
  geometry.setAttribute('normal', new BufferAttribute(new Float32Array(normals), 3));
  geometry.setAttribute('uv', new BufferAttribute(new Float32Array(uvs), 2));
  geometry.setAttribute('color', new BufferAttribute(new Float32Array(shades), 3));
  geometry.setIndex(indices);
  return geometry;
};

const SPECIES = [
  { seed: 11, slenderness: 0.17 },
  { seed: 23, slenderness: 0.21 },
  { seed: 37, slenderness: 0.14 },
];

export const createForest = async () => {
  const [twigs, bark] = await Promise.all([
    new ImageLoader().loadAsync(twigUrl),
    new TextureLoader().loadAsync(barkUrl),
  ]);
  bark.colorSpace = SRGBColorSpace;
  bark.wrapS = RepeatWrapping;
  bark.wrapT = RepeatWrapping;
  bark.repeat.set(1, 7);

  const needles = new MeshStandardMaterial({
    map: paintBough(twigs),
    alphaTest: 0.5,
    alphaToCoverage: true,
    side: DoubleSide,
    vertexColors: true,
    roughness: 0.9,
    envMapIntensity: 0.8,
  });
  needles.onBeforeCompile = (shader) => {
    shader.fragmentShader = shader.fragmentShader.replace('#include <map_fragment>', `
      vec4 bough = texture2D( map, vMapUv );
      vec2 texels = vMapUv * 1024.0;
      float mip = max( 0.0, 0.5 * log2( max( dot( dFdx( texels ), dFdx( texels ) ), dot( dFdy( texels ), dFdy( texels ) ) ) ) );
      diffuseColor.rgb *= bough.rgb / max( bough.a, 0.06 );
      diffuseColor.a = min( 1.0, bough.a * ( 1.0 + mip * 0.32 ) );
    `);
  };
  const trunkMaterial = new MeshStandardMaterial({ map: bark, roughness: 1, color: 0x9a8f88 });
  const trunk = new CylinderGeometry(0.0008, 0.014, 0.94, 7, 1, true);
  trunk.translate(0, 0.47, 0);

  const species = SPECIES.map(({ seed, slenderness }) => ({
    detailed: buildBoughs({ seed, slenderness, whorls: 30, boughsPerWhorl: 6, rows: 2, widen: 1 }),
    simple: buildBoughs({ seed, slenderness, whorls: 19, boughsPerWhorl: 5, rows: 1, widen: 1.45 }),
    sparse: buildBoughs({ seed, slenderness, whorls: 12, boughsPerWhorl: 4, rows: 1, widen: 2 }),
  }));

  const createForestChunk = (index: number) => {
    const random = randomFrom(index * 7919 + 13);
    const startZ = index * CHUNK_LENGTH;
    const originX = roadRow(startZ).x;
    const group = new Group();
    group.position.set(originX, 0, startZ);
    const colliders: TreeCollider[] = [];
    const near: Matrix4[][] = SPECIES.map(() => []);
    const far: Matrix4[][] = SPECIES.map(() => []);

    for (let attempt = 0; attempt < NEAR_TREES + FAR_TREES; attempt++) {
      const isNear = attempt < NEAR_TREES;
      const side = random() < 0.5 ? -1 : 1;
      const spread = random();
      const offset = side * (isNear ? 7.2 + spread * (NEAR_DISTANCE - 7.2) : NEAR_DISTANCE + spread * 270);
      const z = startZ + random() * CHUNK_LENGTH;
      const kind = Math.floor(random() * SPECIES.length);
      const size = random();
      const spin = random() * Math.PI * 2;
      const row = roadRow(z);
      const x = row.x + offset / row.cos;
      if (forestDensityAt(x, z) < random() * 0.6) continue;

      const edge = smoothstep(7, 20, Math.abs(offset));
      const height = (3.2 + size * size * 5) * (1 - edge) + (8.5 + size * 11) * edge;
      const girth = height * (0.9 + random() * 0.35);
      const lean = new Quaternion().setFromAxisAngle(new Vector3(Math.cos(spin * 3), 0, Math.sin(spin * 3)), random() * 0.05);
      const rotation = new Quaternion().setFromAxisAngle(new Vector3(0, 1, 0), spin).premultiply(lean);
      const matrix = new Matrix4().compose(
        new Vector3(x - originX, terrainHeight(row, offset, 1) - 0.25, z - startZ),
        rotation,
        new Vector3(girth, height, girth),
      );
      if (isNear) near[kind].push(matrix);
      else far[kind].push(matrix);
      if (Math.abs(offset) < 30) colliders.push({ x, z, radius: 0.12 + height * 0.012 });
    }

    const plant = (matrices: Matrix4[], geometry: BufferGeometry, material: Material) => {
      const mesh = new InstancedMesh(geometry, material, matrices.length);
      matrices.forEach((matrix, instance) => {
        mesh.setMatrixAt(instance, matrix);
        const tone = 0.8 + 0.35 * Math.abs(Math.sin(instance * 12.9));
        mesh.setColorAt(instance, new Color(tone, tone, tone));
      });
      mesh.computeBoundingSphere();
      mesh.receiveShadow = true;
      group.add(mesh);
      return mesh;
    };

    const nearBoughs = near.map((matrices, kind) => plant(matrices, species[kind].simple, needles));
    const nearTrunks = near.map((matrices) => plant(matrices, trunk, trunkMaterial));
    far.forEach((matrices, kind) => plant(matrices, species[kind].sparse, needles));

    const setDistance = (distance: number) => {
      const isDetailed = distance < DETAIL_DISTANCE;
      const coarse = distance < SPARSE_DISTANCE ? 'simple' : 'sparse';
      nearBoughs.forEach((mesh, kind) => {
        mesh.geometry = species[kind][isDetailed ? 'detailed' : coarse];
        mesh.castShadow = distance < 150;
      });
      nearTrunks.forEach((mesh) => {
        mesh.visible = isDetailed;
        mesh.castShadow = isDetailed;
      });
    };

    const dispose = () => {
      group.children.forEach((mesh) => {
        if (mesh instanceof InstancedMesh) mesh.dispose();
      });
    };

    return { group, colliders, setDistance, dispose };
  };

  return { createForestChunk };
};
