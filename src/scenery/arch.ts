import { CurvePath, LineCurve3, Mesh, MeshStandardMaterial, QuadraticBezierCurve3, type Texture, TubeGeometry, Vector3 } from 'three';
import { roadRow } from '../road';
import { paintTexture, type Site } from './shared';

const ARCH_Z = 34;
const HALF_SPAN = 5;
const CREST = 5.6;
const FOOT = -0.6;
const CORNER = 1.5;
const RADIUS = 0.56;

const paintArch = (context: CanvasRenderingContext2D) => {
  const { width, height } = context.canvas;
  context.fillStyle = '#c4122c';
  context.fillRect(0, 0, width, height);
  context.fillStyle = '#f1f3f5';
  for (const edge of [0.335, 0.665]) context.fillRect(width * edge - 22, 0, 44, height);
  context.fillStyle = '#14171c';
  context.fillRect(0, 0, width * 0.13, height);
  context.fillRect(width * 0.87, 0, width * 0.13, height);

  const write = (text: string, options: { x: number; y: number; size: number; angle: number }) => {
    context.save();
    context.translate(options.x, options.y);
    context.rotate(options.angle);
    context.font = `italic 800 ${options.size}px "Avenir Next Condensed", "Helvetica Neue", sans-serif`;
    context.textAlign = 'center';
    context.textBaseline = 'middle';
    context.fillStyle = '#f7f8fa';
    context.fillText(text, 0, 0);
    context.restore();
  };
  write('POWERSTAGE', { x: width / 2, y: height / 4, size: 215, angle: Math.PI });
  write('POWERSTAGE', { x: width / 2, y: (height * 3) / 4, size: 215, angle: 0 });
  for (const x of [0.22, 0.78]) {
    write('START', { x: width * x, y: height / 4, size: 190, angle: Math.PI });
    write('START', { x: width * x, y: (height * 3) / 4, size: 190, angle: 0 });
  }
};

const inflate = () => {
  const path = new CurvePath<Vector3>();
  const straight = HALF_SPAN - CORNER;
  const shoulder = CREST - CORNER;
  path.add(new LineCurve3(new Vector3(-HALF_SPAN, FOOT, 0), new Vector3(-HALF_SPAN, shoulder, 0)));
  path.add(new QuadraticBezierCurve3(new Vector3(-HALF_SPAN, shoulder, 0), new Vector3(-HALF_SPAN, CREST, 0), new Vector3(-straight, CREST, 0)));
  path.add(new LineCurve3(new Vector3(-straight, CREST, 0), new Vector3(straight, CREST, 0)));
  path.add(new QuadraticBezierCurve3(new Vector3(straight, CREST, 0), new Vector3(HALF_SPAN, CREST, 0), new Vector3(HALF_SPAN, shoulder, 0)));
  path.add(new LineCurve3(new Vector3(HALF_SPAN, shoulder, 0), new Vector3(HALF_SPAN, FOOT, 0)));

  const geometry = new TubeGeometry(path, 260, RADIUS, 40, false);
  const { position, normal, uv } = geometry.attributes;
  for (let vertex = 0; vertex < position.count; vertex++) {
    const along = uv.getX(vertex) * 16;
    const seam = Math.abs(along - Math.round(along)) * 1.18;
    const around = uv.getY(vertex) * Math.PI * 2;
    const pinch = -0.05 * Math.exp(-((seam / 0.05) ** 2));
    const wrinkle = 0.012 * Math.sin(around * 19 + Math.round(along) * 2) * Math.exp(-seam / 0.13);
    const swell = pinch + wrinkle;
    position.setXYZ(
      vertex,
      position.getX(vertex) + normal.getX(vertex) * swell,
      position.getY(vertex) + normal.getY(vertex) * swell,
      position.getZ(vertex) + normal.getZ(vertex) * swell,
    );
  }
  geometry.computeVertexNormals();
  return geometry;
};

export const createArch = (grain: Texture) => {
  const print = paintTexture({ width: 4096, height: 832, colors: 'srgb', paint: paintArch });
  const material = new MeshStandardMaterial({ map: print, roughness: 0.42, bumpMap: grain, bumpScale: 0.6 });
  const geometry = inflate();

  const raise = (site: Site) => {
    if (site.index !== 0) return [];
    const row = roadRow(ARCH_Z);
    const arch = new Mesh(geometry, material);
    arch.name = 'arch';
    arch.position.set(row.x - site.originX, row.elevation, ARCH_Z);
    arch.rotation.y = row.heading;
    return [arch];
  };

  return { raise };
};
