import './hud.css';
import type { Device, Direction } from './input';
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
  steer: number;
  notes: { note: PaceNote; metres: number }[];
  isOffRoad: boolean;
};

export type HudMode = 'loading' | 'title' | 'driving' | 'paused' | 'finished';

const RPM_SEGMENTS = 30;
const NOTE_SLOTS = 3;
const SPLIT_MS = 4000;
const MESSAGE_MS = 1800;
const BEND_DEGREES: Record<number, number> = { 1: 160, 2: 135, 3: 105, 4: 75, 5: 50, 6: 28 };
const GO_MS = 1000;
const FINISH_GUARD_MS = 800;
const SETTINGS = [{ id: 'length', name: 'Length' }, { id: 'ghost', name: 'Ghost car' }, { id: 'graphics', name: 'Graphics' }, { id: 'sound', name: 'Sound' }, { id: 'camera', name: 'Camera' }] as const;
export type SettingId = (typeof SETTINGS)[number]['id'];

const LEGENDS = {
  drive: {
    keyboard: [['WASD / Arrows', 'Drive'], ['Space', 'Handbrake'], ['C', 'Camera'], ['R', 'Back to road'], ['Backspace', 'Restart'], ['G', 'Ghost'], ['M', 'Mute'], ['P', 'Pause']],
    gamepad: [['LS', 'Steer'], ['RT', 'Throttle'], ['LT', 'Brake'], ['A', 'Handbrake'], ['Y', 'Camera'], ['X', 'Back to road'], ['View', 'Restart'], ['Menu', 'Pause']],
    touch: [['Tilt', 'Steer']],
  },
  paused: {
    keyboard: [['Arrows', 'Move'], ['Enter', 'Select'], ['Esc', 'Resume']],
    gamepad: [['A', 'Select'], ['B', 'Resume']],
  },
  finished: {
    keyboard: [['Enter', 'Select'], ['Esc', 'Change stage']],
    gamepad: [['A', 'Select'], ['B', 'Change stage']],
  },
};

const writeLegend = (legend: (typeof LEGENDS)[keyof typeof LEGENDS]) =>
  Object.entries(legend)
    .map(([device, hints]) => {
      const items = hints.map(([key, action]) => `<div><dt><kbd>${key}</kbd></dt><dd>${action}</dd></div>`);
      return `<dl class="hud-legend" data-device="${device}">${items.join('')}</dl>`;
    })
    .join('');

const writeSettings = (settings: readonly (typeof SETTINGS)[number][]) => `<div class="hud-settings">${settings
  .map(({ id, name }) => `<button type="button" class="hud-setting" data-setting="${id}"><span>${name}</span><b></b></button>`)
  .join('')}</div>`;

const TEMPLATE = `
  <div class="hud-cut" data-ref="cut"></div>
  <div class="hud-drive">
    <div class="hud-stage hud-panel">
      <div class="hud-cell is-distance"><span class="hud-label">Distance</span><span class="hud-figure"><b data-ref="distance"></b><small>km</small></span></div>
      <div class="hud-cell"><span class="hud-label">Stage time</span><span class="hud-figure"><b data-ref="time"></b></span></div>
      <div class="hud-cell" data-ref="gap" hidden><span class="hud-label">Ghost</span><span class="hud-figure"><b data-ref="gapTime"></b></span></div>
      <div class="hud-offroad" data-ref="offroad">Off road</div>
    </div>
    <div class="hud-top">
      <div class="hud-notes" data-ref="notes">${Array.from(
        { length: NOTE_SLOTS },
        () => '<div class="hud-note hud-panel" hidden><div class="hud-icon"></div><b class="hud-severity"></b><span class="hud-long">Long</span><span class="hud-metres"></span></div>',
      ).join('')}</div>
      <div class="hud-count hud-panel" data-ref="count" role="status"></div>
      <div class="hud-split hud-panel" data-ref="split"><span class="hud-label" data-ref="splitName"></span><b data-ref="splitTime"></b><span class="hud-delta" data-ref="splitDelta"></span></div>
      <div class="hud-message" data-ref="message" role="status"></div>
    </div>
    <div class="hud-tilt"><i data-ref="tilt"></i></div>
    <button type="button" class="hud-pause" data-ref="pause" aria-label="Pause"><svg viewBox="0 0 24 24"><path d="M8 5v14M16 5v14"/></svg></button>
    <div class="hud-pads is-left">
      <div class="hud-pad is-handbrake" data-ref="handbrakePad"><svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/><path d="M10 16V8h3a2.4 2.4 0 0 1 0 4.8h-3"/></svg>Handbrake</div>
      <div class="hud-pad is-brake" data-ref="brakePad"><svg viewBox="0 0 24 24"><rect x="5" y="5" width="14" height="14" rx="2"/></svg>Brake</div>
    </div>
    <div class="hud-pads is-right">
      <div class="hud-pad" data-ref="throttlePad"><svg viewBox="0 0 24 24"><path d="M6 14l6-6 6 6M6 20l6-6 6 6"/></svg>Gas</div>
    </div>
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
  <div class="hud-title" data-screen="title">
    <h1>POWERSTAGE</h1>
    <p>Toyota GR Yaris Rally1. Pick a stage.</p>
    <div class="hud-stages" data-ref="stages"></div>
    <button type="button" class="hud-button is-main" data-ref="start">Start</button>
    ${writeSettings(SETTINGS.filter(({ id }) => id !== 'camera'))}
    ${writeLegend(LEGENDS.drive)}
    <small class="hud-credit">Car measured from a model by <a href="https://sketchfab.com/heynic">vecarz</a>, <a href="https://creativecommons.org/licenses/by/4.0/">CC BY 4.0</a></small>
  </div>
  <div class="hud-paused hud-panel" data-screen="paused">
    <h2>Paused</h2>
    <button type="button" class="hud-button is-main" data-ref="resume">Resume</button>
    <button type="button" class="hud-button is-touch" data-ref="recover">Back to road</button>
    <button type="button" class="hud-button" data-ref="restart">Restart stage</button>
    <button type="button" class="hud-button" data-ref="quit">Leave stage</button>
    ${writeSettings(SETTINGS.filter(({ id }) => id !== 'length'))}
    ${writeLegend(LEGENDS.paused)}
  </div>
  <div class="hud-finish" data-screen="finished">
    <span class="hud-label" data-ref="finishName"></span>
    <div class="hud-result"><b data-ref="finishTime"></b><span class="hud-delta" data-ref="finishDelta"></span></div>
    <p data-ref="finishBest"></p>
    <div class="hud-actions">
      <button type="button" class="hud-button is-main" data-ref="again">Run again</button>
      <button type="button" class="hud-button" data-ref="leave">Change stage</button>
    </div>
    ${writeLegend(LEGENDS.finished)}
  </div>
  <div class="hud-loading">
    <div class="hud-loading-name">POWERSTAGE</div>
    <div class="hud-progress" data-ref="progress" role="progressbar" aria-label="Loading" aria-valuemin="0" aria-valuemax="100"><i></i></div>
    <span class="hud-label">Preparing stage</span>
  </div>
  <div class="hud-turn"><svg viewBox="0 0 24 24"><rect x="2" y="7" width="20" height="11" rx="2"/><path d="M8 3h8M14 1l2 2-2 2"/></svg>Turn your phone sideways</div>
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

  if (kind === 'jump') {
    return '<svg viewBox="0 0 100 100" aria-label="jump"><path class="hud-head" d="M4 90 V80 L44 58 V90 Z"/><path class="hud-stroke" d="M28 46 C42 20 62 16 78 38"/><path class="hud-head" d="M92 58 L64 46 L86 28 Z"/></svg>';
  }

  if (kind === 'chicane-left' || kind === 'chicane-right') {
    const mirror = kind === 'chicane-right' ? 'transform="matrix(-1 0 0 1 100 0)"' : '';
    return `<svg viewBox="0 0 100 100" aria-label="chicane"><g ${mirror}><path class="hud-stroke" d="M72 94 V78 C72 54 28 62 28 38 V32"/><path class="hud-head" d="M28 4 L46 32 H10 Z"/></g></svg>`;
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

type StageCard = { id: StageId; name: string };

const showDelta = (element: HTMLElement, delta: number | null) => {
  element.dataset.trend = 'none';
  element.textContent = 'First run';
  if (delta === null) return;
  element.dataset.trend = delta > 0 ? 'slower' : 'faster';
  element.textContent = `${delta > 0 ? '+' : '−'}${Math.abs(delta).toFixed(2)}`;
};

type HudOptions = {
  stages: StageCard[];
  onStart: () => void;
  onResume: () => void;
  onPause: () => void;
  onRecover: () => void;
  onLeave: () => void;
  onSelect: (id: StageId) => void;
  onSetting: (id: SettingId) => void;
};

export const createHud = (options: HudOptions) => {
  const root = document.createElement('div');
  root.className = 'hud';
  root.dataset.mode = 'loading';
  root.dataset.device = 'keyboard';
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
    gap: find('[data-ref="gap"]'),
    gapTime: find('[data-ref="gapTime"]'),
    count: find('[data-ref="count"]'),
    cut: find('[data-ref="cut"]'),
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
    resume: find('[data-ref="resume"]'),
    restart: find('[data-ref="restart"]'),
    quit: find('[data-ref="quit"]'),
    pause: find('[data-ref="pause"]'),
    recover: find('[data-ref="recover"]'),
    tilt: find('[data-ref="tilt"]'),
  };
  const pads = { throttle: find('[data-ref="throttlePad"]'), brake: find('[data-ref="brakePad"]'), handbrake: find('[data-ref="handbrakePad"]') };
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

  const timers = { split: 0, message: 0, count: 0 };
  const flash = (element: HTMLElement, key: keyof typeof timers, duration: number) => {
    clearTimeout(timers[key]);
    element.classList.add('is-shown');
    timers[key] = window.setTimeout(() => element.classList.remove('is-shown'), duration);
  };

  const cards = options.stages.map(({ id, name }) => {
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'hud-card';
    button.dataset.stage = id;
    button.innerHTML = `<b>${name}</b><span class="hud-length"></span><span class="hud-best"></span>`;
    button.addEventListener('click', () => options.onSelect(id));
    elements.stages.append(button);
    return { id, button, length: find('.hud-length', button), best: find('.hud-best', button) };
  });
  for (const button of [elements.start, elements.again, elements.restart]) button.addEventListener('click', options.onStart);
  for (const button of [elements.leave, elements.quit]) button.addEventListener('click', options.onLeave);
  elements.resume.addEventListener('click', options.onResume);
  elements.pause.addEventListener('click', options.onPause);
  elements.recover.addEventListener('click', options.onRecover);
  const settings = SETTINGS.flatMap(({ id }) =>
    [...root.querySelectorAll<HTMLElement>(`[data-setting="${id}"]`)].map((button) => ({ id, button, value: find('b', button) })),
  );
  for (const { id, button } of settings) button.addEventListener('click', () => options.onSetting(id));

  let selected: HTMLElement | null = null;
  let modeSince = 0;
  const select = (button: HTMLElement | null) => {
    if (button === selected) return;
    selected?.classList.remove('is-selected');
    selected?.blur();
    selected = button;
    button?.classList.add('is-selected');
    button?.focus({ preventScroll: true });
  };
  root.addEventListener('focusin', ({ target }) => {
    if (target instanceof HTMLButtonElement) select(target);
  });

  const setMode = (mode: HudMode) => {
    root.dataset.mode = mode;
    modeSince = performance.now();
    select(root.querySelector<HTMLElement>(`[data-screen="${mode}"] .is-main`));
  };

  const setDevice = (device: Device) => {
    root.dataset.device = device;
  };

  const move = (direction: Direction) => {
    if (!selected) return;
    const isVertical = direction === 'up' || direction === 'down';
    const sign = direction === 'up' || direction === 'left' ? -1 : 1;
    const from = selected.getBoundingClientRect();
    const neighbours = [...root.querySelectorAll<HTMLElement>(`[data-screen="${root.dataset.mode}"] button`)]
      .filter((button) => button.checkVisibility())
      .map((button) => {
        const box = button.getBoundingClientRect();
        const right = (box.left + box.right - from.left - from.right) / 2;
        const down = (box.top + box.bottom - from.top - from.bottom) / 2;
        if (isVertical) return { button, ahead: down * sign, aside: Math.abs(right) };
        return { button, ahead: right * sign, aside: Math.abs(down) };
      })
      .filter(({ ahead, aside }) => ahead > 4 && (isVertical || aside < from.height / 2))
      .sort((a, b) => a.ahead * 10 + a.aside - (b.ahead * 10 + b.aside));
    if (neighbours.length > 0) return select(neighbours[0].button);

    if (selected !== elements.start || isVertical) return;
    const current = cards.findIndex(({ button }) => button.getAttribute('aria-pressed') === 'true');
    options.onSelect(cards[(current + sign + cards.length) % cards.length].id);
  };

  const confirm = () => {
    const isTooSoon = root.dataset.mode === 'finished' && performance.now() - modeSince < FINISH_GUARD_MS;
    if (isTooSoon) return;
    if (selected?.getAttribute('aria-pressed') === 'true') return options.onStart();
    selected?.click();
  };

  const showSettings = (values: Record<SettingId, string>) => {
    for (const { id, value } of settings) value.textContent = values[id];
  };

  const showStages = ({ selected, courses }: { selected: StageId; courses: { id: StageId; kilometres: number; best: number | undefined }[] }) => {
    for (const { id, button, length, best } of cards) {
      const course = courses.find((candidate) => candidate.id === id);
      if (!course) continue;
      button.setAttribute('aria-pressed', String(id === selected));
      length.textContent = `${course.kilometres.toFixed(1)} km`;
      best.textContent = course.best === undefined ? 'No time yet' : `Best ${formatTime(course.best)}`;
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

    write(elements.tilt, (-frame.steer).toFixed(2), (next) => {
      elements.tilt.style.transform = `scaleX(${next})`;
    });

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
        const isWord = note.severity === 0;
        slot.severity.textContent = isWord ? note.kind.split('-')[0] : String(note.severity);
        slot.severity.classList.toggle('is-word', isWord);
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

  const showGap = (gap: number | null) => {
    elements.gap.hidden = gap === null;
    if (gap === null) return;
    const tenths = Math.round(gap * 10);
    const sign = ['−', '', '+'][Math.sign(tenths) + 1];
    write(elements.gapTime, `${sign}${(Math.abs(tenths) / 10).toFixed(1)}`);
    elements.gapTime.dataset.trend = ['faster', 'none', 'slower'][Math.sign(tenths) + 1];
  };

  const showCount = (secondsLeft: number) => {
    elements.count.textContent = secondsLeft === 0 ? 'Go' : String(secondsLeft);
    if (secondsLeft === 0) return flash(elements.count, 'count', GO_MS);
    clearTimeout(timers.count);
    elements.count.classList.add('is-shown');
  };

  const reset = () => {
    elements.split.classList.remove('is-shown');
    elements.message.classList.remove('is-shown');
    elements.count.classList.remove('is-shown');
    elements.cut.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 450, easing: 'ease-in' });
  };

  const showMessage = (text: string) => {
    elements.message.textContent = text;
    flash(elements.message, 'message', MESSAGE_MS);
  };

  return { pads, setMode, setDevice, move, confirm, showStages, showSettings, showFinish, setProgress, update, showSplit, showGap, showCount, reset, showMessage };
};
