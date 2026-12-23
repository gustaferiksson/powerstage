const LEVELS = [1, 0.85, 0.72, 0.6];
const SLOW_FRAME = 0.021;
const CHANGE_INTERVAL = 3;
const FIRST_RETRY = 10;
const LAST_RETRY = 160;
const PROVEN_AFTER = 20;
const FRESH = { level: 0, slowFrames: 0, smoothFor: 0, sinceChange: 0, retryAfter: FIRST_RETRY, wasRaised: false };

export const createAdaptiveQuality = () => {
  const state = { ...FRESH };

  const update = (delta: number) => {
    state.sinceChange += delta;
    state.slowFrames = Math.max(0, state.slowFrames + (delta > SLOW_FRAME ? 1 : -0.08));
    state.smoothFor = state.slowFrames < 5 ? state.smoothFor + delta : 0;
    const isProven = state.sinceChange > PROVEN_AFTER;
    if (state.wasRaised && isProven) state.retryAfter = FIRST_RETRY;
    if (state.sinceChange < CHANGE_INTERVAL) return false;

    const isTooSlow = state.slowFrames >= 30 && state.level < LEVELS.length - 1;
    const canRaise = state.smoothFor >= state.retryAfter && state.level > 0;
    if (!isTooSlow && !canRaise) return false;
    if (isTooSlow && state.wasRaised && !isProven) state.retryAfter = Math.min(LAST_RETRY, state.retryAfter * 2);
    const level = state.level + (isTooSlow ? 1 : -1);
    Object.assign(state, { level, wasRaised: canRaise, slowFrames: 0, smoothFor: 0, sinceChange: 0 });
    return true;
  };

  return { update, quality: () => LEVELS[state.level], reset: () => Object.assign(state, FRESH) };
};
