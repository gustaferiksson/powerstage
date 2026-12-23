type Biquad = [frequency: number, q: number, decibels: number];

const VOICE = { pipe: 2.6, resonance: 0.55, unevenness: 0.1, punch: 0.0019, rasp: 0.45, drive: 2.2, radiation: 0.95, brightness: 2600, body: [[120, 1.2, 6], [300, 1.4, 5], [650, 1.6, 3]] as Biquad[] };
const ANCHORS = [1100, 1700, 2500, 3400, 4500, 5800, 7200, 8600];
const LOOP_SECONDS = 1.7;
const CYLINDERS = [{ level: 1, lag: 0 }, { level: 0.66, lag: 0.05 }, { level: 0.92, lag: -0.03 }, { level: 0.55, lag: 0.07 }];
const SOUND_SPEED = 480;
const SAMPLE_RATE = 32000;

const createRandom = (seed: number) => {
  let state = seed;
  return () => {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    return state / 2147483648 - 1;
  };
};

const createPeak = ([frequency, q, decibels]: Biquad) => {
  const amplitude = 10 ** (decibels / 40);
  const angle = (2 * Math.PI * frequency) / SAMPLE_RATE;
  const alpha = Math.sin(angle) / (2 * q);
  const scale = 1 / (1 + alpha / amplitude);
  const [b0, b1, b2, a2] = [1 + alpha * amplitude, -2 * Math.cos(angle), 1 - alpha * amplitude, 1 - alpha / amplitude].map((value) => value * scale);
  let [x1, x2, y1, y2] = [0, 0, 0, 0];
  return (x: number) => {
    const y = b0 * x + b1 * x1 + b2 * x2 - b1 * y1 - a2 * y2;
    [x2, x1, y2, y1] = [x1, x, y1, y];
    return y;
  };
};

const createPipe = ({ metres, reflection, damping }: { metres: number; reflection: number; damping: number }) => {
  const echo = new Float32Array(Math.round((2 * metres * SAMPLE_RATE) / SOUND_SPEED));
  let index = 0;
  let dulled = 0;
  return (x: number) => {
    dulled += (echo[index] - dulled) * damping;
    const y = x - reflection * dulled;
    echo[index] = y;
    index = (index + 1) % echo.length;
    return y;
  };
};

const createExhaust = (drive: number) => {
  const header = createPipe({ metres: 0.55, reflection: 0.45, damping: 0.55 });
  const tail = createPipe({ metres: VOICE.pipe, reflection: VOICE.resonance, damping: 0.35 });
  const peaks = VOICE.body.map((peak) => createPeak(peak));
  const dulling = 1 - Math.exp((-2 * Math.PI * VOICE.brightness) / SAMPLE_RATE);
  const stages = [0, 0, 0];
  let steady = 0;
  let before = 0;
  return (x: number) => {
    const pressure = tail(header(x));
    steady += (pressure - steady) * 0.004;
    const pushed = Math.tanh((pressure - steady) * drive + 0.18) - Math.tanh(0.18);
    const radiated = pushed - VOICE.radiation * before;
    before = pushed;
    return stages.reduce((sound, stage, index) => {
      stages[index] = stage + (sound - stage) * dulling;
      return stages[index];
    }, peaks.reduce((sound, peak) => peak(sound), radiated));
  };
};

const normalise = (samples: Float32Array<ArrayBuffer>, target: number) => {
  const mean = samples.reduce((sum, sample) => sum + sample, 0) / samples.length;
  const loudness = Math.sqrt(samples.reduce((sum, sample) => sum + (sample - mean) ** 2, 0) / samples.length);
  return samples.map((sample) => ((sample - mean) * target) / loudness);
};

const renderLoop = (rpm: number, { isOnPower }: { isOnPower: boolean }) => {
  const random = createRandom(Math.round(rpm) + (isOnPower ? 1 : 0));
  const cycles = Math.round((LOOP_SECONDS * rpm) / 120);
  const length = Math.round((cycles * 120 * SAMPLE_RATE) / rpm);
  const spacing = length / (cycles * CYLINDERS.length);
  const pulses = new Float32Array(length);
  let hiss = 0;
  const unevenness = isOnPower ? VOICE.unevenness : VOICE.unevenness * 2.2;
  const [rise, decay, suction] = isOnPower ? [0.00022, VOICE.punch, 0.0045] : [0.0005, VOICE.punch * 0.7, 0.006];

  for (let firing = 0; firing < cycles * CYLINDERS.length; firing++) {
    const { level, lag } = CYLINDERS[firing % CYLINDERS.length];
    const strength = level * (1 + random() * unevenness);
    const from = Math.round((firing + lag + random() * 0.012) * spacing);
    for (let step = 0; step < SAMPLE_RATE * 0.028; step++) {
      const time = step / SAMPLE_RATE;
      hiss += (random() - hiss) * 0.3;
      const blast = Math.exp(-time / decay) - Math.exp(-time / rise);
      const pull = 0.32 * (time / suction) * Math.exp(1 - time / suction);
      const place = (from + step + length) % length;
      pulses[place] += strength * (blast * (1 + hiss * 2 * VOICE.rasp) - pull);
    }
  }

  const exhaust = createExhaust(isOnPower ? VOICE.drive : VOICE.drive * 0.45);
  for (const pulse of pulses) exhaust(pulse);
  return { samples: normalise(pulses.map((pulse) => exhaust(pulse)), 0.2), rpm: (cycles * 120 * SAMPLE_RATE) / length };
};

const renderBang = (seed: number) => {
  const random = createRandom(seed);
  const exhaust = createExhaust(2);
  let dulled = 0;
  const samples = new Float32Array(Math.round(SAMPLE_RATE * 0.45)).map((_, step) => {
    const time = step / SAMPLE_RATE;
    const burst = (1.6 * Math.exp(-time / 0.014) + random() * 1.1 * Math.exp(-time / 0.05)) * (1 - Math.exp(-time / 0.004));
    dulled += (exhaust(burst) - dulled) * 0.12;
    return dulled;
  });
  return normalise(samples, 0.2);
};

const toBuffer = (samples: Float32Array<ArrayBuffer>) => {
  const buffer = new AudioBuffer({ length: samples.length, sampleRate: SAMPLE_RATE });
  buffer.copyToChannel(samples, 0);
  return buffer;
};

export const renderEngine = () => ({
  loops: ANCHORS.flatMap((anchor, index) =>
    [true, false].map((isOnPower) => {
      const { samples, rpm } = renderLoop(anchor, { isOnPower });
      return { index, rpm, isOnPower, buffer: toBuffer(samples) };
    }),
  ),
  bangs: [11, 23, 47, 91].map((seed) => toBuffer(renderBang(seed))),
});

export const createEngineSound = (context: AudioContext, target: AudioNode, { loops, bangs }: ReturnType<typeof renderEngine>) => {
  const startAt = context.currentTime + 0.05;
  const players = loops.map(({ index, rpm, isOnPower, buffer }) => {
    const source = context.createBufferSource();
    source.buffer = buffer;
    source.loop = true;
    source.playbackRate.value = ANCHORS[0] / rpm;
    const gain = context.createGain();
    gain.gain.value = 0;
    source.connect(gain).connect(target);
    source.start(startAt);
    return { index, rpm, isOnPower, rate: source.playbackRate, gain: gain.gain };
  });

  const update = ({ rpm, load, now }: { rpm: number; load: number; now: number }) => {
    const wobbling = rpm * (1 + 0.004 * Math.sin(now * 31) + 0.003 * Math.sin(now * 53));
    const above = ANCHORS.findIndex((anchor) => anchor > rpm);
    const upper = above === -1 ? ANCHORS.length - 1 : Math.max(1, above);
    const share = Math.max(0, Math.min(1, (rpm - ANCHORS[upper - 1]) / (ANCHORS[upper] - ANCHORS[upper - 1])));
    const loudness = 0.55 + 0.45 * Math.min(1, rpm / 7000);
    for (const loop of players) {
      const near = loop.index === upper ? share : loop.index === upper - 1 ? 1 - share : 0;
      const side = loop.isOnPower ? load : (1 - load) * 0.5;
      loop.rate.setTargetAtTime(wobbling / loop.rpm, now, 0.012);
      loop.gain.setTargetAtTime(near * side * loudness, now, 0.02);
    }
  };

  const bang = (at: number, strength: number) => {
    const source = context.createBufferSource();
    source.buffer = bangs[Math.floor(Math.random() * bangs.length)];
    source.playbackRate.value = 0.7 + Math.random() * 0.3;
    const gain = context.createGain();
    gain.gain.value = strength;
    source.connect(gain).connect(target);
    source.start(at);
  };

  return { update, bang };
};
