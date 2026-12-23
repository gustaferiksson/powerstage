import type { PaceNote } from './pacenotes';

export type AudioFrame = { rpm: number; throttle: number; speed: number; slip: number; impact: number; isAirborne: boolean; isOffRoad: boolean; isPaved: boolean };

const SEVERITY_WORDS = ['', 'one', 'two', 'three', 'four', 'five', 'six'];
const CALLS: Partial<Record<PaceNote['kind'], string>> = { crest: 'over crest', jump: 'jump', 'chicane-left': 'chicane left', 'chicane-right': 'chicane right' };
const BEEPS = { count: { frequency: 520, seconds: 0.16 }, go: { frequency: 1040, seconds: 0.7 } };
const VOLUME = 0.6;
const DUCKING = 0.5;

const bounded = (value: number, max: number) => {
  if (!Number.isFinite(value)) return 0;
  return Math.min(max, Math.max(0, value));
};

const createGain = (context: AudioContext, value: number, target: AudioNode | AudioParam) => {
  const gain = context.createGain();
  gain.gain.value = value;
  if (target instanceof AudioNode) gain.connect(target);
  else gain.connect(target);
  return gain;
};

type FilterSettings = { type: BiquadFilterType; frequency: number; q: number };

const createFilter = (context: AudioContext, { type, frequency, q }: FilterSettings, target: AudioNode) => {
  const filter = context.createBiquadFilter();
  filter.type = type;
  filter.frequency.value = frequency;
  filter.Q.value = q;
  filter.connect(target);
  return filter;
};

type OscillatorSettings = { shape: OscillatorType | PeriodicWave; frequency: number };

const createOscillator = (context: AudioContext, { shape, frequency }: OscillatorSettings, target: AudioNode) => {
  const oscillator = context.createOscillator();
  if (shape instanceof PeriodicWave) oscillator.setPeriodicWave(shape);
  else oscillator.type = shape;
  oscillator.frequency.value = frequency;
  oscillator.connect(target);
  oscillator.start();
  return oscillator;
};

const createWave = (context: AudioContext, amplitudes: number[]) => {
  const real = new Float32Array(amplitudes.length + 1);
  const imaginary = new Float32Array(amplitudes.length + 1);
  amplitudes.forEach((amplitude, index) => {
    const phase = index * index * 2.4;
    real[index + 1] = amplitude * Math.cos(phase);
    imaginary[index + 1] = amplitude * Math.sin(phase);
  });
  return context.createPeriodicWave(real, imaginary);
};

const createGraph = (context: AudioContext, volume: number) => {
  const output = createGain(context, volume, context.destination);
  const compressor = context.createDynamicsCompressor();
  compressor.threshold.value = -18;
  compressor.knee.value = 8;
  compressor.ratio.value = 6;
  compressor.attack.value = 0.004;
  compressor.release.value = 0.18;
  compressor.connect(output);

  const noiseBuffer = context.createBuffer(1, context.sampleRate * 3, context.sampleRate);
  const samples = noiseBuffer.getChannelData(0);
  for (let index = 0; index < samples.length; index += 1) samples[index] = Math.random() * 2 - 1;
  const noise = context.createBufferSource();
  noise.buffer = noiseBuffer;
  noise.loop = true;
  noise.start();

  const engine = createGain(context, 0, compressor);
  const lowpass = createFilter(context, { type: 'lowpass', frequency: 1200, q: 0.9 }, engine);
  const body = createGain(context, 0.55, lowpass);
  const shaper = context.createWaveShaper();
  const curve = new Float32Array(2048);
  for (let index = 0; index < curve.length; index += 1) {
    const x = (index / (curve.length - 1)) * 2 - 1;
    curve[index] = Math.tanh(2.6 * x + 0.35 * x * x) * 0.9;
  }
  shaper.curve = curve;
  shaper.oversample = '2x';
  shaper.connect(body);

  const formants = [[430, 3, 0.7], [1150, 4, 0.55], [2500, 5, 0.3]].map(([frequency, q, level]) => {
    const gain = createGain(context, level, lowpass);
    const filter = createFilter(context, { type: 'bandpass', frequency, q }, gain);
    shaper.connect(filter);
    return filter;
  });

  const drive = createGain(context, 0.6, shaper);
  const roughness = createGain(context, 1, drive);
  const jitter = createGain(context, 0.5, roughness.gain);
  noise.connect(createFilter(context, { type: 'lowpass', frequency: 90, q: 0.7 }, createGain(context, 4, jitter)));

  const firingWave = createWave(context, Array.from({ length: 40 }, (_, index) => 1 / (index + 1) ** 0.85));
  const cycleWave = createWave(context, Array.from({ length: 48 }, (_, index) => ((index + 1) % 4 === 0 ? 0.3 : 1) / (index + 1) ** 0.7));
  const firing = [-9, 0, 11].map((detune) => {
    const oscillator = createOscillator(context, { shape: firingWave, frequency: 75 }, createGain(context, 0.22, roughness));
    oscillator.detune.value = detune;
    return oscillator;
  });
  const cycle = createOscillator(context, { shape: cycleWave, frequency: 19 }, createGain(context, 0.2, roughness));
  const lope = createOscillator(context, { shape: 'sine', frequency: 19 }, createGain(context, 0.22, roughness.gain));
  const fundamental = createOscillator(context, { shape: 'sine', frequency: 75 }, createGain(context, 0.4, engine));

  const exhaust = createGain(context, 0, compressor);
  const exhaustPulse = createGain(context, 0.6, exhaust);
  const exhaustFilter = createFilter(context, { type: 'bandpass', frequency: 300, q: 0.9 }, exhaustPulse);
  noise.connect(exhaustFilter);
  const exhaustBeat = createOscillator(context, { shape: 'sawtooth', frequency: 75 }, createGain(context, 0.55, exhaustPulse.gain));

  const whineGain = createGain(context, 0, compressor);
  const whine = createOscillator(context, { shape: createWave(context, [1, 0.45, 0.2, 0.1]), frequency: 200 }, whineGain);
  const whistleGain = createGain(context, 0, compressor);
  const whistle = createOscillator(context, { shape: 'sine', frequency: 2200 }, whistleGain);

  const squealGain = createGain(context, 0, compressor);
  const squeal = createOscillator(context, { shape: createWave(context, [1, 0.5, 0.35, 0.12, 0.08]), frequency: 800 }, squealGain);
  noise.connect(createFilter(context, { type: 'lowpass', frequency: 40, q: 0.7 }, createGain(context, 900, squeal.frequency)));

  const createNoiseBand = (type: BiquadFilterType, frequency: number, q: number) => {
    const gain = createGain(context, 0, compressor);
    const filter = createFilter(context, { type, frequency, q }, gain);
    noise.connect(filter);
    return { gain: gain.gain, filter: filter.frequency };
  };

  const thumpGain = createGain(context, 0, compressor);
  createOscillator(context, { shape: 'sine', frequency: 58 }, thumpGain);

  return {
    output,
    engine: engine.gain,
    drive: drive.gain,
    lowpass: lowpass.frequency,
    formants,
    firing,
    cycle,
    lope,
    fundamental,
    exhaust: exhaust.gain,
    exhaustFilter: exhaustFilter.frequency,
    exhaustBeat,
    whine,
    whineGain: whineGain.gain,
    whistle,
    whistleGain: whistleGain.gain,
    squeal: squeal.frequency,
    squealGain: squealGain.gain,
    turbo: createNoiseBand('bandpass', 3000, 6),
    roll: createNoiseBand('lowpass', 500, 0.8),
    studs: createNoiseBand('bandpass', 4200, 1.4),
    wind: createNoiseBand('bandpass', 500, 0.5),
    blowOff: createNoiseBand('bandpass', 2300, 1.8),
    crackle: createNoiseBand('lowpass', 1800, 2),
    thudNoise: createNoiseBand('lowpass', 220, 1),
    thump: thumpGain.gain,
  };
};

export const createAudio = (options: { isMuted: boolean }) => {
  let { isMuted } = options;
  let context: AudioContext | null = null;
  let graph: ReturnType<typeof createGraph> | null = null;
  let boost = 0;
  let isOnPower = false;
  let lastImpact = 0;
  let lastTime = 0;
  let lastCalled = 0;

  const start = () => {
    lastCalled = 0;
    context ??= new AudioContext();
    graph ??= createGraph(context, isMuted ? 0 : VOLUME);
    void context.resume();
    // iOS only lets the page speak later if it first spoke from a tap.
    window.speechSynthesis?.speak(new SpeechSynthesisUtterance(''));
  };

  const pause = () => {
    window.speechSynthesis?.cancel();
    void context?.suspend();
  };

  const update = (frame: AudioFrame) => {
    if (!context || !graph) return;
    const now = context.currentTime;
    const delta = Math.min(0.1, Math.max(0, now - lastTime));
    const rpm = Math.max(900, bounded(frame.rpm, 9000));
    const throttle = bounded(frame.throttle, 1);
    const speed = bounded(frame.speed, 90);
    const slip = bounded(frame.slip, 1);
    const impact = bounded(frame.impact, 12);
    const revs = bounded((rpm - 2200) / 6200, 1);
    const firingFrequency = rpm / 30;

    const boostTarget = throttle * bounded((rpm - 2500) / 2500, 1);
    boost += (boostTarget - boost) * (1 - Math.exp(-delta * (boostTarget > boost ? 3.5 : 6)));

    const isLifting = isOnPower && throttle < 0.25;
    if (throttle > 0.6) isOnPower = true;
    if (isLifting) isOnPower = false;

    if (isLifting && rpm > 4800) {
      const { blowOff, crackle } = graph;
      blowOff.gain.cancelScheduledValues(now);
      for (let pulse = 0; pulse < 6; pulse += 1) {
        const at = now + pulse * 0.048;
        blowOff.gain.setTargetAtTime(0.32 * (0.4 + boost) * 0.75 ** pulse, at, 0.004);
        blowOff.gain.setTargetAtTime(0, at + 0.018, 0.008);
      }
      crackle.gain.cancelScheduledValues(now);
      for (let pop = 0; pop < 9; pop += 1) {
        const at = now + 0.08 + pop * 0.075 + Math.random() * 0.045;
        crackle.gain.setTargetAtTime(0.35 + Math.random() * 0.75, at, 0.002);
        crackle.gain.setTargetAtTime(0, at + 0.012, 0.01);
      }
    }

    if (impact > 1 && impact > lastImpact + 0.5) {
      const strength = bounded(impact / 8, 1);
      graph.thump.cancelScheduledValues(now);
      graph.thump.setTargetAtTime(0.9 * strength, now, 0.004);
      graph.thump.setTargetAtTime(0, now + 0.04, 0.07);
      graph.thudNoise.gain.cancelScheduledValues(now);
      graph.thudNoise.gain.setTargetAtTime(1.3 * strength, now, 0.003);
      graph.thudNoise.gain.setTargetAtTime(0, now + 0.03, 0.09);
    }

    lastImpact = impact;
    lastTime = now;

    for (const oscillator of graph.firing) oscillator.frequency.setTargetAtTime(firingFrequency, now, 0.025);
    graph.fundamental.frequency.setTargetAtTime(firingFrequency, now, 0.025);
    graph.exhaustBeat.frequency.setTargetAtTime(firingFrequency, now, 0.025);
    graph.cycle.frequency.setTargetAtTime(rpm / 120, now, 0.025);
    graph.lope.frequency.setTargetAtTime(rpm / 120, now, 0.025);

    graph.engine.setTargetAtTime(0.2 + 0.17 * throttle + 0.08 * revs, now, 0.05);
    graph.drive.setTargetAtTime(0.45 + 0.85 * throttle, now, 0.04);
    graph.lowpass.setTargetAtTime(700 + 1400 * revs + 3800 * throttle, now, 0.05);
    for (const [index, formant] of graph.formants.entries()) formant.frequency.setTargetAtTime([430, 1150, 2500][index] * (0.85 + 0.35 * revs), now, 0.08);

    graph.exhaust.setTargetAtTime(0.07 + 0.2 * throttle, now, 0.05);
    graph.exhaustFilter.setTargetAtTime(180 + firingFrequency * 2.2, now, 0.05);

    graph.whine.frequency.setTargetAtTime(180 + speed * 42, now, 0.04);
    graph.whineGain.setTargetAtTime(bounded(speed / 25, 1) * (0.018 + 0.022 * throttle), now, 0.08);
    graph.whistle.frequency.setTargetAtTime(2200 + 5200 * boost, now, 0.06);
    graph.whistleGain.setTargetAtTime(0.028 * boost * boost, now, 0.06);
    graph.turbo.filter.setTargetAtTime(1800 + 4000 * boost, now, 0.06);
    graph.turbo.gain.setTargetAtTime(0.12 * boost, now, 0.06);

    const isOnTarmac = frame.isPaved && !frame.isOffRoad;
    const screech = isOnTarmac && !frame.isAirborne ? bounded((slip - 0.6) * 2.5, 1) * bounded(speed / 8, 1) : 0;
    graph.squeal.setTargetAtTime(720 + speed * 5 + slip * 160, now, 0.05);
    graph.squealGain.setTargetAtTime(0.09 * screech, now, 0.05);

    const contact = frame.isAirborne ? 0 : bounded(speed / 30, 1);
    graph.roll.filter.setTargetAtTime(frame.isOffRoad ? 260 + speed * 4 : 600 + speed * 22, now, 0.1);
    graph.roll.gain.setTargetAtTime(contact * (frame.isOffRoad ? 0.55 : 0.2) * (1 + 1.2 * slip), now, 0.06);
    const looseness = isOnTarmac ? 0.12 : 1;
    graph.studs.gain.setTargetAtTime(looseness * (contact * (frame.isOffRoad ? 0.02 : 0.045) + (frame.isAirborne ? 0 : 0.16 * slip * bounded(speed / 8, 1))), now, 0.05);
    graph.studs.filter.setTargetAtTime(3200 + speed * 30 - slip * 800, now, 0.08);

    graph.wind.filter.setTargetAtTime(300 + speed * 14, now, 0.15);
    graph.wind.gain.setTargetAtTime(0.28 * bounded(speed / 55, 1) ** 2, now, 0.15);
  };

  const callNote = (note: PaceNote | undefined) => {
    const synthesis = window.speechSynthesis;
    if (!context || !graph || !synthesis || isMuted) return;
    const isSpeaking = synthesis.speaking || synthesis.pending;
    graph.output.gain.setTargetAtTime(isSpeaking ? VOLUME * DUCKING : VOLUME, context.currentTime, 0.08);
    if (isSpeaking || !note || note.id === lastCalled) return;

    lastCalled = note.id;
    const severity = SEVERITY_WORDS[note.severity] ?? '';
    const phrase = CALLS[note.kind] ?? `${note.kind} ${severity}${note.isLong ? ' long' : ''}`;
    const british = synthesis.getVoices().filter((voice) => voice.lang.replace('_', '-') === 'en-GB');
    const utterance = new SpeechSynthesisUtterance(phrase);
    utterance.lang = 'en-GB';
    utterance.voice = british.find((voice) => /Daniel|UK English Male/.test(voice.name)) ?? british[0] ?? null;
    utterance.rate = 1.35;
    synthesis.speak(utterance);
  };

  const beep = (kind: keyof typeof BEEPS) => {
    if (!context || !graph) return;
    const { frequency, seconds } = BEEPS[kind];
    const end = context.currentTime + seconds;
    const gain = createGain(context, 0, graph.output);
    gain.gain.setTargetAtTime(0.4, context.currentTime, 0.004);
    gain.gain.setTargetAtTime(0, end, 0.02);
    createOscillator(context, { shape: 'sine', frequency }, gain).stop(end + 0.2);
  };

  const setMuted = (next: boolean) => {
    isMuted = next;
    graph?.output.gain.setTargetAtTime(isMuted ? 0 : VOLUME, context?.currentTime ?? 0, 0.03);
    if (isMuted) window.speechSynthesis?.cancel();
  };

  return { start, pause, update, callNote, beep, setMuted };
};
