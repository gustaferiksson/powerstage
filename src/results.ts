import type { StageId } from './stages';

export type Result = { total: number; splits: number[] };

const saved = new Map<StageId, string>();

// Reading localStorage throws in a sandboxed iframe, so times then last until the page closes.
const openStorage = () => {
  try {
    return localStorage;
  } catch {
    return null;
  }
};
const storage = openStorage();

export const readBest = (stage: StageId): Result | null => {
  const stored = saved.get(stage) ?? storage?.getItem(`powerstage.best.${stage}`) ?? '';
  const [total, ...splits] = stored.split(',').map(Number);
  if (![total, ...splits].every((seconds) => seconds > 0)) return null;
  return { total, splits };
};

export const saveBest = (stage: StageId, { total, splits }: Result) => {
  const times = [total, ...splits].join();
  saved.set(stage, times);
  storage?.setItem(`powerstage.best.${stage}`, times);
};
