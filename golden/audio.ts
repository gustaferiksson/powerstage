import { type AudioFrame, createAudio } from '../web/src/audio';
import type { PaceNote } from '../web/src/pacenotes';

const RATE = 48000;
const STEP = 768;

const still: AudioFrame = { rpm: 900, throttle: 0, speed: 0, slip: 0, impact: 0, isAirborne: false, isOffRoad: false, isPaved: false, gear: 1 };

const sceneAt = (time: number): AudioFrame => {
  if (time < 1) return { ...still, rpm: 900 + 3600 * time };
  if (time < 4) return { ...still, rpm: 3000 + 1700 * (time - 1), throttle: 1, speed: 12 * (time - 1), slip: 0.1, gear: 1 + Math.floor((time - 1) * 1.5) };
  if (time < 5) return { ...still, rpm: 7600 - 2500 * (time - 4), speed: 36, slip: 0.05 };
  if (time < 6.5) return { ...still, rpm: 5200, throttle: 0.7, speed: 30, slip: 0.8 };
  if (time < 8) return { ...still, rpm: 5600, throttle: 0.6, speed: 28, slip: 0.55, isPaved: true };
  if (time < 9.5) return { ...still, rpm: 5600, throttle: 0.6, speed: 28, slip: 0.95, isPaved: true };
  if (time < 10.5) return { ...still, rpm: 4800, throttle: 0.5, speed: 25, slip: 0.7, isPaved: true, isOffRoad: true };
  if (time < 11) return { ...still, rpm: 7000, throttle: 1, speed: 40, isAirborne: true };
  if (time < 11.5) return { ...still, rpm: 6000, throttle: 0.4, speed: 38, slip: 0.3, impact: 6 };
  if (time < 13) return { ...still, rpm: 8200, throttle: 1, speed: 55 };
  return { ...still, rpm: 3000, throttle: 0.2, speed: 10 };
};

const seeded = (seed: number) => {
  let state = seed | 0;
  return () => {
    state = (state + 0x6d2b79f5) | 0;
    let mixed = Math.imul(state ^ (state >>> 15), 1 | state);
    mixed = (mixed + Math.imul(mixed ^ (mixed >>> 7), 61 | mixed)) ^ mixed;
    return ((mixed ^ (mixed >>> 14)) >>> 0) / 4294967296;
  };
};

const speech = { speaking: false, pending: false, phrases: [] as string[], speak: ({ text }: { text: string }) => { if (text) speech.phrases.push(text); }, cancel: () => undefined, getVoices: () => [] };

const run = async (seconds: number) => {
  Math.random = seeded(9);
  Object.defineProperty(window, 'speechSynthesis', { value: speech, configurable: true });
  const context = new OfflineAudioContext(1, RATE * seconds, RATE);
  const resume = context.resume.bind(context);
  context.resume = () => Promise.resolve();
  Object.assign(window, { AudioContext: function () { return context; } });
  const audio = createAudio({ isMuted: false });
  audio.start();
  const step = (frame: number) => {
    const time = frame / RATE;
    if (frame === 0 || frame === STEP * 30) audio.beep('count');
    if (frame === STEP * 62) audio.beep('go');
    speech.speaking = time > 12 && time < 12.6;
    if (time > 11.9 && time < 12.8) audio.callNote(undefined);
    if (frame === STEP * 850) audio.setMuted(true);
    if (frame === STEP * 870) audio.setMuted(false);
    audio.update(sceneAt(time));
  };
  step(0);
  for (let frame = STEP; frame < RATE * seconds; frame += STEP) {
    context.suspend(frame / RATE).then(() => {
      step(frame);
      void resume();
    });
  }
  const rendered = await context.startRendering();
  const bytes = new Uint8Array(rendered.getChannelData(0).buffer);
  let text = '';
  for (let at = 0; at < bytes.length; at += 32768) text += String.fromCharCode(...bytes.subarray(at, at + 32768));

  speech.speaking = false;
  const kinds: PaceNote['kind'][] = ['left', 'right', 'crest', 'jump', 'chicane-left', 'chicane-right'];
  let id = 1;
  for (const kind of kinds) for (const severity of [0, 1, 6]) for (const isLong of [false, true]) audio.callNote({ id: id++, start: 0, end: 1, kind, severity, isLong });
  return { samples: btoa(text), phrases: speech.phrases };
};
Object.assign(window, { run });
