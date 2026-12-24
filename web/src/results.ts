import { decodeTrail, encodeTrail, type Pose } from './ghost';
import { type Course, LENGTHS, STAGE_IDS } from './stages';
import { readStored, removeStored, writeStored } from './storage';

export type Result = { total: number; splits: number[]; trail: Pose[] };

const known = new Map<Course, Result | null>();
for (const stage of STAGE_IDS) {
  for (const length of LENGTHS) removeStored(`powerstage.v3.best.${stage}-${length}`);
}

const parseResult = (stored: string): Result | null => {
  const [times, trail = ''] = stored.split(';');
  const [total, ...splits] = times.split(',').map(Number);
  if (![total, ...splits].every((seconds) => seconds > 0 && Number.isFinite(seconds))) return null;
  return { total, splits, trail: decodeTrail(trail, total) };
};

export const readBest = (course: Course): Result | null => {
  const cached = known.get(course);
  if (cached !== undefined) return cached;
  const best = parseResult(readStored(`powerstage.v4.best.${course}`) ?? '');
  known.set(course, best);
  return best;
};

export const saveBest = (course: Course, result: Result) => {
  const key = `powerstage.v4.best.${course}`;
  const times = [result.total, ...result.splits].join();
  known.set(course, result);
  if (!writeStored(key, `${times};${encodeTrail(result.trail)}`)) writeStored(key, times);
};
