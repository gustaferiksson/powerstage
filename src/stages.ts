import greenSkyUrl from './assets/green-sky.jpg';
import sandSkyUrl from './assets/sand-sky.jpg';
import snowSkyUrl from './assets/sky.jpg';
import type { RoadPlan } from './road';

type Shade = [number, number, number];

export type StageDefinition = {
  name: string;
  road: RoadPlan;
  grip: { road: number; loose: number; frontBite: number; rearBite: number; rearGrip: number; brakeSlide: number; slide: number; keepsTraction: boolean };
  steering: { speed: number; rate: number; recovery: number; lock: number };
  handbrake: { strength: number; widest: number };
  sides: { hold: number; stopping: number; friction: number; plough: number; drag: number; thud: number };
  sky: {
    url: string;
    sunElevation: number;
    sunAzimuthInPanorama: number;
    intensity: number;
    ambient: Shade;
    sun: Shade;
    fog: { color: Shade; sunTint: Shade; density: number };
  };
  spray: { shade: Shade; sunlit: Shade; floating: number; rolling: number; bank: number; clouds: number; fromSlip: number };
  tracks: { color: Shade; opacity: number; fromSlip: number };
  isPaved: boolean;
};

export const STAGES = {
  snow: {
    name: 'Winter Forest',
    road: {
      rails: { valley: 0, hillside: 0 },
      relief: { climb: 1, bank: 0.72, cornerCut: 0.9, rolling: 1, hills: 60, dunes: 0, hillside: 0 },
      jumps: [[6, 28, 1.15], [11, 26, 1.05], [29, 28, 0.85]],
      chicanes: [[8, 42, -1], [24, 32, 1], [35, 36, 1]],
      widths: [[1, 3, 4.6], [7, 7, 3], [8, 9, 4.7], [12, 15, 4.3], [17, 20, 3], [21, 23, 4.3], [24, 25, 4.8], [30, 33, 3], [35, 36, 4.6]],
      bends: [
        [35, 60, 40], [-70, 38, 30], [85, 24, 50], [-40, 70, 25], [-60, 30, 20], [105, 18, 60], [-35, 90, 95], [-60, 70, 40],
        [50, 50, 125], [45, 55, 20], [-110, 17, 45], [40, 80, 95], [30, 260, 60], [-40, 280, 70], [35, 300, 60], [-25, 260, 80],
        [-40, 60, 60], [115, 20, 30], [-50, 40, 10], [30, 70, 40], [-90, 22, 25], [40, 240, 60], [30, 300, 70], [-30, 280, 80],
        [-45, 48, 105], [60, 75, 20], [50, 26, 15], [-105, 19, 50], [95, 27, 20], [-35, 110, 100], [-60, 42, 20], [100, 21, 40],
        [-50, 45, 10], [40, 40, 10], [-85, 25, 30], [30, 100, 115], [55, 36, 12], [-60, 30, 12], [65, 34, 25], [-50, 80, 30],
      ],
    },
    grip: { road: 0.97, loose: 0.6, frontBite: 9, rearBite: 7.5, rearGrip: 1, brakeSlide: 0, slide: 1, keepsTraction: false },
    steering: { speed: 6, rate: 7, recovery: 1, lock: 1 },
    handbrake: { strength: 1, widest: Number.POSITIVE_INFINITY },
    sides: { hold: 2500, stopping: 1200, friction: 0.2, plough: 700, drag: 130, thud: 0.4 },
    sky: {
      url: snowSkyUrl,
      sunElevation: 18.4,
      sunAzimuthInPanorama: 0.6409,
      intensity: 3,
      ambient: [0.052, 0.082, 0.15],
      sun: [6, 5.16, 4.08],
      fog: { color: [0.42, 0.56, 0.78], sunTint: [2.3, 2.1, 1.85], density: 0.0021 },
    },
    spray: { shade: [0.72, 0.84, 1.04], sunlit: [1, 0.86, 0.68], floating: 1, rolling: 0.55, bank: 1, clouds: 0.36, fromSlip: 0 },
    tracks: { color: [0.347, 0.434, 0.565], opacity: 0.34, fromSlip: 0 },
    isPaved: false,
  },
  sand: {
    name: 'Desert Dunes',
    road: {
      rails: { valley: 0, hillside: 0 },
      relief: { climb: 1.15, bank: 0.34, cornerCut: 0, rolling: 0.7, hills: 25, dunes: 17, hillside: 0 },
      jumps: [[4, 28, 1.05], [11, 26, 0.85], [26, 30, 1.3]],
      chicanes: [[9, 54, -1], [23, 26, -1], [32, 36, 1]],
      widths: [[5, 8, 4.3], [9, 10, 4.8], [15, 16, 4.6], [17, 19, 4.3], [21, 24, 4.7], [24, 25, 3.1], [26, 27, 5], [29, 31, 3], [32, 33, 4.6]],
      bends: [
        [-40, 90, 60], [75, 50, 40], [-90, 40, 30], [110, 22, 80], [-55, 120, 100], [-30, 260, 60], [45, 300, 70], [-35, 280, 60],
        [30, 260, 90], [45, 100, 150], [-115, 18, 40], [60, 70, 95], [55, 45, 60], [-80, 55, 20], [-35, 28, 25], [120, 20, 95],
        [-60, 140, 50], [35, 280, 70], [-50, 300, 70], [25, 260, 80], [45, 60, 30], [-60, 95, 30], [-50, 25, 20],
        [110, 24, 95], [-40, 60, 10], [-70, 38, 30], [55, 110, 115], [60, 30, 20], [-120, 16, 50], [60, 80, 40], [50, 28, 12],
        [-65, 34, 12], [-40, 70, 115], [100, 26, 30], [-45, 60, 40],
      ],
    },
    grip: { road: 1.12, loose: 0.58, frontBite: 14.4, rearBite: 11, rearGrip: 1, brakeSlide: 0, slide: 1, keepsTraction: false },
    steering: { speed: 11, rate: 7, recovery: 1, lock: 1.3 },
    handbrake: { strength: 1, widest: Number.POSITIVE_INFINITY },
    sides: { hold: 2000, stopping: 900, friction: 0.15, plough: 550, drag: 110, thud: 0.3 },
    sky: {
      url: sandSkyUrl,
      sunElevation: 46.5,
      sunAzimuthInPanorama: 0.6785,
      intensity: 5.5,
      ambient: [0.09, 0.08, 0.085],
      sun: [6.6, 5.9, 4.7],
      fog: { color: [0.74, 0.66, 0.58], sunTint: [1.7, 1.45, 1.1], density: 0.0013 },
    },
    spray: { shade: [0.62, 0.42, 0.26], sunlit: [0.62, 0.45, 0.28], floating: 0.16, rolling: 0.55, bank: 1, clouds: 0.36, fromSlip: 0 },
    tracks: { color: [0.2, 0.12, 0.065], opacity: 0.3, fromSlip: 0 },
    isPaved: false,
  },
  tarmac: {
    name: 'Alpine Pass',
    road: {
      rails: { valley: 62, hillside: 30 },
      relief: { climb: 0.85, bank: 0.1, cornerCut: 0, rolling: 0.7, hills: 35, dunes: 0, hillside: 26 },
      jumps: [],
      chicanes: [],
      widths: [[4, 4, 4.3], [9, 9, 4.3], [15, 15, 4.3], [18, 18, 4.3], [26, 26, 4.3]],
      bends: [
        [30, 110, 40], [-60, 70, 50], [50, 90, 90], [-65, 45, 30], [100, 19, 60], [-50, 280, 60], [-30, 320, 70], [35, 300, 60],
        [40, 120, 120], [-105, 18, 50], [65, 50, 25], [-40, 90, 20], [70, 38, 30], [-30, 130, 90], [40, 100, 25], [-100, 22, 40],
        [55, 60, 30], [50, 75, 110], [-110, 17, 45], [60, 240, 60], [25, 320, 70], [-40, 300, 70], [-35, 280, 60], [95, 24, 40],
        [-60, 48, 25], [-45, 95, 110], [110, 18, 45], [-65, 55, 20], [45, 80, 20], [-35, 120, 40],
      ],
    },
    grip: { road: 1.5, loose: 0.7, frontBite: 14, rearBite: 20, rearGrip: 1.2, brakeSlide: 0.8, slide: 0.35, keepsTraction: true },
    steering: { speed: 5, rate: 0.8, recovery: 3.5, lock: 0.8 },
    handbrake: { strength: 0.7, widest: 0.4 },
    sides: { hold: 300, stopping: 200, friction: 0.1, plough: 130, drag: 90, thud: 0.1 },
    sky: {
      url: greenSkyUrl,
      sunElevation: 42.8,
      sunAzimuthInPanorama: 0.6274,
      intensity: 3.3,
      ambient: [0.075, 0.095, 0.12],
      sun: [6.4, 5.9, 5],
      fog: { color: [0.27, 0.36, 0.42], sunTint: [1.6, 1.5, 1.4], density: 0.0008 },
    },
    spray: { shade: [0.4, 0.42, 0.44], sunlit: [0.45, 0.44, 0.42], floating: 0, rolling: 0.03, bank: 0.35, clouds: 0.92, fromSlip: 0.55 },
    tracks: { color: [0.012, 0.012, 0.013], opacity: 0.5, fromSlip: 0.6 },
    isPaved: true,
  },
} satisfies Record<string, StageDefinition>;

export const LENGTHS = ['full', 'half'] as const;
export type Length = (typeof LENGTHS)[number];

export const planRoad = (id: StageId, length: Length): RoadPlan => {
  const plan: RoadPlan = STAGES[id].road;
  if (length === 'full') return plan;
  const kept = Math.ceil(plan.bends.length / 2);
  return {
    ...plan,
    bends: plan.bends.slice(0, kept),
    jumps: plan.jumps.filter(([afterBend]) => afterBend < kept),
    chicanes: plan.chicanes.filter(([afterBend]) => afterBend < kept),
    widths: plan.widths.filter(([fromBend]) => fromBend < kept).map(([fromBend, toBend, halfWidth]) => [fromBend, Math.min(toBend, kept - 1), halfWidth]),
  };
};

export type StageId = keyof typeof STAGES;
export type Course = `${StageId}-${Length}`;
export const STAGE_IDS = ['snow', 'sand', 'tarmac'] as const satisfies StageId[];
