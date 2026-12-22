import type { StageId } from './stages';

export type Result = { total: number; splits: number[] };

export const readBest = (stage: StageId): Result | null => {
  const [total, ...splits] = (localStorage.getItem(`powerstage.best.${stage}`) ?? '').split(',').map(Number);
  if (![total, ...splits].every((seconds) => seconds > 0)) return null;
  return { total, splits };
};

export const saveBest = (stage: StageId, { total, splits }: Result) => localStorage.setItem(`powerstage.best.${stage}`, [total, ...splits].join());
