export const ROAD_HALF_WIDTH = 3.7;

const LEAD = 300;
const LEAD_IN = 80;
const RUN_OFF = 1100;
const FINISH_STRAIGHT = 70;
const Z_STEP = 0.5;
const ARC_STEP = 0.1;
const CELL = 8;
const SIDE_ROOM = 470;
const WIDTH_FADE = 22;
const NARROWEST = 2.9;
const WIDEST = 5.2;
const CORNER_BANKS = { gentlest: 130, sharpest: 18, run: 20, fade: 12, outside: 0.65 };
const OPEN_GROUND = 24;
const VALLEY_SIDE = -1;
export const RAIL_GAP = 1.4;

const lattice = (x: number, y: number) => {
  const a = Math.imul(x | 0, 374761393) + Math.imul(y | 0, 668265263);
  const b = Math.imul(a ^ (a >>> 13), 1274126177);
  return ((b ^ (b >>> 16)) >>> 0) / 2147483648 - 1;
};

export const noise = (x: number, y: number) => {
  const xi = Math.floor(x);
  const yi = Math.floor(y);
  const fx = x - xi;
  const fy = y - yi;
  const u = fx * fx * fx * (fx * (fx * 6 - 15) + 10);
  const v = fy * fy * fy * (fy * (fy * 6 - 15) + 10);
  const top = lattice(xi, yi) * (1 - u) + lattice(xi + 1, yi) * u;
  const bottom = lattice(xi, yi + 1) * (1 - u) + lattice(xi + 1, yi + 1) * u;
  return top * (1 - v) + bottom * v;
};

export const smoothstep = (from: number, to: number, value: number) => {
  const t = Math.min(1, Math.max(0, (value - from) / (to - from)));
  return t * t * (3 - 2 * t);
};

export type RoadPlan = {
  bends: [turn: number, radius: number, straight: number][];
  jumps: [afterBend: number, run: number, height: number][];
  chicanes: [afterBend: number, run: number, firstTurn: 1 | -1][];
  widths: [fromBend: number, toBend: number, halfWidth: number][];
  rails: { valley: number; hillside: number };
  relief: { climb: number; bank: number; cornerCut: number; rolling: number; hills: number; dunes: number; hillside: number };
};

type Bend = { start: number; end: number; middle: number; sign: number; radius: number };
type Jump = { lip: number; height: number; ramp: number; landing: number };

const CHICANE = { degrees: 40, radius: 18, gap: 2 };
const LIP_ROUNDING = [-1.2, -0.6, 0, 0.6, 1.2];

const liftAt = (arc: number, jumps: Jump[]) => {
  const jump = jumps.find(({ lip, ramp, landing }) => arc > lip - ramp - 5 && arc < lip + landing + 50);
  if (!jump) return 0;
  const { lip, height, ramp, landing } = jump;
  let lift = 0;
  for (const shift of LIP_ROUNDING) {
    const past = arc + shift - lip;
    const climb = Math.max(0, 1 + Math.min(0, past) / ramp) ** 2;
    lift += height * (climb - 1.5 * smoothstep(0, landing, past) + 0.5 * smoothstep(landing, landing + 45, past));
  }
  return lift / LIP_ROUNDING.length;
};

const widthAt = (arc: number, { bends, chicanes, widths }: { bends: Bend[]; chicanes: Bend[][]; widths: RoadPlan['widths'] }) => {
  const turns = [...bends, ...chicanes.flat()];
  const within = (start: number, end: number) => smoothstep(start - WIDTH_FADE, start, arc) * smoothstep(end + WIDTH_FADE, end, arc);
  const section = widths.reduce((sum, [from, to, halfWidth]) => sum + (halfWidth - ROAD_HALF_WIDTH) * within(bends[from].middle, bends[to].middle), 0);
  const corner = Math.max(...turns.map(({ start, end, radius }) => (0.5 + 0.6 * smoothstep(50, 20, radius)) * within(start, end)));
  const tightness = Math.max(...turns.map(({ start, end, radius }) => smoothstep(50, 25, radius) * within(start, end)));
  const narrowing = Math.min(0, section) * (1 - tightness);
  return Math.max(NARROWEST, Math.min(WIDEST, ROAD_HALF_WIDTH + Math.max(0, section) + narrowing + corner * (1 + 0.8 * narrowing)));
};

const bankAt = (arc: number, { turns, side, cornerCut }: { turns: Bend[]; side: 1 | -1; cornerCut: number }) => {
  const { gentlest, sharpest, run, fade, outside } = CORNER_BANKS;
  const within = (from: number, to: number) => smoothstep(from - fade, from, arc) * smoothstep(to + fade, to, arc);
  const cuts = turns.map(({ start, end, sign, radius }) => {
    const sharpness = Math.max(0, Math.min(1, (gentlest - radius) / (gentlest - sharpest)));
    if (sign === side) return sharpness * within(start, end);
    return sharpness * outside * Math.max(within(start - run, start), within(end, end + run));
  });
  return 1 - cornerCut * Math.max(...cuts);
};

const traceRoad = ({ bends: plan, chicanes: chicanePlan }: RoadPlan) => {
  const table = { x: [0], heading: [0], curvature: [0], arc: [-LEAD] };
  const bends: Bend[] = [];
  const chicanes: Bend[][] = [];
  const pen = { x: 0, z: -LEAD, heading: 0, arc: -LEAD };

  const walk = (length: number, curvatureAt: (along: number) => number) => {
    const steps = Math.round(length / ARC_STEP);
    for (let step = 0; step < steps; step++) {
      const curvature = curvatureAt((step + 0.5) * ARC_STEP);
      const middle = pen.heading + (curvature * ARC_STEP) / 2;
      const before = pen.z;
      pen.heading += curvature * ARC_STEP;
      pen.x += Math.sin(middle) * ARC_STEP;
      pen.z += Math.cos(middle) * ARC_STEP;
      pen.arc += ARC_STEP;
      const next = table.x.length * Z_STEP - LEAD;
      if (pen.z < next) continue;
      const share = (pen.z - next) / (pen.z - before);
      table.x.push(pen.x - Math.sin(middle) * ARC_STEP * share);
      table.heading.push(pen.heading - curvature * ARC_STEP * share);
      table.curvature.push(curvature);
      table.arc.push(pen.arc - ARC_STEP * share);
    }
  };

  const turn = (degrees: number, radius: number) => {
    const sign = Math.sign(degrees);
    const sweep = (Math.abs(degrees) * Math.PI * radius) / 180;
    const ease = Math.min(18, sweep * 0.7);
    const length = sweep + ease;
    const start = pen.arc;
    walk(length, (along) => (sign / radius) * smoothstep(0, ease, along) * smoothstep(length, length - ease, along));
    return { start: start + ease * 0.4, end: pen.arc - ease * 0.5, middle: start + length / 2, sign, radius };
  };

  walk(LEAD + LEAD_IN, () => 0);
  for (const [degrees, radius, straight] of plan) {
    bends.push(turn(degrees, radius));
    const chicane = chicanePlan.find(([afterBend]) => afterBend === bends.length - 1);
    if (!chicane) {
      walk(straight, () => 0);
      continue;
    }
    const [, run, firstTurn] = chicane;
    const from = pen.arc;
    walk(run, () => 0);
    const entry = turn(firstTurn * CHICANE.degrees, CHICANE.radius);
    walk(CHICANE.gap, () => 0);
    chicanes.push([entry, turn(-firstTurn * CHICANE.degrees, CHICANE.radius)]);
    walk(straight - (pen.arc - from), () => 0);
  }
  walk(FINISH_STRAIGHT, () => 0);
  const finishArc = pen.arc;
  walk(60, () => 0);
  if (Math.abs(pen.heading) > 0.01) turn((-pen.heading * 180) / Math.PI, 90);
  walk(RUN_OFF, () => 0);
  return { table, bends, chicanes, finishArc };
};

const findNearest = (table: { x: number[] }) => {
  const lowX = Math.min(...table.x) - SIDE_ROOM;
  const columns = Math.ceil((Math.max(...table.x) + SIDE_ROOM - lowX) / CELL);
  const rows = Math.ceil((table.x.length * Z_STEP) / CELL);
  const nearest = new Float32Array(columns * rows);
  const xAt = (z: number) => table.x[Math.max(0, Math.min(table.x.length - 1, Math.round((z + LEAD) / Z_STEP)))];

  for (let cell = 0; cell < nearest.length; cell++) nearest[cell] = (Math.floor(cell / columns) + 0.5) * CELL - LEAD;
  const visit = (cell: number, from: number[]) => {
    const x = ((cell % columns) + 0.5) * CELL + lowX;
    const z = (Math.floor(cell / columns) + 0.5) * CELL - LEAD;
    let best = Math.hypot(xAt(nearest[cell]) - x, nearest[cell] - z);
    for (const offset of from) {
      const candidate = nearest[cell + offset];
      if (candidate === undefined) continue;
      const distance = Math.hypot(xAt(candidate) - x, candidate - z);
      if (distance >= best) continue;
      best = distance;
      nearest[cell] = candidate;
    }
  };
  for (let pass = 0; pass < 2; pass++) {
    for (let cell = 0; cell < nearest.length; cell++) visit(cell, [-1, -columns, -columns - 1, -columns + 1]);
    for (let cell = nearest.length - 1; cell >= 0; cell--) visit(cell, [1, columns, columns + 1, columns - 1]);
  }

  return (x: number, z: number) => {
    const column = Math.max(0, Math.min(columns - 1, Math.floor((x - lowX) / CELL)));
    const row = Math.floor((z + LEAD) / CELL);
    return row < 0 || row >= rows ? z : nearest[row * columns + column];
  };
};

export const createRoad = (plan: RoadPlan) => {
  const { widths, relief } = plan;
  const { table, bends, chicanes, finishArc } = traceRoad(plan);
  const jumps = plan.jumps.map(([afterBend, run, height]): Jump => ({
    lip: bends[afterBend].end + run,
    height,
    ramp: 10 + 10 * height,
    landing: 16 + 14 * height,
  }));
  const rails = bends
    .filter(({ sign, radius }) => radius <= (sign === -VALLEY_SIDE ? plan.rails.valley : plan.rails.hillside))
    .map(({ start, end, sign }) => ({ start: start - 8, end: end + 8, side: -sign }));
  const halfWidths = table.arc.map((arc) => widthAt(arc, { bends, chicanes, widths }));
  const turns = [...bends, ...chicanes.flat()];
  const leftBanks = table.arc.map((arc) => bankAt(arc, { turns, side: 1, cornerCut: relief.cornerCut }));
  const rightBanks = table.arc.map((arc) => bankAt(arc, { turns, side: -1, cornerCut: relief.cornerCut }));
  const nearestZ = findNearest(table);
  const last = table.x.length - 2;
  const elevations = table.arc.map(
    (arc) => relief.climb * (15 * noise(arc / 270, 21.5) + 4 * noise(arc / 95, 29.5) + 1.5 * noise(arc / 41, 37.5)) + liftAt(arc, jumps),
  );

  const at = (z: number) => {
    const place = (z + LEAD) / Z_STEP;
    const index = Math.max(0, Math.min(last, Math.floor(place)));
    const t = Math.max(0, Math.min(1, place - index));
    const between = (values: number[]) => values[index] + (values[index + 1] - values[index]) * t;
    const heading = between(table.heading);
    const curvature = between(table.curvature);
    return {
      z,
      x: between(table.x),
      heading,
      curvature,
      cos: Math.cos(heading),
      sin: Math.sin(heading),
      arc: between(table.arc) + (place - index - t) * Z_STEP,
      elevation: between(elevations),
      halfWidth: between(halfWidths),
      leftBank: between(leftBanks),
      rightBank: between(rightBanks),
      camber: Math.max(-0.07, Math.min(0.07, curvature * 2.4)),
    };
  };

  const zAtArc = (arc: number) => {
    let [low, high] = [0, last + 1];
    while (high - low > 1) {
      const middle = (low + high) >> 1;
      if (table.arc[middle] <= arc) low = middle;
      else high = middle;
    }
    const share = (arc - table.arc[low]) / (table.arc[high] - table.arc[low]);
    return (low + share) * Z_STEP - LEAD;
  };

  const locate = (x: number, z: number) => {
    let row = at(nearestZ(x, z));
    for (let step = 0; step < 4; step++) {
      const along = (x - row.x) * row.sin + (z - row.z) * row.cos;
      if (Math.abs(along) < 0.01) break;
      const offset = (x - row.x) * row.cos - (z - row.z) * row.sin;
      const move = (along * row.cos) / Math.max(0.4, 1 - row.curvature * offset);
      row = at(row.z + Math.max(-10, Math.min(10, move)));
    }
    const offset = (x - row.x) * row.cos - (z - row.z) * row.sin;
    return { row, offset, distance: Math.hypot(x - row.x, z - row.z) };
  };

  const heightFrom = (place: ReturnType<typeof locate>, x: number, z: number, bankScale: number) => {
    const { row, offset, distance } = place;
    const spread = distance + ROAD_HALF_WIDTH - row.halfWidth;
    const reach = row.halfWidth + 1.3;
    const hold = 1 - smoothstep(6, 16, distance);
    const base = hold === 1 ? row.elevation : at(z).elevation;
    const surface = base + (row.elevation - base + row.camber * Math.max(-reach, Math.min(reach, offset))) * hold;
    if (spread < 3) return surface;

    const lumps = 0.8 + 0.35 * noise(x / 2.6, z / 2.6) + 0.18 * noise(x / 0.9, z / 0.9);
    const cornerBank = offset > 0 ? row.leftBank : row.rightBank;
    const bank = relief.bank * cornerBank * lumps * smoothstep(3.5, 4.7, spread) * (1 - 0.55 * smoothstep(5.2, 9, spread));
    const drifts = 0.22 * noise(x / 5, z / 5) * smoothstep(5, 9, spread);
    const rolling = relief.rolling * (9 * noise(x / 120, z / 120) + 2.6 * noise(x / 37, z / 37)) * smoothstep(5, 48, spread);
    const hills = relief.hills * Math.max(0, noise(x / 430, z / 430) + 0.15) * smoothstep(60, 330, distance);
    const hillside = relief.hillside * -VALLEY_SIDE * Math.sign(offset) * smoothstep(4, 130, distance);
    if (relief.dunes === 0) return surface + bank * bankScale + drifts + rolling + hills + hillside;

    const warp = 14 * noise(x / 60, z / 60 + 9);
    const ridge = noise((x + warp) / 95, (z - x * 0.35) / 170 + 5);
    const crest = 1 - Math.sqrt(ridge * ridge + 0.05 * smoothstep(40, 150, distance));
    const dunes = relief.dunes * crest ** 4 * smoothstep(9, 85, distance);
    return surface + bank * bankScale + drifts + rolling + hills + dunes;
  };

  const heightAt = (x: number, z: number, bankScale = 1) => heightFrom(locate(x, z), x, z, bankScale);

  const place = (arc: number, offset: number) => {
    const row = at(zAtArc(arc));
    return { row, x: row.x + offset * row.cos, z: row.z - offset * row.sin };
  };

  const isRailed = (arc: number, side: number) => rails.some((rail) => rail.side === side && arc > rail.start && arc < rail.end);

  const isOpenGround = ({ row: { arc }, distance }: ReturnType<typeof locate>) => {
    if (distance > OPEN_GROUND) return false;
    return Math.abs(arc - 10) < 50 || Math.abs(arc - finishArc) < 45 || jumps.some(({ lip }) => arc > lip - 22 && arc < lip + 34) || chicanes.some(([entry, exit]) => arc > entry.start - 15 && arc < exit.end + 10);
  };

  return { at, zAtArc, locate, heightFrom, heightAt, place, isOpenGround, isRailed, bends, jumps, chicanes, rails, finishArc };
};

export type Road = ReturnType<typeof createRoad>;
