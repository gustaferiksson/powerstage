import './hud.css';
import type { PaceNote } from './pacenotes';
import type { StageId } from './stages';

export type HudFrame = {
  speedKmh: number;
  gear: number;
  rpm: number;
  maxRpm: number;
  distance: number;
  stageTime: number;
  throttle: number;
  brake: number;
  notes: { note: PaceNote; metres: number }[];
  isOffRoad: boolean;
};

export type HudMode = 'loading' | 'title' | 'driving' | 'paused' | 'finished';

const RPM_SEGMENTS = 30;
const NOTE_SLOTS = 3;
const SPLIT_MS = 4000;
const MESSAGE_MS = 1800;
const BEND_DEGREES: Record<number, number> = { 1: 160, 2: 135, 3: 105, 4: 75, 5: 50, 6: 28 };
const LEGEND = [
  ['WASD / Arrows', 'Drive'],
  ['Space', 'Handbrake'],
  ['C', 'Camera'],
  ['R', 'Back to road'],
  ['M', 'Mute'],
  ['P', 'Pause'],
];

const TEMPLATE = `
  <div class="hud-drive">
    <div class="hud-stage hud-panel">
      <div class="hud-cell"><span class="hud-label">Distance</span><span class="hud-figure"><b data-ref="distance"></b><small>km</small></span></div>
      <div class="hud-cell"><span class="hud-label">Stage time</span><span class="hud-figure"><b data-ref="time"></b></span></div>
      <div class="hud-offroad" data-ref="offroad">Off road</div>
    </div>
    <div class="hud-top">
      <div class="hud-notes" data-ref="notes">${Array.from(
        { length: NOTE_SLOTS },
        () => '<div class="hud-note hud-panel" hidden><div class="hud-icon"></div><b class="hud-severity"></b><span class="hud-long">Long</span><span class="hud-metres"></span></div>',
      ).join('')}</div>
      <div class="hud-split hud-panel" data-ref="split"><span class="hud-label" data-ref="splitName"></span><b data-ref="splitTime"></b><span class="hud-delta" data-ref="splitDelta"></span></div>
    </div>
    <div class="hud-message" data-ref="message" role="status"></div>
    <div class="hud-dash hud-panel">
      <div class="hud-rpm" data-ref="rpm">${'<i></i>'.repeat(RPM_SEGMENTS)}</div>
      <div class="hud-readout">
        <div class="hud-gear"><span class="hud-label">Gear</span><b data-ref="gear"></b></div>
        <div class="hud-speed"><b data-ref="speed"></b><span class="hud-label">km/h</span></div>
        <div class="hud-pedals">
          <div class="hud-pedal is-brake"><i data-ref="brake"></i></div>
          <div class="hud-pedal"><i data-ref="throttle"></i></div>
        </div>
      </div>
    </div>
  </div>
  <div class="hud-title">
    <h1>POWERSTAGE</h1>
    <p>Toyota GR Yaris Rally1. Pick a stage.</p>
    <div class="hud-stages" data-ref="stages"></div>
    <button type="button" class="hud-button is-main" data-ref="start">Start<kbd>Enter</kbd></button>
    <dl class="hud-legend">${LEGEND.map(([key, action]) => `<div><dt>${key}</dt><dd>${action}</dd></div>`).join('')}<div><dd>Gamepad supported</dd></div></dl>
    <small class="hud-credit">Car measured from a model by <a href="https://sketchfab.com/heynic">vecarz</a>, <a href="https://creativecommons.org/licenses/by/4.0/">CC BY 4.0</a></small>
  </div>
  <div class="hud-paused hud-panel"><b>Paused</b><span>P to resume, T to leave the stage</span></div>
  <div class="hud-finish">
    <span class="hud-label" data-ref="finishName"></span>
    <div class="hud-result"><b data-ref="finishTime"></b><span class="hud-delta" data-ref="finishDelta"></span></div>
    <p data-ref="finishBest"></p>
    <div class="hud-actions">
      <button type="button" class="hud-button is-main" data-ref="again">Run again<kbd>Enter</kbd></button>
      <button type="button" class="hud-button" data-ref="leave">Change stage<kbd>T</kbd></button>
    </div>
  </div>
  <div class="hud-loading">
    <div class="hud-loading-name">POWERSTAGE</div>
    <div class="hud-progress" data-ref="progress" role="progressbar" aria-label="Loading" aria-valuemin="0" aria-valuemax="100"><i></i></div>
    <span class="hud-label">Preparing stage</span>
  </div>
`;

const formatTime = (seconds: number) => {
  const tenths = Math.floor(seconds * 10);
  const minutes = Math.floor(tenths / 600);
  return `${minutes}:${((tenths % 600) / 10).toFixed(1).padStart(4, '0')}`;
};

const noteIcon = ({ kind, severity }: PaceNote) => {
  if (kind === 'crest') {
    return '<svg viewBox="0 0 100 100" aria-label="crest"><path class="hud-stroke" d="M8 72 C28 72 32 34 50 34 S72 72 92 72"/><path class="hud-head" d="M50 10 L64 25 H36 Z"/></svg>';
  }

  const angle = ((BEND_DEGREES[Math.round(severity)] ?? 75) * Math.PI) / 180;
  const radius = 10 + severity * 3;
  const stem = 34;
  const sin = Math.sin(angle);
  const cos = Math.cos(angle);
  const arcX = radius * (1 - cos);
  const arcY = -stem - radius * sin;
  const endX = arcX + sin * 16;
  const endY = arcY - cos * 16;
  const tipX = endX + sin * 18;
  const tipY = endY - cos * 18;
  const head = `M${tipX} ${tipY} L${endX + cos * 13} ${endY + sin * 13} L${endX - cos * 13} ${endY - sin * 13} Z`;

  const xs = [-7, tipX, endX + cos * 13, endX - cos * 13, arcX];
  const ys = [0, tipY, endY + sin * 13, endY - sin * 13, arcY - 7];
  const size = Math.max(Math.max(...xs) - Math.min(...xs), Math.max(...ys) - Math.min(...ys)) + 6;
  const viewX = (Math.max(...xs) + Math.min(...xs) - size) / 2;
  const viewY = (Math.max(...ys) + Math.min(...ys) - size) / 2;
  const mirror = kind === 'left' ? ' class="is-mirrored"' : '';

  return `<svg${mirror} viewBox="${viewX} ${viewY} ${size} ${size}" aria-label="${kind}"><path class="hud-stroke" d="M0 0 V${-stem} A${radius} ${radius} 0 0 1 ${arcX} ${arcY} L${endX} ${endY}"/><path class="hud-head" d="${head}"/></svg>`;
};

type StageCard = { id: StageId; name: string; kilometres: number };

const showDelta = (element: HTMLElement, delta: number | null) => {
  element.dataset.trend = 'none';
  element.textContent = 'First run';
  if (delta === null) return;
  element.dataset.trend = delta > 0 ? 'slower' : 'faster';
  element.textContent = `${delta > 0 ? '+' : '−'}${Math.abs(delta).toFixed(2)}`;
};

export const createHud = (options: { stages: StageCard[]; onStart: () => void; onSelect: (id: StageId) => void; onLeave: () => void }) => {
  const root = document.createElement('div');
  root.className = 'hud';
  root.dataset.mode = 'loading';
  root.innerHTML = TEMPLATE;
  document.body.append(root);

  const find = (selector: string, parent: HTMLElement = root) => {
    const element = parent.querySelector<HTMLElement>(selector);
    if (!element) throw new Error(`Missing HUD element: ${selector}`);
    return element;
  };

  const elements = {
    distance: find('[data-ref="distance"]'),
    time: find('[data-ref="time"]'),
    offroad: find('[data-ref="offroad"]'),
    speed: find('[data-ref="speed"]'),
    gear: find('[data-ref="gear"]'),
    throttle: find('[data-ref="throttle"]'),
    brake: find('[data-ref="brake"]'),
    rpm: find('[data-ref="rpm"]'),
    split: find('[data-ref="split"]'),
    splitName: find('[data-ref="splitName"]'),
    splitTime: find('[data-ref="splitTime"]'),
    splitDelta: find('[data-ref="splitDelta"]'),
    message: find('[data-ref="message"]'),
    progress: find('[data-ref="progress"]'),
    start: find('[data-ref="start"]'),
    stages: find('[data-ref="stages"]'),
    finishName: find('[data-ref="finishName"]'),
    finishTime: find('[data-ref="finishTime"]'),
    finishDelta: find('[data-ref="finishDelta"]'),
    finishBest: find('[data-ref="finishBest"]'),
    again: find('[data-ref="again"]'),
    leave: find('[data-ref="leave"]'),
  };
  const segments = [...elements.rpm.children];
  const slots = [...root.querySelectorAll<HTMLElement>('.hud-note')].map((element) => ({
    element,
    icon: find('.hud-icon', element),
    severity: find('.hud-severity', element),
    long: find('.hud-long', element),
    metres: find('.hud-metres', element),
  }));

  const written = new Map<HTMLElement, string>();
  const write = (element: HTMLElement, value: string, apply?: (next: string) => void) => {
    if (written.get(element) === value) return;
    written.set(element, value);
    if (apply) return apply(value);
    element.textContent = value;
  };

  const timers = { split: 0, message: 0 };
  const flash = (element: HTMLElement, key: keyof typeof timers, duration: number) => {
    clearTimeout(timers[key]);
    element.classList.add('is-shown');
    timers[key] = window.setTimeout(() => element.classList.remove('is-shown'), duration);
  };

  const cards = options.stages.map(({ id, name, kilometres }) => {
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'hud-card';
    button.dataset.stage = id;
    button.innerHTML = `<b>${name}</b><span>${kilometres.toFixed(1)} km</span><span class="hud-best"></span>`;
    button.addEventListener('click', () => options.onSelect(id));
    elements.stages.append(button);
    return { id, button, best: find('.hud-best', button) };
  });
  elements.start.addEventListener('click', options.onStart);
  elements.again.addEventListener('click', options.onStart);
  elements.leave.addEventListener('click', options.onLeave);
  const buttons = [...root.querySelectorAll('button')];
  for (const button of buttons) {
    button.addEventListener('keydown', (event) => {
      if (event.code === 'Enter' || event.code === 'Space') event.stopPropagation();
    });
  }

  const setMode = (mode: HudMode) => {
    root.dataset.mode = mode;
    for (const button of buttons) button.blur();
  };

  const showStages = ({ selected, bests }: { selected: StageId; bests: Record<StageId, number | undefined> }) => {
    for (const { id, button, best } of cards) {
      const seconds = bests[id];
      button.setAttribute('aria-pressed', String(id === selected));
      best.textContent = seconds === undefined ? 'No time yet' : `Best ${formatTime(seconds)}`;
    }
  };

  const showFinish = ({ name, seconds, best }: { name: string; seconds: number; best: number | undefined }) => {
    elements.finishName.textContent = `${name} finished`;
    elements.finishTime.textContent = formatTime(seconds);
    elements.finishBest.textContent = best === undefined || seconds < best ? 'New best time' : `Best time ${formatTime(best)}`;
    showDelta(elements.finishDelta, best === undefined ? null : seconds - best);
  };

  const setProgress = (fraction: number) => {
    const percent = Math.round(Math.min(Math.max(fraction, 0), 1) * 100);
    write(elements.progress, String(percent), (next) => {
      elements.progress.style.setProperty('--fill', String(percent / 100));
      elements.progress.setAttribute('aria-valuenow', next);
    });
  };

  const update = (frame: HudFrame) => {
    write(elements.distance, (frame.distance / 1000).toFixed(2));
    write(elements.time, formatTime(frame.stageTime));
    write(elements.speed, String(Math.round(Math.abs(frame.speedKmh))));
    write(elements.gear, frame.gear < 0 ? 'R' : frame.gear === 0 ? 'N' : String(frame.gear));
    write(elements.offroad, String(frame.isOffRoad), () => elements.offroad.classList.toggle('is-shown', frame.isOffRoad));

    for (const pedal of ['throttle', 'brake'] as const) {
      write(elements[pedal], Math.min(Math.max(frame[pedal], 0), 1).toFixed(2), (next) => {
        elements[pedal].style.transform = `scaleY(${next})`;
      });
    }

    const lit = Math.round(Math.min(Math.max(frame.rpm / frame.maxRpm, 0), 1) * RPM_SEGMENTS);
    write(elements.rpm, String(lit), () => {
      segments.forEach((segment, index) => segment.classList.toggle('is-lit', index < lit));
      elements.rpm.classList.toggle('is-limit', lit >= RPM_SEGMENTS - 2);
    });

    slots.forEach((slot, index) => {
      const entry = frame.notes[index];
      write(slot.element, entry ? String(entry.note.id) : '', () => {
        slot.element.hidden = !entry;
        if (!entry) return;
        const { note } = entry;
        slot.icon.innerHTML = noteIcon(note);
        slot.severity.textContent = note.kind === 'crest' ? 'Crest' : String(note.severity);
        slot.severity.classList.toggle('is-word', note.kind === 'crest');
        slot.long.hidden = !note.isLong;
        slot.element.dataset.severity = String(note.severity);
      });
      if (!entry) return;
      write(slot.metres, `${Math.max(Math.round(entry.metres / 10) * 10, 0)} m`);
    });
  };

  const showSplit = (split: { kilometre: number; seconds: number; best: number | undefined }) => {
    elements.splitName.textContent = `Kilometre ${split.kilometre}`;
    elements.splitTime.textContent = formatTime(split.seconds);
    showDelta(elements.splitDelta, split.best === undefined ? null : split.seconds - split.best);
    flash(elements.split, 'split', SPLIT_MS);
  };

  const showMessage = (text: string) => {
    elements.message.textContent = text;
    flash(elements.message, 'message', MESSAGE_MS);
  };

  return { setMode, showStages, showFinish, setProgress, update, showSplit, showMessage };
};
