import {
  BufferAttribute,
  BufferGeometry,
  DoubleSide,
  InstancedMesh,
  Matrix4,
  MeshStandardMaterial,
  Quaternion,
  Vector3,
} from 'three';
import type { TreeCollider } from '../trees';
import { paintTexture, randomFrom, type Site } from './shared';

const VARIANTS = [{ seed: 5 }, { seed: 19 }, { seed: 42 }];
const UP = new Vector3(0, 1, 0);

type Random = ReturnType<typeof randomFrom>;

const paintBark = (context: CanvasRenderingContext2D) => {
  const random = randomFrom(9);
  context.fillStyle = '#d9d5cc';
  context.fillRect(0, 0, 512, 1024);
  for (let stain = 0; stain < 500; stain++) {
    const tone = random();
    context.fillStyle = tone < 0.5 ? 'rgba(150,140,128,0.12)' : 'rgba(250,248,244,0.2)';
    context.fillRect(random() * 560 - 48, random() * 1024, 40 + random() * 160, 1 + random() * 12);
  }
  for (let mark = 0; mark < 330; mark++) {
    const x = random() * 512;
    const y = random() * 1024;
    const width = 8 + random() ** 2 * 90;
    context.fillStyle = `rgba(48,42,38,${0.35 + random() * 0.5})`;
    for (const wrap of [0, -512]) {
      context.beginPath();
      context.ellipse(x + wrap, y, width / 2, 1 + random() * 2.6, 0, 0, Math.PI * 2);
      context.fill();
    }
  }
  for (let scar = 0; scar < 9; scar++) {
    const x = 60 + random() * 390;
    const y = 50 + random() * 920;
    const width = 26 + random() * 50;
    for (let layer = 0; layer < 26; layer++) {
      const along = layer / 25 - 0.5;
      context.fillStyle = 'rgba(30,26,24,0.72)';
      const reach = width * (1 - Math.abs(along) * 1.8) * (0.75 + random() * 0.5);
      context.fillRect(x - reach / 2 + (random() - 0.5) * 6, y + along * width * 0.9, reach, 2.5);
    }
  }
};

const paintTwigs = (context: CanvasRenderingContext2D) => {
  const random = randomFrom(31);
  const grow = (twig: { x: number; y: number; angle: number; length: number; width: number; depth: number }) => {
    const steps = 9;
    const step = twig.length / steps;
    let { x, y, angle } = twig;
    for (let segment = 0; segment < steps; segment++) {
      angle += (random() - 0.5) * 0.22 - Math.sin(angle) * 0.03;
      const nextX = x + Math.sin(angle) * step;
      const nextY = y - Math.cos(angle) * step;
      const width = twig.width * (1 - (segment / steps) * 0.55);
      context.lineWidth = width;
      context.strokeStyle = twig.depth === 0 ? '#4a3932' : '#54403a';
      context.beginPath();
      context.moveTo(x, y);
      context.lineTo(nextX, nextY);
      context.stroke();
      context.lineWidth = width * 0.45;
      context.strokeStyle = 'rgba(226,233,243,0.75)';
      context.beginPath();
      context.moveTo(x - width * 0.3, y - width * 0.2);
      context.lineTo(nextX - width * 0.3, nextY - width * 0.2);
      context.stroke();
      x = nextX;
      y = nextY;
      if (twig.depth === 3 || segment === 0) continue;
      const side = segment % 2 === 0 ? 1 : -1;
      const reach = twig.length * (0.62 - segment * 0.045) * (0.7 + random() * 0.5);
      grow({ x, y, angle: angle + side * (0.4 + random() * 0.4), length: reach, width: Math.max(2.6, width * 0.62), depth: twig.depth + 1 });
    }
  };
  context.lineCap = 'round';
  grow({ x: 512, y: 1020, angle: 0, length: 900, width: 9, depth: 0 });
};

const growBirch = (seed: number) => {
  const random: Random = randomFrom(seed);
  const bark = { positions: [] as number[], normals: [] as number[], uvs: [] as number[], colors: [] as number[], indices: [] as number[] };
  const twigs = { positions: [] as number[], normals: [] as number[], uvs: [] as number[], indices: [] as number[] };

  const sweep = (limb: { points: Vector3[]; radii: number[]; sides: number; tone: (step: number) => number }) => {
    const base = bark.positions.length / 3;
    let length = 0;
    limb.points.forEach((point, step) => {
      const previous = limb.points[Math.max(0, step - 1)];
      const next = limb.points[Math.min(limb.points.length - 1, step + 1)];
      const direction = next.clone().sub(previous).normalize();
      const across = new Vector3().crossVectors(direction, new Vector3(0.13, 0.05, 1)).normalize();
      const over = new Vector3().crossVectors(across, direction);
      length += point.distanceTo(previous);
      const tone = limb.tone(step);
      for (let side = 0; side <= limb.sides; side++) {
        const angle = (side / limb.sides) * Math.PI * 2;
        const normal = across.clone().multiplyScalar(Math.cos(angle)).addScaledVector(over, Math.sin(angle));
        const vertex = point.clone().addScaledVector(normal, limb.radii[step]);
        bark.positions.push(vertex.x, vertex.y, vertex.z);
        bark.normals.push(normal.x, normal.y, normal.z);
        bark.uvs.push(side / limb.sides, length / 1.5);
        bark.colors.push(tone, tone * 0.98, tone * 0.96);
      }
    });
    const ring = limb.sides + 1;
    for (let step = 0; step < limb.points.length - 1; step++) {
      for (let side = 0; side < limb.sides; side++) {
        const a = base + step * ring + side;
        bark.indices.push(a, a + 1, a + ring, a + 1, a + ring + 1, a + ring);
      }
    }
  };

  const hang = (origin: Vector3, direction: Vector3, length: number) => {
    const base = twigs.positions.length / 3;
    const roll = random() * Math.PI;
    const side = new Vector3().crossVectors(direction, new Vector3(Math.cos(roll), 0.2, Math.sin(roll))).normalize();
    for (let step = 0; step <= 2; step++) {
      const along = step / 2;
      const centre = origin.clone().addScaledVector(direction, along * length);
      centre.y -= along * along * length * 0.42;
      for (const edge of [-1, 1]) {
        const corner = centre.clone().addScaledVector(side, edge * length * 0.42);
        const normal = new Vector3(corner.x, 1.2, corner.z).normalize();
        twigs.positions.push(corner.x, corner.y, corner.z);
        twigs.normals.push(normal.x, normal.y, normal.z);
        twigs.uvs.push(0.5 + edge * 0.5, along);
      }
    }
    twigs.indices.push(base, base + 1, base + 2, base + 1, base + 3, base + 2, base + 2, base + 3, base + 4, base + 3, base + 5, base + 4);
  };

  const height = 9.5 + random() * 3.5;
  const bendAngle = random() * Math.PI * 2;
  const trunk = Array.from({ length: 15 }, (_, step) => {
    const along = step / 14;
    const bend = 0.7 * along * along + 0.1 * Math.sin(along * 9 + seed);
    return new Vector3(Math.cos(bendAngle) * bend, along * height, Math.sin(bendAngle) * bend);
  });
  const trunkRadius = (along: number) => 0.012 + 0.115 * (1 - along) ** 0.85 + 0.05 * Math.exp(-along * 28);
  sweep({
    points: trunk,
    radii: trunk.map((_, step) => trunkRadius(step / 14)),
    sides: 9,
    tone: (step) => (step === 0 ? 0.45 : Math.max(0.4, 1 - Math.max(0, step - 9) * 0.12)),
  });

  const limbs = 20;
  for (let limb = 0; limb < limbs; limb++) {
    const along = 0.24 + (limb / limbs) * 0.72;
    const at = along * 14;
    const origin = trunk[Math.floor(at)].clone().lerp(trunk[Math.min(14, Math.floor(at) + 1)], at % 1);
    const turn = limb * 2.4 + random() * 0.7;
    const outward = new Vector3(Math.cos(turn), 0, Math.sin(turn));
    const reach = (0.75 + random() * 0.5) * (1.1 + 2.2 * Math.sin(Math.min(1, (1 - along) * 1.5) * Math.PI * 0.5));
    const points = Array.from({ length: 6 }, (_, step) => {
      const out = step / 5;
      const wander = (random() - 0.5) * 0.16 * out;
      return origin
        .clone()
        .addScaledVector(outward, out * reach * 0.62)
        .add(new Vector3(wander, reach * (0.95 * out - 0.42 * out * out), -wander));
    });
    const thickness = trunkRadius(along) * 0.42;
    sweep({ points, radii: points.map((_, step) => Math.max(0.006, thickness * (1 - step / 5.6))), sides: 4, tone: (step) => 0.5 - step * 0.05 });

    for (let spray = 0; spray < 11; spray++) {
      const position = 0.9 + (spray / 10) * 4.1;
      const joint = Math.min(4, Math.floor(position));
      const start = points[joint].clone().lerp(points[joint + 1], position - joint);
      const direction = outward
        .clone()
        .applyAxisAngle(UP, (random() - 0.5) * 2.3)
        .add(new Vector3(0, 0.15 + random() * 0.7, 0))
        .normalize();
      hang(start, direction, (0.85 + random() * 0.75) * (0.6 + reach * 0.17));
    }
  }

  const trunkGeometry = new BufferGeometry();
  trunkGeometry.setAttribute('position', new BufferAttribute(new Float32Array(bark.positions), 3));
  trunkGeometry.setAttribute('normal', new BufferAttribute(new Float32Array(bark.normals), 3));
  trunkGeometry.setAttribute('uv', new BufferAttribute(new Float32Array(bark.uvs), 2));
  trunkGeometry.setAttribute('color', new BufferAttribute(new Float32Array(bark.colors), 3));
  trunkGeometry.setIndex(bark.indices);
  const twigGeometry = new BufferGeometry();
  twigGeometry.setAttribute('position', new BufferAttribute(new Float32Array(twigs.positions), 3));
  twigGeometry.setAttribute('normal', new BufferAttribute(new Float32Array(twigs.normals), 3));
  twigGeometry.setAttribute('uv', new BufferAttribute(new Float32Array(twigs.uvs), 2));
  twigGeometry.setIndex(twigs.indices);
  return { trunkGeometry, twigGeometry };
};

export const createBirches = () => {
  const barkTexture = paintTexture({ width: 512, height: 1024, colors: 'srgb', paint: paintBark });
  const barkMaterial = new MeshStandardMaterial({ map: barkTexture, bumpMap: barkTexture, bumpScale: 1.5, vertexColors: true, roughness: 0.75, side: DoubleSide });
  const twigMaterial = new MeshStandardMaterial({
    map: paintTexture({ width: 1024, height: 1024, colors: 'srgb', paint: paintTwigs }),
    alphaTest: 0.4,
    alphaToCoverage: true,
    side: DoubleSide,
    roughness: 0.9,
  });
  twigMaterial.onBeforeCompile = (shader) => {
    shader.fragmentShader = shader.fragmentShader.replace('#include <map_fragment>', `
      vec4 twig = texture2D( map, vMapUv );
      vec2 texels = vMapUv * 1024.0;
      float mip = max( 0.0, 0.5 * log2( max( dot( dFdx( texels ), dFdx( texels ) ), dot( dFdy( texels ), dFdy( texels ) ) ) ) );
      diffuseColor.rgb *= twig.rgb / max( twig.a, 0.06 );
      diffuseColor.a = min( 1.0, twig.a * ( 1.0 + mip * 0.4 ) );
    `);
  };
  const variants = VARIANTS.map(({ seed }) => growBirch(seed));

  const scatter = (site: Site, colliders: TreeCollider[]) => {
    const random = randomFrom(site.index * 3407 + 29);
    if (random() > 0.4) return [];

    const side = random() < 0.5 ? -1 : 1;
    const spread = random();
    const centreOffset = 10 + spread * spread * 30;
    const centreZ = site.startZ + 6 + random() * 28;
    const matrices: Matrix4[][] = VARIANTS.map(() => []);
    const count = 3 + Math.floor(random() * 5);
    for (let tree = 0; tree < count; tree++) {
      const offset = side * Math.min(45, Math.max(8, centreOffset + (random() - 0.5) * 11));
      const position = site.placeAt(centreZ + (random() - 0.5) * 12, offset);
      const size = 0.65 + random() * 0.5;
      const lean = new Quaternion().setFromAxisAngle(new Vector3(random() - 0.5, 0, random() - 0.5).normalize(), random() * 0.08);
      const rotation = new Quaternion().setFromAxisAngle(UP, random() * Math.PI * 2).premultiply(lean);
      position.y -= 0.15;
      matrices[Math.floor(random() * VARIANTS.length)].push(new Matrix4().compose(position, rotation, new Vector3(size, size, size)));
      colliders.push({ x: position.x + site.originX, z: position.z + site.startZ, radius: 0.16 * size });
    }

    return matrices.flatMap((group, variant) => {
      if (group.length === 0) return [];
      const trunks = new InstancedMesh(variants[variant].trunkGeometry, barkMaterial, group.length);
      const crowns = new InstancedMesh(variants[variant].twigGeometry, twigMaterial, group.length);
      group.forEach((matrix, instance) => {
        trunks.setMatrixAt(instance, matrix);
        crowns.setMatrixAt(instance, matrix);
      });
      trunks.name = 'birches';
      return [trunks, crowns];
    });
  };

  return { scatter };
};
