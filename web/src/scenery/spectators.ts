import { BufferAttribute, createCylinder, createPlane, mergeGeometries } from '../engine/geometry';
import { createMaterial } from '../engine/material';
import { Color, Matrix4, Quaternion, Vector3 } from '../engine/math';
import { InstancedMesh } from '../engine/scene';
import type { Texture } from '../engine/texture';
import { noise } from '../road';
import { randomFrom, type TreeCollider } from '../trees';
import type { StageId } from '../stages';
import { type Clock, ellipsoid, type Point, sculpt, smoothUnion, taperedCapsule } from './sculpt';
import { paintTexture, type Site } from './shared';

const FINE_CELL = 0.028;
const COARSE_CELL = 0.045;
const DETAIL_DISTANCE = 45;
const JACKETS = {
  cold: [0x1f3d6b, 0xb3261e, 0x20242a, 0xd9731a, 0x3a5a3c, 0x5c6470, 0xd8b021, 0x1d6f7a, 0x6d2f4c, 0x24282e],
  warm: [0xe8e2d2, 0xd9cdb0, 0xb3261e, 0x2f6f8f, 0xf0ede6, 0xc98a3a, 0x5b7f6a, 0xe2d4b8],
};
const TROUSERS = {
  cold: 'mix( vec3( 0.018, 0.02, 0.026 ), vec3( 0.05, 0.065, 0.1 ), vOutfit.x )',
  warm: 'mix( mix( vec3( 0.04, 0.07, 0.14 ), vec3( 0.32, 0.25, 0.16 ), step( 0.45, vOutfit.x ) ), vec3( 0.05, 0.05, 0.055 ), step( 0.8, vOutfit.x ) )',
};
const HATS = {
  cold: 'mix( mix( wool * wool * 0.3, vec3( 0.05 ), 0.5 ), vec3( 0.7 ), band * 0.8 )',
  warm: 'mix( vec3( 0.72, 0.64, 0.5 ), wool * wool * 0.6, step( 0.4, vOutfit.z ) )',
};
const ZIP = { cold: '0.6', warm: '0.0' };
const TAPE_GAP = 3.3;
const TAPE_SPAN = 2.4;
const BANNER_HEIGHT = 0.85;
const UP = new Vector3(0, 1, 0);

type Arm = { elbow: Point; hand: Point };

type Climate = keyof typeof JACKETS;
type Pose = { left: Arm; right: Arm };

const WAVING = 2;
const POSES: Pose[] = [
  { left: { elbow: [-0.31, 1.13, -0.05], hand: [-0.2, 0.96, 0.14] }, right: { elbow: [0.31, 1.13, -0.05], hand: [0.2, 0.96, 0.14] } },
  { left: { elbow: [-0.28, 1.14, 0.06], hand: [-0.08, 1.2, 0.27] }, right: { elbow: [0.28, 1.14, 0.06], hand: [0.09, 1.24, 0.27] } },
  { left: { elbow: [-0.31, 1.13, -0.03], hand: [-0.27, 0.9, 0.08] }, right: { elbow: [0.38, 1.52, 0.08], hand: [0.42, 1.8, 0.14] } },
  { left: { elbow: [-0.37, 1.55, 0.06], hand: [-0.33, 1.84, 0.12] }, right: { elbow: [0.37, 1.55, 0.06], hand: [0.33, 1.84, 0.12] } },
];

const CHEER = `
        #ifdef USE_INSTANCING
          float beat = time * ( 5.0 + 4.0 * vOutfit.y ) + vOutfit.x * 6.283;
          float raised = smoothstep( 0.2, 0.34, abs( position.x ) ) * max( 0.0, position.y - 1.3 );
          float keen = step( 0.55, fract( vOutfit.x * 7.0 ) );
          transformed.x += raised * 0.45 * sin( beat ) + position.y * 0.025 * sin( beat * 0.31 );
          transformed.y += keen * 0.14 * max( 0.0, sin( beat * 0.9 ) );
        #endif`;

const measureWinterFigure = (point: Point, pose: Pose) => {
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

  return { jacket, trousers, hat: Math.min(cap, pompom), skin, dark: Math.min(boots, mittens) };
};

const measureSummerFigure = (point: Point, pose: Pose) => {
  const [x, y, z] = point;
  const side = x < 0 ? -1 : 1;
  const folds = 0.006 * noise(x * 13 + 5, y * 17 + z * 9);

  const thigh = taperedCapsule(point, [side * 0.08, 0.84, 0], [side * 0.105, 0.5, 0.02], [0.088, 0.068]);
  const shin = taperedCapsule(point, [side * 0.105, 0.5, 0.02], [side * 0.12, 0.1, -0.01], [0.066, 0.06]);
  const trousers = smoothUnion(thigh, shin, 0.03) + folds;
  const shoes = taperedCapsule(point, [side * 0.12, 0.04, -0.04], [side * 0.145, 0.032, 0.13], [0.052, 0.045]);

  const { elbow, hand } = x < 0 ? pose.left : pose.right;
  const shoulder: Point = [side * 0.17, 1.385, -0.01];
  const cuff: Point = [shoulder[0] + (elbow[0] - shoulder[0]) * 0.62, shoulder[1] + (elbow[1] - shoulder[1]) * 0.62, shoulder[2] + (elbow[2] - shoulder[2]) * 0.62];
  const knuckles: Point = [hand[0] + (hand[0] - elbow[0]) * 0.32, hand[1] + (hand[1] - elbow[1]) * 0.32, hand[2] + (hand[2] - elbow[2]) * 0.32];
  const torso = taperedCapsule([x, y, z * 1.4], [0, 0.84, 0], [0, 1.32, 0], [0.152, 0.158]);
  const shoulders = taperedCapsule(point, [-0.14, 1.385, -0.01], [0.14, 1.385, -0.01], [0.068, 0.068]);
  const sleeve = taperedCapsule(point, shoulder, cuff, [0.062, 0.064]);
  const jacket = smoothUnion(Math.max(smoothUnion(torso, shoulders, 0.09), 0.85 - y), sleeve, 0.035) + folds;

  const bareArm = smoothUnion(taperedCapsule(point, shoulder, elbow, [0.046, 0.041]), taperedCapsule(point, elbow, hand, [0.041, 0.029]), 0.02);
  const palm = taperedCapsule(point, hand, knuckles, [0.032, 0.036]);
  const neck = taperedCapsule(point, [0, 1.42, -0.01], [0, 1.57, 0], [0.056, 0.052]);
  const face = ellipsoid(point, [0, 1.635, 0.018], [0.076, 0.112, 0.094]);
  const nose = taperedCapsule(point, [0, 1.655, 0.105], [0, 1.622, 0.122], [0.009, 0.014]);
  const head = smoothUnion(smoothUnion(face, nose, 0.018), neck, 0.02);

  const hair = Math.max(ellipsoid(point, [0, 1.655, -0.004], [0.086, 0.112, 0.101]), z + 0.35 * (1.66 - y) - 0.02, 1.575 - y);
  const crown = Math.max(ellipsoid(point, [0, 1.69, 0], [0.093, 0.092, 0.107]), 1.69 - y);
  const peak = Math.max(ellipsoid(point, [0, 1.7, 0.125], [0.082, 0.026, 0.105]), 0.04 - z);

  return { jacket, trousers, hat: Math.min(crown, peak), skin: Math.min(head, smoothUnion(bareArm, palm, 0.015)), dark: Math.min(shoes, hair) };
};

const FIGURES = { cold: measureWinterFigure, warm: measureSummerFigure };

const sculptFigure = (pose: Pose, climate: Climate, cell: number) => {
  const measureFigure = FIGURES[climate];
  return sculpt({
    cell,
    from: [-0.63, -0.03, -0.34],
    to: [0.63, 2.15, 0.46],
    distance: (point) => {
      const parts = measureFigure(point, pose);
      return Math.min(smoothUnion(parts.jacket, parts.trousers, 0.012), parts.hat, parts.skin, parts.dark);
    },
    garment: (point) => {
      const parts = measureFigure(point, pose);
      return [parts.jacket - parts.dark, parts.trousers - parts.dark, parts.hat - parts.dark, parts.skin - parts.dark];
    },
  });
};

const createClothing = (climate: Climate, clock: Clock) =>
  createMaterial({
    roughness: 0.82,
    hooks: {
      uniforms: clock,
      vertexDeclarations: `
        uniform float time;
        attribute vec4 garment;
        varying vec4 vGarment;
        varying vec3 vFigure;
        varying vec3 vOutfit;`,
      vertex: `
        vGarment = garment;
        vFigure = position;
        #ifdef USE_INSTANCING
          vOutfit = fract( sin( vec3( 12.9, 78.2, 37.7 ) * ( instanceMatrix[ 3 ].x * 0.31 + instanceMatrix[ 3 ].z ) ) * 437.5 );
        #endif
        ${CHEER}`,
      declarations: `
        varying vec4 vGarment;
        varying vec3 vFigure;
        varying vec3 vOutfit;`,
      tint: `
        float closest = min( min( min( vGarment.x, vGarment.y ), min( vGarment.z, vGarment.w ) ), 0.0 );
        vec4 worn = 1.0 - smoothstep( 0.0, 0.004, vGarment - closest );
        worn /= max( 1.0, dot( worn, vec4( 1.0 ) ) );
        vec3 trousers = ${TROUSERS[climate]};
        vec3 wool = 0.5 + 0.5 * cos( 6.283 * ( vOutfit.y + vec3( 0.0, 0.35, 0.62 ) ) );
        float band = step( 0.5, fract( vFigure.y * 26.0 ) ) * step( 0.5, vOutfit.z );
        vec3 hat = ${HATS[climate]};
        vec3 skin = mix( vec3( 0.62, 0.36, 0.26 ), vec3( 0.5, 0.27, 0.18 ), vOutfit.z );
        skin = mix( skin, vec3( 0.66, 0.25, 0.2 ), 0.45 * smoothstep( 0.035, 0.0, length( vec2( abs( vFigure.x ) - 0.042, vFigure.y - 1.62 ) ) ) );
        float eye = smoothstep( 1.0, 0.6, length( vec2( ( abs( vFigure.x ) - 0.03 ) / 0.014, ( vFigure.y - 1.655 ) / 0.007 ) ) );
        float mouth = smoothstep( 1.0, 0.5, length( vec2( vFigure.x / 0.024, ( vFigure.y - 1.587 ) / 0.005 ) ) );
        skin = mix( skin, vec3( 0.05, 0.03, 0.03 ), max( eye * 0.85, mouth * 0.6 ) * step( 0.0, vFigure.z ) );
        float zip = smoothstep( 0.008, 0.004, abs( vFigure.x ) ) * step( 0.0, vFigure.z );
        vec3 shell = vColor.rgb * ( 1.0 - ${ZIP[climate]} * zip );
        diffuseColor.rgb = shell * worn.x + trousers * worn.y + hat * worn.z + skin * worn.w
          + vec3( 0.022 ) * max( 0.0, 1.0 - worn.x - worn.y - worn.z - worn.w );
      `,
    },
  });

const sewFlag = () => {
  const cloth = createPlane({ width: 1.05, height: 0.69, columns: 20, rows: 6 }).translate(0.955, 2.42, 0.14);
  const pole = createCylinder({ top: 0.011, bottom: 0.011, height: 1.3, sides: 6 }).translate(0.43, 2.12, 0.14);
  pole.setAttribute('uv', new BufferAttribute(new Float32Array(pole.attributes.uv.array.length).fill(0.004), 2));
  return mergeGeometries([cloth, pole]);
};

const paintBanner = (context: CanvasRenderingContext2D) => {
  const { width, height } = context.canvas;
  context.fillStyle = '#c4122c';
  context.fillRect(0, 0, width, height);
  context.fillStyle = '#14171c';
  context.fillRect(0, height * 0.86, width, height * 0.14);
  context.fillStyle = '#f7f8fa';
  context.fillRect(0, height * 0.82, width, height * 0.04);
  context.font = 'italic 800 190px "Avenir Next Condensed", "Helvetica Neue", sans-serif';
  context.textAlign = 'center';
  context.textBaseline = 'middle';
  context.fillText('POWERSTAGE', width / 2, height * 0.42, width * 0.88);
};

const paintCross = (field: string, cross: string) => (context: CanvasRenderingContext2D) => {
  context.fillStyle = field;
  context.fillRect(0, 0, 512, 320);
  context.fillStyle = cross;
  context.fillRect(160, 0, 64, 320);
  context.fillRect(0, 128, 512, 64);
};

const paintChequers = (context: CanvasRenderingContext2D) => {
  context.fillStyle = '#f3f4f6';
  context.fillRect(0, 0, 512, 320);
  context.fillStyle = '#14171c';
  for (let square = 0; square < 40; square++) {
    const row = Math.floor(square / 8);
    if ((square + row) % 2 === 0) context.fillRect((square % 8) * 64, row * 64, 64, 64);
  }
};

const FLAGS = {
  cold: [paintCross('#0a5a9c', '#f5c400'), paintCross('#f3f4f6', '#0b3a82')],
  warm: [paintBanner, paintChequers],
};

const printFlag = (paint: (context: CanvasRenderingContext2D) => void) =>
  paintTexture({
    width: 512,
    height: 320,
    colors: 'srgb',
    paint: (context) => {
      paint(context);
      context.fillStyle = '#6b5136';
      context.fillRect(0, 0, 8, 320);
    },
  });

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

type Crowd = { z: number; side: number; people: number; isShow: boolean };

export const createSpectators = (options: { grain: Texture; stage: StageId; clock: Clock }) => {
  const { grain, stage, clock } = options;
  const climate = stage === 'snow' ? 'cold' : 'warm';
  const figures = POSES.map((pose) => ({ fine: sculptFigure(pose, climate, FINE_CELL), coarse: sculptFigure(pose, climate, COARSE_CELL) }));
  const clothing = createClothing(climate, clock);
  const jackets = JACKETS[climate];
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
  const flagGeometry = sewFlag();
  const flagMaterials = FLAGS[climate].map((paint) =>
    createMaterial({
      map: printFlag(paint),
      isDoubleSided: true,
      roughness: 0.75,
      hooks: {
        uniforms: clock,
        vertexDeclarations: `
        uniform float time;
        vec3 vOutfit;`,
        vertex: `
        float loose = max( 0.0, position.x - 0.445 );
        transformed.z += loose * 0.2 * sin( loose * 7.0 - time * 9.0 + position.y * 2.0 );
        transformed.y -= loose * loose * 0.14;
        #ifdef USE_INSTANCING
          vOutfit = fract( sin( vec3( 12.9, 78.2, 37.7 ) * ( instanceMatrix[ 3 ].x * 0.31 + instanceMatrix[ 3 ].z ) ) * 437.5 );
        #endif
        ${CHEER}`,
      },
    }),
  );
  const bannerGeometry = createPlane({ width: 1, height: BANNER_HEIGHT, columns: 12, rows: 4 });
  const bannerMaterial = createMaterial({
    map: paintTexture({ width: 1024, height: 360, colors: 'srgb', paint: paintBanner }),
    isDoubleSided: true,
    roughness: 0.6,
    hooks: {
      uniforms: clock,
      albedo: 'diffuseColor *= texture2D( map, vec2( gl_FrontFacing ? vMapUv.x : 1.0 - vMapUv.x, vMapUv.y ) );',
      vertexDeclarations: 'uniform float time;',
      vertex: 'transformed.z += 0.05 * ( 0.25 - position.x * position.x ) * 4.0 * sin( position.x * 9.0 + position.y * 3.0 - time * 5.0 );',
    },
  });

  const findCorner = (site: Site): Crowd | null => {
    const random = randomFrom(site.index * 9173 + 57);
    if (site.index < 1 || random() > 0.65) return null;
    for (const start of [14, 20, 26]) {
      const z = site.startZ + start;
      const { curvature, halfWidth } = site.road.at(z);
      if (Math.abs(curvature) < 1 / 170) continue;
      const outside = -Math.sign(curvature);
      for (const side of [outside, -outside]) {
        const density = Math.max(...[-4, 0, 4].map((step) => site.forestDensity(z + step, side * (halfWidth + 4.5))));
        if (density < 0.12) return { z, side, people: 4 + Math.floor(random() * 8), isShow: false };
      }
    }
    return null;
  };

  const findCrowds = (site: Site): Crowd[] => {
    const { road } = site;
    const shows = [{ arc: 52, people: 9 }, { arc: road.finishArc - 9, people: 13 }, ...road.jumps.map(({ lip }) => ({ arc: lip + 5, people: 14 })), ...road.chicanes.map(([entry]) => ({ arc: entry.end, people: 12 }))]
      .map(({ arc, people }) => ({ z: road.zAtArc(arc), people, isShow: true }))
      .filter(({ z }) => z >= site.startZ && z < site.endZ);
    if (shows.length > 0) return shows.flatMap((show) => [-1, 1].map((side) => ({ ...show, side })));
    const corner = findCorner(site);
    return corner ? [corner] : [];
  };

  const gather = (site: Site, colliders: TreeCollider[]) => {
    const crowds = findCrowds(site);
    if (crowds.length === 0) return null;
    const random = randomFrom(site.index * 1553 + 7);
    const stakes: Matrix4[] = [];
    const tapes: Matrix4[] = [];
    const banners: Matrix4[] = [];
    const poses: { matrices: Matrix4[]; colors: Color[] }[] = POSES.map(() => ({ matrices: [], colors: [] }));
    const flags: Matrix4[][] = flagMaterials.map(() => []);

    for (const { z: centreZ, side, people, isShow } of crowds) {
      const { heading, cos, halfWidth } = site.road.at(centreZ);
      const edge = halfWidth + TAPE_GAP;
      const spans = Math.ceil((people * 0.6 + 2) / TAPE_SPAN);
      const firstZ = centreZ - (spans * TAPE_SPAN * cos) / 2;
      const posts = Array.from({ length: spans + 1 }, (_, post) => site.placeAt(firstZ + post * TAPE_SPAN * cos, side * edge));
      for (const { x, y, z } of posts) stakes.push(new Matrix4().makeTranslation(x, y + 0.4, z));
      posts.slice(1).forEach((next, instance) => {
        const post = posts[instance];
        const along = side > 0 ? next.clone().sub(post) : post.clone().sub(next);
        const middle = post.clone().add(next).multiplyScalar(0.5);
        const turn = new Quaternion().setFromUnitVectors(new Vector3(1, 0, 0), along.clone().normalize());
        middle.y += isShow ? 0.12 + BANNER_HEIGHT / 2 : 1;
        (isShow ? banners : tapes).push(new Matrix4().compose(middle, turn, new Vector3(along.length(), 1, 1)));
      });

      for (let person = 0; person < people; person++) {
        const z = centreZ + ((person - (people - 1) / 2) * 0.6 + (random() - 0.5) * 0.4) * cos;
        const position = site.placeAt(z, side * (edge + 0.5 + (person % 2) * 0.75 + random() * 0.4));
        const size = 0.93 + random() * 0.13;
        const turn = new Quaternion().setFromAxisAngle(UP, heading - (side * Math.PI) / 2 - side * 0.65 + (random() - 0.5) * 0.7);
        position.y -= 0.07;
        const matrix = new Matrix4().compose(position, turn, new Vector3(size * (0.96 + random() * 0.14), size, size));
        const isKeen = isShow && random() < 0.5;
        const pose = isKeen ? 2 + Math.floor(random() * 2) : Math.floor(random() * POSES.length);
        poses[pose].matrices.push(matrix);
        poses[pose].colors.push(new Color(jackets[Math.floor(random() * jackets.length)]));
        colliders.push({ x: position.x + site.originX, z: position.z + site.startZ, radius: 0.3 });
        if (pose === WAVING && random() < 0.7) flags[Math.floor(random() * flags.length)].push(matrix);
      }
    }

    const people = poses.map(({ matrices, colors }, pose) => new InstancedMesh(figures[pose].fine, clothing, { matrices, colors }));
    const props = [
      new InstancedMesh(stakeGeometry, stakeMaterial, { matrices: stakes }),
      new InstancedMesh(tapeGeometry, tapeMaterial, { matrices: tapes }),
      new InstancedMesh(bannerGeometry, bannerMaterial, { matrices: banners }),
      ...flags.map((matrices, kind) => new InstancedMesh(flagGeometry, flagMaterials[kind], { matrices })),
    ];
    const setDistance = (distance: number) => {
      people.forEach((mesh, pose) => {
        mesh.geometry = figures[pose][distance < DETAIL_DISTANCE ? 'fine' : 'coarse'];
      });
    };
    return { objects: [...people, ...props], setDistance };
  };

  return { gather };
};
