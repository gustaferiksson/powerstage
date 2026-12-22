import { roadCurvature, roadRow } from './road';

export type PaceNote = { id: number; z: number; end: number; kind: 'left' | 'right' | 'crest'; severity: number; isLong: boolean };

const GRID = 2;
const LOOKAHEAD = 320;
const LOOKBEHIND = 150;
const ENTER_CURVATURE = 1 / 170;
const EXIT_CURVATURE = 1 / 230;
const CORNER_RADII = [0, 34, 46, 65, 95];
const FLAT_OUT_RADIUS = 125;
const EXIT_SHARE = 0.5;
const CREST_STEP = 6;
const CREST_ENTER = 0.0055;
const CREST_EXIT = CREST_ENTER / 2;

type Corner = { start: number; end: number; sign: number; peak: number; isPartial: boolean };
type Crest = { z: number; peak: number; isPartial: boolean };

export const createPaceNotes = () => {
  let notes: PaceNote[] = [];
  let corner: Corner | null = null;
  let crest: Crest | null = null;
  let nextIndex = 0;
  let firstIndex = 0;
  let lastZ = Number.NaN;
  let nextId = 1;

  const addNote = (note: Omit<PaceNote, 'id'>) => {
    notes.push({ id: nextId, ...note });
    notes.sort((a, b) => a.z - b.z);
    nextId += 1;
  };

  const scanCorner = (z: number) => {
    const curvature = roadCurvature(z);
    const size = Math.abs(curvature);

    if (corner && (size < EXIT_CURVATURE || Math.sign(curvature) !== corner.sign)) {
      const radius = 1 / corner.peak;
      const severity = 1 + CORNER_RADII.filter((limit) => radius >= limit).length;
      const kind = corner.sign > 0 ? 'left' : 'right';
      if (!corner.isPartial && radius < FLAT_OUT_RADIUS) addNote({ z: corner.start, end: corner.end, kind, severity, isLong: z - corner.start > 55 });
      corner = null;
    }

    if (corner) {
      corner.peak = Math.max(corner.peak, size);
      if (size > corner.peak * EXIT_SHARE) corner.end = z;
      return;
    }
    if (size > ENTER_CURVATURE) corner = { start: z, end: z, sign: Math.sign(curvature), peak: size, isPartial: z === firstIndex * GRID };
  };

  const scanCrest = (z: number) => {
    const bend = -(roadRow(z + CREST_STEP).elevation - 2 * roadRow(z).elevation + roadRow(z - CREST_STEP).elevation) / CREST_STEP ** 2;

    if (crest && bend < CREST_EXIT) {
      if (!crest.isPartial) addNote({ z: crest.z, end: crest.z, kind: 'crest', severity: 0, isLong: false });
      crest = null;
    }

    if (crest) {
      if (bend <= crest.peak) return;
      crest.z = z;
      crest.peak = bend;
      return;
    }
    if (bend > CREST_ENTER) crest = { z, peak: bend, isPartial: z === firstIndex * GRID };
  };

  const update = (z: number) => {
    if (!Number.isFinite(z)) return [];
    if (Number.isNaN(lastZ) || z < lastZ - 5 || z > lastZ + 400) {
      notes = [];
      corner = null;
      crest = null;
      firstIndex = Math.floor((z - LOOKBEHIND) / GRID);
      nextIndex = firstIndex;
    }
    lastZ = z;

    while (nextIndex * GRID <= z + LOOKAHEAD) {
      scanCorner(nextIndex * GRID);
      scanCrest(nextIndex * GRID);
      nextIndex += 1;
    }

    notes = notes.filter((note) => note.end > z);
    return notes.slice();
  };

  return { update };
};
