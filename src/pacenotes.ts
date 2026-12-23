import type { Road } from './road';

export type PaceNote = { id: number; start: number; end: number; kind: 'left' | 'right' | 'crest' | 'jump' | 'chicane-left' | 'chicane-right'; severity: number; isLong: boolean };

const LOOKAHEAD = 320;
const CORNER_RADII = [21, 31, 44, 62, 95];
const FLAT_OUT_RADIUS = 125;
const LONG_CORNER = 62;
const CREST_STEP = 6;
const CREST_BEND = 0.0055;

const findCrests = (road: Road) => {
  const elevationAt = (arc: number) => road.at(road.zAtArc(arc)).elevation;
  const bendAt = (arc: number) => (2 * elevationAt(arc) - elevationAt(arc - CREST_STEP) - elevationAt(arc + CREST_STEP)) / CREST_STEP ** 2;
  const crests: number[] = [];
  for (let arc = 60; arc < road.finishArc; arc += 2) {
    const bend = bendAt(arc);
    if (road.jumps.some(({ lip, ramp, landing }) => arc > lip - ramp - 10 && arc < lip + landing + 10)) continue;
    if (bend > CREST_BEND && bend >= bendAt(arc - 2) && bend > bendAt(arc + 2)) crests.push(arc);
  }
  return crests;
};

export const createPaceNotes = (road: Road) => {
  const corners = road.bends
    .filter(({ radius }) => radius < FLAT_OUT_RADIUS)
    .map(({ start, end, sign, radius }) => ({
      start,
      end,
      kind: sign > 0 ? ('left' as const) : ('right' as const),
      severity: 1 + CORNER_RADII.filter((limit) => radius >= limit).length,
      isLong: end - start > LONG_CORNER,
    }));
  const crests = findCrests(road).map((arc) => ({ start: arc, end: arc, kind: 'crest' as const, severity: 0, isLong: false }));
  const jumps = road.jumps.map(({ lip }) => ({ start: lip, end: lip, kind: 'jump' as const, severity: 0, isLong: false }));
  const chicanes = road.chicanes.map(([entry, exit]) => ({
    start: entry.start,
    end: exit.end,
    kind: entry.sign > 0 ? ('chicane-left' as const) : ('chicane-right' as const),
    severity: 0,
    isLong: false,
  }));
  const notes: PaceNote[] = [...corners, ...crests, ...jumps, ...chicanes].sort((a, b) => a.start - b.start).map((note, index) => ({ id: index + 1, ...note }));

  return { upcoming: (arc: number) => notes.filter((note) => note.end > arc && note.start < arc + LOOKAHEAD) };
};
