import { BufferAttribute, BufferGeometry, createBox, createCylinder, createPlane, mergeGeometries } from '../engine/geometry';
import { createMaterial } from '../engine/material';
import { Color, type Matrix4 } from '../engine/math';
import { InstancedMesh } from '../engine/scene';
import type { Texture } from '../engine/texture';
import type { TreeCollider } from '../trees';
import { type Clock, createPaintedMaterial, type Point, sculpt, smoothUnion, taperedCapsule } from './sculpt';
import { paintTexture, type Site } from './shared';

const HALF_TENT = 2.1;
const EAVE = 2.25;
const BAND = 0.12;
const WINDSCREEN = [0.651, 0.759];
const BONNET = [0.878, 0.479];
const VAN_COLORS = [0xe8eaec, 0x8d949c, 0xc4122c, 0xd6d9dd];

const vanDistance = ([signedX, y, z]: Point) => {
  const x = Math.abs(signedX);
  const outside = [x - 0.7 + 0.09 * Math.max(0, y - 1.05), Math.abs(y - 1.27) - 0.79, Math.abs(z) - 2.33 + 0.05 * Math.max(0, y - 1.2)];
  const box = Math.hypot(...outside.map((side) => Math.max(0, side))) + Math.min(0, Math.max(...outside)) - 0.28;
  const windscreen = WINDSCREEN[0] * (y - 1.3) + WINDSCREEN[1] * (z - 2);
  const bonnet = BONNET[0] * (y - 1.3) + BONNET[1] * (z - 2);
  const slope = smoothUnion(windscreen, bonnet, 0.12);
  const body = -smoothUnion(-box, -slope, 0.1);
  const axle = Math.min(Math.hypot(y - 0.36, z - 1.62), Math.hypot(y - 0.36, z + 1.55));
  const arched = Math.max(body, -Math.max(axle - 0.42, 0.68 - x));
  const wheel = Math.max(axle - 0.36, Math.abs(x - 0.82) - 0.12);
  const mirror = taperedCapsule([x, y, z], [0.98, 1.42, 1.72], [1.13, 1.55, 1.7], [0.05, 0.09]);
  return Math.min(arched, wheel, mirror);
};

const VAN_PAINT = `
        float axle = min( length( vShape.yz - vec2( 0.36, 1.62 ) ), length( vShape.yz - vec2( 0.36, - 1.55 ) ) );
        float side = step( 0.78, abs( vShape.x ) );
        float screen = ${WINDSCREEN[0]} * ( vShape.y - 1.3 ) + ${WINDSCREEN[1]} * ( vShape.z - 2.0 );
        float front = step( - 0.045, screen ) * step( 1.38, vShape.y ) * step( vShape.y, 2.12 ) * step( abs( vShape.x ), 0.82 );
        float cab = side * step( 0.85, vShape.z ) * step( screen, - 0.12 ) * step( 1.36, vShape.y ) * step( vShape.y, 2.0 );
        float back = step( vShape.z, - 2.58 ) * step( 1.4, vShape.y ) * step( vShape.y, 1.98 ) * step( abs( vShape.x ), 0.76 ) * step( 0.04, abs( vShape.x ) );
        float pane = max( max( front, cab ), back );
        float nose = step( 2.4, vShape.z );
        float grille = nose * step( abs( vShape.y - 0.84 ), 0.12 ) * step( abs( vShape.x ), 0.5 ) * step( 0.35, fract( vShape.y * 16.0 ) );
        float lamp = nose * step( abs( vShape.y - 0.93 ), 0.1 ) * step( 0.56, abs( vShape.x ) );
        float tail = step( vShape.z, - 2.5 ) * step( 0.82, abs( vShape.x ) ) * step( abs( vShape.y - 1.15 ), 0.28 );
        float trim = max( step( vShape.y, 0.42 ), grille );
        float seam = side * step( 0.42, vShape.y ) * max( step( abs( vShape.z - 0.72 ), 0.008 ), step( abs( vShape.z + 0.5 ), 0.008 ) );
        float stripe = side * step( abs( vShape.y - 1.02 - 0.06 * vShape.z ), 0.08 ) * step( vShape.z, 0.6 );
        vec3 body = mix( vColor, vec3( 0.55, 0.015, 0.03 ), stripe * step( 0.5, vColor.g ) );
        body = mix( body, vec3( 0.02 ), max( trim, seam ) );
        body = mix( body, vec3( 0.75, 0.76, 0.74 ), lamp );
        body = mix( body, vec3( 0.4, 0.01, 0.012 ), tail );
        body = mix( body, vec3( 0.012, 0.016, 0.02 ), pane );
        float tyre = step( axle, 0.385 ) * step( 0.69, abs( vShape.x ) );
        vec2 hub = vShape.yz - vec2( 0.36, vShape.z > 0.0 ? 1.62 : - 1.55 );
        float spokes = smoothstep( 0.1, 0.2, abs( sin( atan( hub.x, hub.y ) * 2.5 ) ) ) + smoothstep( 0.08, 0.07, axle ) + smoothstep( 0.19, 0.2, axle );
        body = mix( body, mix( vec3( 0.014 ), vec3( 0.3 ) * min( 1.0, spokes ), smoothstep( 0.225, 0.215, axle ) ), tyre );
        gloss = max( max( pane, lamp ), 0.55 * ( 1.0 - trim ) * ( 1.0 - tyre ) );
        diffuseColor.rgb = body;`;

const pitchTent = () => {
  const sides = [0, 1, 2, 3].flatMap((side) => {
    const slope = createPlane({ width: 2, height: 1, columns: 10, rows: 12 });
    const { position, uv } = slope.attributes;
    for (let vertex = 0; vertex < position.count; vertex++) {
      const rim = 0.5 - position.getY(vertex);
      position.setXYZ(vertex, position.getX(vertex) * rim * HALF_TENT, EAVE + 1.55 * (1 - rim) ** 1.55, rim * HALF_TENT);
      uv.setY(vertex, BAND + (1 - BAND) * uv.getY(vertex));
    }
    slope.computeVertexNormals();
    const valance = createPlane({ width: HALF_TENT * 2, height: 0.3, columns: 12 }).translate(0, EAVE - 0.15, HALF_TENT);
    for (let vertex = 0; vertex < valance.attributes.uv.count; vertex++) valance.attributes.uv.setY(vertex, valance.attributes.uv.getY(vertex) * BAND);
    return [slope, valance].map((part) => part.rotateY((side * Math.PI) / 2));
  });
  const wall = createPlane({ width: HALF_TENT * 2 - 0.1, height: EAVE + 0.5, columns: 12, rows: 6 }).translate(0, EAVE / 2 - 0.25, 0.06 - HALF_TENT);
  const table = createBox(2.4, 0.74, 0.7).translate(0, 0.37, 0.9);
  for (const { attributes } of [wall, table]) attributes.uv.array.fill(BAND + 0.03);
  return mergeGeometries([...sides, wall, table]);
};

const paintTent = (context: CanvasRenderingContext2D) => {
  const { width, height } = context.canvas;
  const roof = height * (1 - BAND);
  context.fillStyle = '#c4122c';
  context.fillRect(0, 0, width, height);
  context.fillStyle = '#eceef0';
  context.fillRect(0, roof * 0.82, width, roof * 0.18);
  context.font = `italic 800 ${height * 0.085}px "Avenir Next Condensed", "Helvetica Neue", sans-serif`;
  context.textAlign = 'center';
  context.textBaseline = 'middle';
  context.fillText('POWERSTAGE', width / 2, height * (1 - BAND * 0.48));
};

const FEATHER_ROWS = 24;
const cutFeather = () => {
  const positions: number[] = [];
  const uvs: number[] = [];
  const indices: number[] = [];
  for (let row = 0; row <= FEATHER_ROWS; row++) {
    const v = row / FEATHER_ROWS;
    const bend = 0.72 * Math.max(0, (v - 0.72) / 0.28) ** 2.2;
    for (let column = 0; column <= 6; column++) {
      const u = column / 6;
      positions.push(bend + (0.74 - bend) * u, 0.75 + 2.95 * v + 0.35 * u * (1 - v) - 0.22 * u * (v > 0.72 ? (v - 0.72) / 0.28 : 0) * (1 - v), 0);
      uvs.push(0.04 + u * 0.96, v);
      if (row === FEATHER_ROWS || column === 6) continue;
      const corner = row * 7 + column;
      indices.push(corner, corner + 1, corner + 7, corner + 1, corner + 8, corner + 7);
    }
  }
  const sail = new BufferGeometry();
  sail.setAttribute('position', new BufferAttribute(new Float32Array(positions), 3));
  sail.setAttribute('uv', new BufferAttribute(new Float32Array(uvs), 2));
  sail.setIndex(indices);
  sail.computeVertexNormals();
  const pole = createCylinder({ top: 0.016, bottom: 0.022, height: 3.6, sides: 6 }).translate(-0.012, 1.15, 0);
  pole.setAttribute('uv', new BufferAttribute(new Float32Array(pole.attributes.uv.array.length).fill(0.01), 2));
  return mergeGeometries([sail, pole]);
};

const paintFeather = (context: CanvasRenderingContext2D) => {
  const { width, height } = context.canvas;
  context.fillStyle = '#c4122c';
  context.fillRect(0, 0, width, height);
  context.fillStyle = '#14171c';
  context.fillRect(0, height * 0.84, width, height * 0.16);
  context.fillStyle = '#f1f3f5';
  context.fillRect(0, height * 0.82, width, height * 0.02);
  context.translate(width * 0.54, height * 0.47);
  context.rotate(-Math.PI / 2);
  context.font = 'italic 800 150px "Avenir Next Condensed", "Helvetica Neue", sans-serif';
  context.textAlign = 'center';
  context.textBaseline = 'middle';
  context.fillText('POWERSTAGE', 0, 0, height * 0.62);
  context.setTransform(1, 0, 0, 1, 0, 0);
  context.fillStyle = '#15171a';
  context.fillRect(0, 0, width * 0.035, height);
};

export const createPaddock = (grain: Texture, clock: Clock) => {
  const van = sculpt({ cell: 0.075, from: [-1.34, -0.12, -2.82], to: [1.34, 2.5, 2.86], distance: vanDistance });
  const vanMaterial = createPaintedMaterial({ clock, roughness: 0.55, tint: VAN_PAINT });
  const tent = pitchTent();
  const canvas = createMaterial({ map: paintTexture({ width: 1024, height: 1024, colors: 'srgb', paint: paintTent }), isDoubleSided: true, roughness: 0.75, bumpMap: grain, bumpScale: 0.3 });
  const corners = [[-1, -1], [1, -1], [-1, 1], [1, 1]];
  const frame = mergeGeometries([
    ...corners.map(([x, z]) => createCylinder({ top: 0.03, bottom: 0.03, height: EAVE + 0.8, sides: 8 }).translate(x * (HALF_TENT - 0.05), EAVE / 2 - 0.4, z * (HALF_TENT - 0.05))),
    createBox(2.5, 0.04, 0.8).translate(0, 0.76, 0.9),
  ]);
  const steel = createMaterial({ color: new Color(0x9aa0a6), roughness: 0.45, metalness: 0.6 });
  const feather = cutFeather();
  const featherMaterial = createMaterial({
    map: paintTexture({ width: 256, height: 1024, colors: 'srgb', paint: paintFeather }),
    isDoubleSided: true,
    roughness: 0.7,
    hooks: {
      uniforms: clock,
      albedo: 'diffuseColor *= texture2D( map, vec2( gl_FrontFacing ? vMapUv.x : 1.04 - vMapUv.x, vMapUv.y ) );',
      vertexDeclarations: 'uniform float time;',
      vertex: `
        float gust = time * 4.0 + instanceMatrix[ 3 ].x + instanceMatrix[ 3 ].z;
        float slack = max( 0.0, position.x );
        transformed.z += slack * 0.24 * sin( slack * 5.0 + position.y * 1.6 - gust ) + position.y * position.y * 0.012 * sin( gust * 0.4 );`,
    },
  });

  const pitch = (site: Site, colliders: TreeCollider[]) => {
    const { road } = site;
    const placed = (arc: number, across: number, lean: number) => {
      const z = road.zAtArc(arc);
      if (z < site.startZ || z >= site.endZ) return [];
      const { heading, halfWidth } = road.at(z);
      const side = Math.sign(across);
      return [site.settleAt(z, across + side * halfWidth, heading + lean)];
    };
    const collide = (matrices: Matrix4[], radius: number) => {
      for (const { elements } of matrices) colliders.push({ x: elements[12] + site.originX, z: elements[14] + site.startZ, radius });
    };

    const rows = [-22, road.finishArc + 9];
    const tents = rows.flatMap((arc) => [0, 5.2, 10.4].flatMap((step) => [-1, 1].flatMap((side) => placed(arc + step, side * 7.4, (-side * Math.PI) / 2))));
    const vans = rows.flatMap((arc) => [
      ...placed(arc + 17.5, 7.6, 0.07),
      ...placed(arc + 24.5, 7.9, -0.05),
      ...placed(arc + 18.5, -7.8, Math.PI + 0.06),
      ...placed(arc + 3, -13.5, 0.4),
      ...placed(arc + 9, 13.6, 2.8),
    ]);
    const gates = [27, 41, road.finishArc - 28, road.finishArc - 21, ...road.jumps.flatMap(({ lip }) => [lip - 9, lip - 3])];
    const feathers = gates.flatMap((arc) => [-1, 1].flatMap((side) => placed(arc, side * 1.9, side > 0 ? 0 : Math.PI)));
    collide(tents, 2.2);
    collide(vans, 1.5);
    return [
      new InstancedMesh(tent, canvas, { matrices: tents }),
      new InstancedMesh(frame, steel, { matrices: tents }),
      new InstancedMesh(van, vanMaterial, { matrices: vans, colors: vans.map((_, index) => new Color(VAN_COLORS[(index + site.index) % VAN_COLORS.length])) }),
      new InstancedMesh(feather, featherMaterial, { matrices: feathers }),
    ];
  };

  return { pitch };
};
