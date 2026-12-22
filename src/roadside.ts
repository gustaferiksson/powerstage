import { createBox, createCylinder, createPlane } from './engine/geometry';
import { createMaterial, type StandardMaterial } from './engine/material';
import { Color, Matrix4, Vector3 } from './engine/math';
import { Group, InstancedMesh, Mesh } from './engine/scene';
import { Texture } from './engine/texture';
import type { Road } from './road';
import { CHUNK_LENGTH } from './terrain';

const POLE_SPACING = 20;
const BOARD_SPACING = 1000;
const SHARP_RADIUS = 40;

const poleGeometry = createCylinder({ top: 0.022, bottom: 0.022, height: 1.7, sides: 6 });
const bandGeometry = createCylinder({ top: 0.025, bottom: 0.025, height: 0.22, sides: 6 });
const poleMaterial = createMaterial({ color: new Color(0xe23a12), roughness: 0.6 });
const bandMaterial = createMaterial({ color: new Color(0xf4f6f8), roughness: 0.35 });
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

export const createRoadsideChunk = (road: Road, index: number) => {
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
    polePositions.push(placeAt(arc, -4.75, 0.55), placeAt(arc, 4.75, 0.55));
  }
  const placeAll = (lift: number) => polePositions.map(({ x, y, z }) => new Matrix4().makeTranslation(x, y + lift, z));
  const poles = new InstancedMesh(poleGeometry, poleMaterial, { matrices: placeAll(0) });
  const bands = new InstancedMesh(bandGeometry, bandMaterial, { matrices: placeAll(0.6) });
  poles.castShadow = true;
  group.add(poles, bands);

  const placeBoard = (options: { arc: number; offset: number; facing: number; material: StandardMaterial }) => {
    const { arc, offset, facing, material } = options;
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

  for (const { start, middle, sign, radius } of road.bends) {
    if (radius > SHARP_RADIUS || middle < firstArc || middle >= endArc) continue;
    const material = sign > 0 ? chevrons.left : chevrons.right;
    for (const step of [-1, 0, 1]) {
      const arc = middle + step * 7;
      const facing = (road.at(road.zAtArc(arc)).heading + road.at(road.zAtArc(start - 8)).heading) / 2;
      placeBoard({ arc, offset: -sign * 5.8, facing, material });
    }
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
  if (isInside) placeBoard({ arc: boardArc, offset: -5.7, facing: road.at(road.zAtArc(boardArc)).heading, material: distanceBoard });

  const dispose = () => {
    poles.dispose();
    bands.dispose();
    distanceBoard.map?.dispose();
  };
  return { group, dispose };
};
