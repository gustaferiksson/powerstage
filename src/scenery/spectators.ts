import { BufferAttribute, BufferGeometry, createCylinder, createPlane } from '../engine/geometry';
import { createMaterial } from '../engine/material';
import { Color, Matrix4, Quaternion, Vector3 } from '../engine/math';
import { Group, InstancedMesh, Mesh } from '../engine/scene';
import type { Texture } from '../engine/texture';
import { noise } from '../road';
import { randomFrom, type TreeCollider } from '../trees';
import type { StageId } from '../stages';
import { paintTexture, type Site } from './shared';

const CELL = 0.021;
const GRID = { x: 60, y: 104, z: 38 };
const ORIGIN = { x: -0.63, y: -0.03, z: -0.34 };
const JACKETS = {
  snow: [0x1f3d6b, 0xb3261e, 0x20242a, 0xd9731a, 0x3a5a3c, 0x5c6470, 0xd8b021, 0x1d6f7a, 0x6d2f4c, 0x24282e],
  sand: [0xe8e2d2, 0xd9cdb0, 0xb3261e, 0x2f6f8f, 0xf0ede6, 0xc98a3a, 0x5b7f6a, 0xe2d4b8],
};
const HATS = {
  snow: 'mix( mix( wool * wool * 0.3, vec3( 0.05 ), 0.5 ), vec3( 0.7 ), band * 0.8 )',
  sand: 'mix( vec3( 0.72, 0.64, 0.5 ), wool * wool * 0.6, step( 0.6, vOutfit.z ) )',
};
const TAPE_OFFSET = 7;
const TAPE_SPAN = 2.4;

type Point = [number, number, number];
type Arm = { elbow: Point; hand: Point };

type Pose = { left: Arm; right: Arm; hasPompom: boolean };

const POSES: Omit<Pose, 'hasPompom'>[] = [
  { left: { elbow: [-0.31, 1.13, -0.05], hand: [-0.2, 0.96, 0.14] }, right: { elbow: [0.31, 1.13, -0.05], hand: [0.2, 0.96, 0.14] } },
  { left: { elbow: [-0.28, 1.14, 0.06], hand: [-0.08, 1.2, 0.27] }, right: { elbow: [0.28, 1.14, 0.06], hand: [0.09, 1.24, 0.27] } },
  { left: { elbow: [-0.31, 1.13, -0.03], hand: [-0.27, 0.9, 0.08] }, right: { elbow: [0.38, 1.52, 0.08], hand: [0.42, 1.8, 0.14] } },
];

const smoothUnion = (a: number, b: number, blend: number) => {
  const mixing = Math.max(0, Math.min(1, 0.5 + (0.5 * (b - a)) / blend));
  return b * (1 - mixing) + a * mixing - blend * mixing * (1 - mixing);
};

const taperedCapsule = (point: Point, from: Point, to: Point, radii: [number, number]) => {
  const axis = [to[0] - from[0], to[1] - from[1], to[2] - from[2]];
  const away = [point[0] - from[0], point[1] - from[1], point[2] - from[2]];
  const along = (away[0] * axis[0] + away[1] * axis[1] + away[2] * axis[2]) / (axis[0] ** 2 + axis[1] ** 2 + axis[2] ** 2);
  const t = Math.max(0, Math.min(1, along));
  return Math.hypot(away[0] - axis[0] * t, away[1] - axis[1] * t, away[2] - axis[2] * t) - (radii[0] + (radii[1] - radii[0]) * t);
};

const measureFigure = (point: Point, pose: Pose) => {
  const [x, y, z] = point;
  const side = x < 0 ? -1 : 1;
  const folds = 0.008 * noise(x * 13 + 5, y * 17 + z * 9);

  const thigh = taperedCapsule(point, [side * 0.085, 0.9, 0], [side * 0.105, 0.5, 0.025], [0.1, 0.078]);
  const shin = taperedCapsule(point, [side * 0.105, 0.5, 0.025], [side * 0.12, 0.13, -0.01], [0.078, 0.078]);
  const trousers = smoothUnion(thigh, shin, 0.03) + folds;
  const boots = taperedCapsule(point, [side * 0.12, 0.05, -0.04], [side * 0.145, 0.04, 0.13], [0.058, 0.052]);

  const flattened: Point = [x, y, z * 1.3];
  const quilting = 0.006 * Math.abs(Math.sin(y * 34));
  const torso = taperedCapsule(flattened, [0, 0.93, 0], [0, 1.34, 0], [0.165, 0.18]);
  const shoulders = taperedCapsule(point, [-0.15, 1.39, -0.01], [0.15, 1.39, -0.01], [0.085, 0.085]);
  const collar = taperedCapsule(point, [0, 1.44, 0], [0, 1.555, 0.004], [0.088, 0.079]);
  const arm = x < 0 ? pose.left : pose.right;
  const upperArm = taperedCapsule(point, [side * 0.19, 1.39, -0.01], arm.elbow, [0.075, 0.066]);
  const forearm = taperedCapsule(point, arm.elbow, arm.hand, [0.066, 0.052]);
  const body = Math.max(smoothUnion(smoothUnion(torso, shoulders, 0.09), collar, 0.04), 0.83 - y);
  const jacket = smoothUnion(body, smoothUnion(upperArm, forearm, 0.025), 0.035) + folds - quilting;
  const reach: Point = [arm.hand[0] + (arm.hand[0] - arm.elbow[0]) * 0.28, arm.hand[1] + (arm.hand[1] - arm.elbow[1]) * 0.28, arm.hand[2] + (arm.hand[2] - arm.elbow[2]) * 0.28];
  const mittens = taperedCapsule(point, arm.hand, reach, [0.042, 0.046]);

  const face = (Math.hypot(x / 0.076, (y - 1.635) / 0.112, (z - 0.018) / 0.094) - 1) * 0.08;
  const nose = taperedCapsule(point, [0, 1.655, 0.105], [0, 1.622, 0.122], [0.009, 0.014]);
  const skin = smoothUnion(face, nose, 0.018);
  const dome = (Math.hypot(x / 0.094, (y - 1.69) / 0.115, z / 0.106) - 1) * 0.095;
  const pompom = Math.hypot(x, y - 1.825, z + 0.01) - 0.036 - 0.006 * noise(x * 90, y * 90 + z * 70);
  const cap = Math.max(dome, 1.655 - y + z * 0.4);
  const hat = pose.hasPompom ? Math.min(cap, pompom) : cap;

  return { jacket, trousers, hat, skin, dark: Math.min(boots, mittens) };
};

const distanceToFigure = (point: Point, pose: Pose) => {
  const parts = measureFigure(point, pose);
  return Math.min(smoothUnion(parts.jacket, parts.trousers, 0.012), parts.hat, parts.skin, parts.dark);
};

const sculptFigure = (pose: Pose) => {
  const strideY = GRID.x;
  const strideZ = GRID.x * GRID.y;
  const field = new Float32Array(strideZ * GRID.z);
  for (let cell = 0; cell < field.length; cell++) {
    const x = cell % GRID.x;
    const y = Math.floor(cell / strideY) % GRID.y;
    const z = Math.floor(cell / strideZ);
    field[cell] = distanceToFigure([ORIGIN.x + x * CELL, ORIGIN.y + y * CELL, ORIGIN.z + z * CELL], pose);
  }

  const vertexOf = new Int32Array(field.length).fill(-1);
  const positions: number[] = [];
  const normals: number[] = [];
  const garments: number[] = [];
  const indices: number[] = [];
  const strides = [1, strideY, strideZ];
  const corners = Array.from({ length: 8 }, (_, corner) => [corner & 1, (corner >> 1) & 1, corner >> 2]);
  const edges = corners.flatMap((_, corner) => [1, 2, 4].filter((bit) => !(corner & bit)).map((bit) => [corner, corner | bit]));

  for (let z = 1; z < GRID.z - 1; z++) {
    for (let y = 1; y < GRID.y - 1; y++) {
      for (let x = 1; x < GRID.x - 1; x++) {
        const cell = x + y * strideY + z * strideZ;
        const values = corners.map(([cx, cy, cz]) => field[cell + cx + cy * strideY + cz * strideZ]);
        const inside = values.filter((value) => value < 0).length;
        if (inside === 0 || inside === 8) continue;

        const centre: Point = [0, 0, 0];
        let crossings = 0;
        for (const [a, b] of edges) {
          if (values[a] < 0 === values[b] < 0) continue;
          const t = values[a] / (values[a] - values[b]);
          for (const axis of [0, 1, 2]) centre[axis] += corners[a][axis] + (corners[b][axis] - corners[a][axis]) * t;
          crossings++;
        }
        const point: Point = [
          ORIGIN.x + (x + centre[0] / crossings) * CELL,
          ORIGIN.y + (y + centre[1] / crossings) * CELL,
          ORIGIN.z + (z + centre[2] / crossings) * CELL,
        ];
        const step = 0.006;
        const gradient = new Vector3(
          distanceToFigure([point[0] + step, point[1], point[2]], pose) - distanceToFigure([point[0] - step, point[1], point[2]], pose),
          distanceToFigure([point[0], point[1] + step, point[2]], pose) - distanceToFigure([point[0], point[1] - step, point[2]], pose),
          distanceToFigure([point[0], point[1], point[2] + step], pose) - distanceToFigure([point[0], point[1], point[2] - step], pose),
        ).normalize();
        const parts = measureFigure(point, pose);
        vertexOf[cell] = positions.length / 3;
        positions.push(...point);
        normals.push(gradient.x, gradient.y, gradient.z);
        garments.push(parts.jacket - parts.dark, parts.trousers - parts.dark, parts.hat - parts.dark, parts.skin - parts.dark);
      }
    }
  }

  for (let cell = 0; cell < field.length; cell++) {
    if (vertexOf[cell] < 0) continue;
    for (const axis of [0, 1, 2]) {
      const isInside = field[cell] < 0;
      if (isInside === field[cell + strides[axis]] < 0) continue;
      const u = strides[(axis + 1) % 3];
      const v = strides[(axis + 2) % 3];
      const quad = [vertexOf[cell], vertexOf[cell - u], vertexOf[cell - u - v], vertexOf[cell - v]];
      if (quad.some((vertex) => vertex < 0)) continue;
      const [a, b, c, d] = isInside ? quad : quad.toReversed();
      indices.push(a, b, c, a, c, d);
    }
  }

  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new BufferAttribute(new Float32Array(positions), 3));
  geometry.setAttribute('normal', new BufferAttribute(new Float32Array(normals), 3));
  geometry.setAttribute('garment', new BufferAttribute(new Float32Array(garments), 4));
  geometry.setIndex(indices);
  return geometry;
};

const createClothing = (hat: string) => {
  return createMaterial({
    roughness: 0.82,
    hooks: {
      vertexDeclarations: `
        attribute vec4 garment;
        varying vec4 vGarment;
        varying vec3 vFigure;
        varying vec3 vOutfit;`,
      vertex: `
        vGarment = garment;
        vFigure = position;
        #ifdef USE_INSTANCING
          vOutfit = fract( sin( vec3( 12.9, 78.2, 37.7 ) * ( instanceMatrix[ 3 ].x * 0.31 + instanceMatrix[ 3 ].z ) ) * 437.5 );
        #endif`,
      declarations: `
        varying vec4 vGarment;
        varying vec3 vFigure;
        varying vec3 vOutfit;`,
      tint: `
        float closest = min( min( min( vGarment.x, vGarment.y ), min( vGarment.z, vGarment.w ) ), 0.0 );
        vec4 worn = 1.0 - smoothstep( 0.0, 0.004, vGarment - closest );
        worn /= max( 1.0, dot( worn, vec4( 1.0 ) ) );
        vec3 trousers = mix( vec3( 0.018, 0.02, 0.026 ), vec3( 0.05, 0.065, 0.1 ), vOutfit.x );
        vec3 wool = 0.5 + 0.5 * cos( 6.283 * ( vOutfit.y + vec3( 0.0, 0.35, 0.62 ) ) );
        float band = step( 0.5, fract( vFigure.y * 26.0 ) ) * step( 0.5, vOutfit.z );
        vec3 beanie = ${hat};
        vec3 skin = mix( vec3( 0.62, 0.36, 0.26 ), vec3( 0.5, 0.27, 0.18 ), vOutfit.z );
        skin = mix( skin, vec3( 0.66, 0.25, 0.2 ), 0.45 * smoothstep( 0.035, 0.0, length( vec2( abs( vFigure.x ) - 0.042, vFigure.y - 1.62 ) ) ) );
        float eye = smoothstep( 1.0, 0.6, length( vec2( ( abs( vFigure.x ) - 0.03 ) / 0.014, ( vFigure.y - 1.655 ) / 0.007 ) ) );
        float mouth = smoothstep( 1.0, 0.5, length( vec2( vFigure.x / 0.024, ( vFigure.y - 1.587 ) / 0.005 ) ) );
        skin = mix( skin, vec3( 0.05, 0.03, 0.03 ), max( eye * 0.85, mouth * 0.6 ) * step( 0.0, vFigure.z ) );
        float zip = smoothstep( 0.008, 0.004, abs( vFigure.x ) ) * step( 0.0, vFigure.z );
        vec3 shell = vColor.rgb * ( 1.0 - 0.6 * zip );
        diffuseColor.rgb = shell * worn.x + trousers * worn.y + beanie * worn.z + skin * worn.w
          + vec3( 0.022 ) * max( 0.0, 1.0 - worn.x - worn.y - worn.z - worn.w );
      `,
    },
  });
};

const paintFlag = (colors: { field: string; cross: string }) =>
  paintTexture({
    width: 512,
    height: 320,
    colors: 'srgb',
    paint: (context) => {
      context.fillStyle = colors.field;
      context.fillRect(0, 0, 512, 320);
      context.fillStyle = colors.cross;
      context.fillRect(160, 0, 64, 320);
      context.fillRect(0, 128, 512, 64);
    },
  });

const rippleFlag = () => {
  const geometry = createPlane({ width: 1.1, height: 0.69, columns: 24, rows: 10 });
  geometry.translate(0.55, -0.345, 0);
  const { position } = geometry.attributes;
  for (let vertex = 0; vertex < position.count; vertex++) {
    const x = position.getX(vertex);
    const y = position.getY(vertex);
    position.setXYZ(vertex, x * 0.93, y - x * x * 0.16, 0.09 * x * Math.sin(x * 7 + y * 2.4) + 0.02 * Math.sin(x * 15 - y * 5));
  }
  geometry.computeVertexNormals();
  return geometry;
};

const stretchTape = () => {
  const geometry = createPlane({ width: 1, height: 0.075, columns: 16 });
  const { position } = geometry.attributes;
  for (let vertex = 0; vertex < position.count; vertex++) {
    const x = position.getX(vertex);
    position.setY(vertex, position.getY(vertex) - 0.09 * (1 - 4 * x * x));
    position.setZ(vertex, 0.02 * Math.sin(x * 11) * (position.getY(vertex) > 0 ? 1 : -1));
  }
  geometry.computeVertexNormals();
  return geometry;
};

export const createSpectators = (grain: Texture, stage: StageId) => {
  const figures = POSES.map((pose) => sculptFigure({ ...pose, hasPompom: stage === 'snow' }));
  const clothing = createClothing(HATS[stage]);
  const jackets = JACKETS[stage];
  const tapeGeometry = stretchTape();
  const tapePrint = paintTexture({
    width: 512,
    height: 32,
    colors: 'srgb',
    paint: (context) => {
      context.fillStyle = '#f2f2f0';
      context.fillRect(0, 0, 512, 32);
      context.fillStyle = '#cf1a22';
      for (let stripe = 0; stripe < 8; stripe++) context.fillRect(stripe * 64, 0, 32, 32);
    },
  });
  const tapeMaterial = createMaterial({ map: tapePrint, isDoubleSided: true, roughness: 0.4 });
  const stakeGeometry = createCylinder({ top: 0.018, bottom: 0.022, height: 1.5, sides: 8 });
  const stakeMaterial = createMaterial({ color: new Color(0x7a6248), roughness: 0.9, bumpMap: grain });
  const flagGeometry = rippleFlag();
  const flagMaterials = [
    { field: '#0a5a9c', cross: '#f5c400' },
    { field: '#f3f4f6', cross: '#0b3a82' },
  ].map((colors) => createMaterial({ map: paintFlag(colors), isDoubleSided: true, roughness: 0.75 }));
  const poleGeometry = createCylinder({ top: 0.011, bottom: 0.011, height: 1.5, sides: 8 });

  const findCorner = (site: Site) => {
    const random = randomFrom(site.index * 9173 + 57);
    if (site.index < 1 || random() > 0.5) return null;
    for (const start of [14, 20, 26]) {
      const z = site.startZ + start;
      const { curvature } = site.road.at(z);
      if (Math.abs(curvature) < 1 / 170) continue;
      const outside = -Math.sign(curvature);
      for (const side of [outside, -outside]) {
        if (Math.max(...[-4, 0, 4].map((step) => site.forestDensity(z + step, side * 8.2))) < 0.12) return { z, side };
      }
    }
    return null;
  };

  const gather = (site: Site, colliders: TreeCollider[]) => {
    const corner = findCorner(site);
    if (!corner) return [];
    const random = randomFrom(site.index * 1553 + 7);
    const { side } = corner;
    const { heading, cos } = site.road.at(corner.z);
    const crowd = 3 + Math.floor(random() * 8);
    const spans = Math.ceil((crowd * 0.75 + 2) / TAPE_SPAN);
    const firstZ = corner.z - (spans * TAPE_SPAN * cos) / 2;

    const posts = Array.from({ length: spans + 1 }, (_, post) => site.placeAt(firstZ + post * TAPE_SPAN * cos, side * TAPE_OFFSET));
    const stakes = new InstancedMesh(stakeGeometry, stakeMaterial, { matrices: posts.map(({ x, y, z }) => new Matrix4().makeTranslation(x, y + 0.4, z)) });
    const spanMatrices = posts.slice(0, spans).map((post, instance) => {
      const next = posts[instance + 1];
      const along = next.clone().sub(post);
      const middle = post.clone().add(next).multiplyScalar(0.5);
      const turn = new Quaternion().setFromUnitVectors(new Vector3(1, 0, 0), along.clone().normalize());
      middle.y += 1;
      return new Matrix4().compose(middle, turn, new Vector3(along.length(), 1, 1));
    });
    const tapes = new InstancedMesh(tapeGeometry, tapeMaterial, { matrices: spanMatrices });
    stakes.name = 'spectators';

    const poses: { matrix: Matrix4; color: Color }[][] = POSES.map(() => []);
    const flags: Group[] = [];
    for (let person = 0; person < crowd; person++) {
      const z = corner.z + ((person - (crowd - 1) / 2) * 0.75 + (random() - 0.5) * 0.4) * cos;
      const position = site.placeAt(z, side * (TAPE_OFFSET + 0.5 + (person % 2) * 0.7 + random() * 0.4));
      const size = 0.93 + random() * 0.13;
      const turn = new Quaternion().setFromAxisAngle(new Vector3(0, 1, 0), heading - (side * Math.PI) / 2 - side * 0.65 + (random() - 0.5) * 0.7);
      position.y -= 0.07;
      const matrix = new Matrix4().compose(position, turn, new Vector3(size * (0.96 + random() * 0.14), size, size));
      const pose = Math.floor(random() * POSES.length);
      poses[pose].push({ matrix, color: new Color(jackets[Math.floor(random() * jackets.length)]) });
      colliders.push({ x: position.x + site.originX, z: position.z + site.startZ, radius: 0.3 });
      if (pose !== 2 || flags.length === 2) continue;

      const flag = new Group();
      const pole = new Mesh(poleGeometry, stakeMaterial);
      const cloth = new Mesh(flagGeometry, flagMaterials[Math.floor(random() * 2)]);
      pole.position.y = 0.45;
      cloth.position.y = 1.18;
      cloth.rotation.y = random() * 0.8;
      flag.add(pole, cloth);
      flag.position.set(0.43, 1.86, 0.15).applyMatrix4(matrix);
      flag.rotation.set(0.12, heading - side * (0.5 + random() * 0.5), side * 0.15);
      flags.push(flag);
    }

    const people = poses.flatMap((members, pose) => {
      if (members.length === 0) return [];
      const matrices = members.map(({ matrix }) => matrix);
      const colors = members.map(({ color }) => color);
      return [new InstancedMesh(figures[pose], clothing, { matrices, colors })];
    });
    return [stakes, tapes, ...people, ...flags];
  };

  return { gather };
};
