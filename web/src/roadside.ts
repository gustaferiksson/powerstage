import { createBox, createCylinder, createPlane, creaseNormals, extrude } from './engine/geometry';
import { createMaterial, type StandardMaterial } from './engine/material';
import { Color, Matrix4, Quaternion, Vector3 } from './engine/math';
import { Group, InstancedMesh, Mesh } from './engine/scene';
import { Texture } from './engine/texture';
import { RAIL_GAP, type Road } from './road';
import type { StageId } from './stages';
import { CHUNK_LENGTH } from './terrain';

const POLE_SPACING = 20;
const BOARD_SPACING = 1000;
const SHARP_RADIUS = 40;
const RAIL_SPAN = 2;
const RAIL_PROFILE: [number, number][] = [
  [0.07, 0.42], [0, 0.46], [0, 0.53], [0.06, 0.57], [0.06, 0.61], [0, 0.65], [0, 0.72], [0.07, 0.76],
  [0.09, 0.76], [0.02, 0.73], [0.02, 0.64], [0.08, 0.61], [0.08, 0.57], [0.02, 0.54], [0.02, 0.45], [0.09, 0.42],
];

const poleGeometry = createCylinder({ top: 0.022, bottom: 0.022, height: 1.7, sides: 6 });
const bandGeometry = createCylinder({ top: 0.025, bottom: 0.025, height: 0.22, sides: 6 });
const stake = createMaterial({ color: new Color(0xe23a12), roughness: 0.6 });
const reflector = createMaterial({ color: new Color(0xf4f6f8), roughness: 0.35 });
const delineator = createMaterial({ color: new Color(0xe9ebea), roughness: 0.5 });
const blackBand = createMaterial({ color: new Color(0x15171a), roughness: 0.5 });
const POLES = {
  snow: { pole: stake, band: reflector, girth: 1, height: 1 },
  sand: { pole: stake, band: reflector, girth: 1, height: 1 },
  tarmac: { pole: delineator, band: blackBand, girth: 2.4, height: 0.68 },
};
const railGeometry = creaseNormals(extrude(RAIL_PROFILE, { depth: 1, steps: 1, bevelSize: 0, bevelDepth: 0, bevelOffset: 0 }), 0.9);
const railPostGeometry = createBox(0.09, 1.5, 0.12);
const railMaterial = createMaterial({ color: new Color(0xa4abb0), roughness: 0.42, metalness: 0.55 });
const boardGeometry = createPlane({ width: 1.5, height: 0.75 });
const postGeometry = createBox(0.07, 1.7, 0.07);
const postMaterial = createMaterial({ color: new Color(0x6d5840), roughness: 0.9 });

const paintSign = (paint: (context: CanvasRenderingContext2D) => void) => {
  const canvas = document.createElement('canvas');
  canvas.width = 512;
  canvas.height = 256;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  paint(context);
  return createMaterial({ map: new Texture(canvas, { isSrgb: true, anisotropy: 8 }), roughness: 0.55 });
};

const paintChevrons = (context: CanvasRenderingContext2D, direction: 1 | -1) => {
  context.fillStyle = '#f2c500';
  context.fillRect(0, 0, 512, 256);
  context.strokeStyle = '#111';
  context.lineWidth = 46;
  for (let arrow = 0; arrow < 3; arrow++) {
    const x = 256 + direction * (arrow * 150 - 180);
    context.beginPath();
    context.moveTo(x, 20);
    context.lineTo(x + direction * 80, 128);
    context.lineTo(x, 236);
    context.stroke();
  }
};
const chevrons = {
  right: paintSign((context) => paintChevrons(context, 1)),
  left: paintSign((context) => paintChevrons(context, -1)),
};

const jumpSign = paintSign((context) => {
  context.fillStyle = '#f2c500';
  context.fillRect(0, 0, 512, 256);
  context.strokeStyle = '#111';
  context.lineWidth = 26;
  context.beginPath();
  context.moveTo(40, 214);
  context.bezierCurveTo(170, 214, 200, 130, 262, 130);
  context.lineTo(262, 214);
  context.lineTo(472, 214);
  context.stroke();
  context.fillStyle = '#111';
  context.translate(336, 78);
  context.rotate(-0.16);
  context.beginPath();
  context.roundRect(-74, -22, 148, 30, 10);
  context.roundRect(-46, -50, 84, 40, 16);
  context.fill();
  for (const wheel of [-44, 44]) {
    context.beginPath();
    context.arc(wheel, 14, 17, 0, Math.PI * 2);
    context.fill();
  }
});

export const createRoadsideChunk = (road: Road, index: number, stage: StageId) => {
  const startZ = index * CHUNK_LENGTH;
  const originX = road.at(startZ).x;
  const firstArc = road.at(startZ).arc;
  const endArc = road.at(startZ + CHUNK_LENGTH).arc;
  const group = new Group();
  group.position.set(originX, 0, startZ);

  const placeAt = (arc: number, offset: number, lift: number) => {
    const { x, z } = road.place(arc, offset);
    return new Vector3(x - originX, road.heightAt(x, z) + lift, z - startZ);
  };

  const polePositions: Vector3[] = [];
  for (let arc = Math.ceil(firstArc / POLE_SPACING) * POLE_SPACING; arc < endArc; arc += POLE_SPACING) {
    const offset = road.at(road.zAtArc(arc)).halfWidth + 1.05;
    for (const side of [-1, 1]) if (!road.isRailed(arc, side)) polePositions.push(placeAt(arc, side * offset, 0));
  }
  const { pole, band, girth, height } = POLES[stage];
  const placeAll = (lift: number) =>
    polePositions.map(({ x, y, z }) => new Matrix4().compose(new Vector3(x, y + lift * height, z), new Quaternion(), new Vector3(girth, height, girth)));
  const poles = new InstancedMesh(poleGeometry, pole, { matrices: placeAll(0.55) });
  const bands = new InstancedMesh(bandGeometry, band, { matrices: placeAll(1.15) });

  const beams: Matrix4[] = [];
  const railPosts: Matrix4[] = [];
  for (const { start, end, side } of road.rails) {
    const spans = Math.round((end - start) / RAIL_SPAN);
    const railAt = (span: number, gap: number) => {
      const arc = start + ((end - start) * span) / spans;
      const sunk = span === 0 || span === spans ? 0.8 : 0;
      return placeAt(arc, side * (road.at(road.zAtArc(arc)).halfWidth + gap), -sunk);
    };
    for (let span = 0; span < spans; span++) {
      const arc = start + ((end - start) * span) / spans;
      if (arc < firstArc || arc >= endArc) continue;
      const ends = [railAt(span, RAIL_GAP), railAt(span + 1, RAIL_GAP)];
      const [from, to] = side > 0 ? ends : ends.toReversed();
      const along = to.clone().sub(from);
      const heading = new Quaternion().setFromAxisAngle(new Vector3(0, 1, 0), Math.atan2(along.x, along.z));
      const turn = new Quaternion().setFromAxisAngle(new Vector3(1, 0, 0), -Math.asin(along.y / along.length())).premultiply(heading);
      beams.push(new Matrix4().compose(from, turn, new Vector3(1, 1, along.length())));
      if (span > 0) railPosts.push(new Matrix4().compose(railAt(span, RAIL_GAP + 0.14), turn, new Vector3(1, 1, 1)));
    }
  }
  const rails = new InstancedMesh(railGeometry, railMaterial, { matrices: beams });
  const posts = new InstancedMesh(railPostGeometry, railMaterial, { matrices: railPosts });
  const furniture = [poles, bands, rails, posts].filter(({ matrices }) => matrices.length > 0);
  for (const mesh of furniture) mesh.castShadow = true;
  rails.receiveShadow = true;
  group.add(...furniture);

  const placeBoard = (options: { arc: number; side: number; facing: number; material: StandardMaterial }) => {
    const { arc, side, facing, material } = options;
    const offset = side * (road.at(road.zAtArc(arc)).halfWidth + 2.1);
    const board = new Mesh(boardGeometry, material);
    const post = new Mesh(postGeometry, postMaterial);
    board.position.copy(placeAt(arc, offset, 1.35));
    post.position.copy(placeAt(arc, offset, 0.55));
    board.rotation.y = Math.PI + facing;
    post.position.x += 0.06 * Math.sin(facing);
    post.position.z += 0.06 * Math.cos(facing);
    board.castShadow = true;
    post.castShadow = true;
    group.add(board, post);
  };

  for (const { start, middle, sign, radius } of [...road.bends, ...road.chicanes.flat()]) {
    if (radius > SHARP_RADIUS || middle < firstArc || middle >= endArc) continue;
    const material = sign > 0 ? chevrons.left : chevrons.right;
    for (const step of [-1, 0, 1]) {
      const arc = middle + step * 7;
      const facing = (road.at(road.zAtArc(arc)).heading + road.at(road.zAtArc(start - 8)).heading) / 2;
      placeBoard({ arc, side: -sign, facing, material });
    }
  }

  for (const { lip, ramp } of road.jumps) {
    const arc = lip - ramp - 30;
    if (arc < firstArc || arc >= endArc) continue;
    const facing = road.at(road.zAtArc(arc)).heading;
    for (const side of [-1, 1]) placeBoard({ arc, side, facing, material: jumpSign });
  }

  const kilometre = Math.ceil(firstArc / BOARD_SPACING);
  const boardArc = kilometre * BOARD_SPACING;
  const distanceBoard = paintSign((context) => {
    context.fillStyle = '#f4f6f8';
    context.fillRect(0, 0, 512, 256);
    context.fillStyle = '#c8102e';
    context.fillRect(0, 0, 512, 60);
    context.fillStyle = '#111';
    context.font = '700 150px "Avenir Next Condensed", sans-serif';
    context.textAlign = 'center';
    context.fillText(`${kilometre} KM`, 256, 212);
  });
  const isInside = kilometre > 0 && boardArc < Math.min(endArc, road.finishArc);
  if (isInside) placeBoard({ arc: boardArc, side: -1, facing: road.at(road.zAtArc(boardArc)).heading, material: distanceBoard });

  const dispose = () => {
    for (const mesh of furniture) mesh.dispose();
    distanceBoard.map?.dispose();
  };
  return { group, dispose };
};
