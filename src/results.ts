import { decodeTrail, encodeTrail, type Pose } from './ghost';
import { STAGE_IDS, type StageId } from './stages';
import { readStored, removeStored, writeStored } from './storage';

export type Result = { total: number; splits: number[]; trail: Pose[] };

const known = new Map<StageId, Result | null>();
for (const stage of STAGE_IDS) removeStored(`powerstage.best.${stage}`);

const parseResult = (stored: string): Result | null => {
  const [times, trail = ''] = stored.split(';');
  const [total, ...splits] = times.split(',').map(Number);
  if (![total, ...splits].every((seconds) => seconds > 0 && Number.isFinite(seconds))) return null;
  return { total, splits, trail: decodeTrail(trail, total) };
};

export const readBest = (stage: StageId): Result | null => {
  const cached = known.get(stage);
  if (cached !== undefined) return cached;
  const best = parseResult(readStored(`powerstage.v2.best.${stage}`) ?? '');
  known.set(stage, best);
  return best;
};

export const saveBest = (stage: StageId, result: Result) => {
  const key = `powerstage.v2.best.${stage}`;
  const times = [result.total, ...result.splits].join();
  known.set(stage, result);
  if (!writeStored(key, `${times};${encodeTrail(result.trail)}`)) writeStored(key, times);
};
