import type { Controls } from './physics';
import type { createTouch } from './touch';

export type Direction = 'up' | 'down' | 'left' | 'right';
export type Action = Direction | 'confirm' | 'back' | 'start' | 'pause' | 'leave' | 'restart' | 'recover' | 'camera' | 'ghost' | 'mute';
export type Device = 'keyboard' | 'gamepad' | 'touch';

const DEADZONE = 0.12;
const REPEAT_DELAY = 400;
const REPEAT_INTERVAL = 140;
const SLIDE_RUMBLE_INTERVAL = 100;

const SHARED_KEYS: Record<string, Action> = { KeyP: 'pause', KeyM: 'mute', KeyG: 'ghost', Backspace: 'restart' };
const DRIVE_KEYS: Record<string, Action> = { ...SHARED_KEYS, Escape: 'pause', KeyC: 'camera', KeyR: 'recover' };
const MENU_KEYS: Record<string, Action> = {
  ...SHARED_KEYS,
  ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right',
  KeyW: 'up', KeyS: 'down', KeyA: 'left', KeyD: 'right',
  Enter: 'confirm', NumpadEnter: 'confirm', Space: 'confirm', Escape: 'back', KeyT: 'leave',
};

const DRIVE_BUTTONS: Record<number, Action> = { 2: 'recover', 3: 'camera', 8: 'restart', 9: 'pause' };
const MENU_BUTTONS: Record<number, Action> = { 0: 'confirm', 1: 'back', 9: 'start', 12: 'up', 13: 'down', 14: 'left', 15: 'right' };
const STICK_AS_DPAD = [
  { button: 12, axis: 1, sign: -1 },
  { button: 13, axis: 1, sign: 1 },
  { button: 14, axis: 0, sign: -1 },
  { button: 15, axis: 0, sign: 1 },
];
const FIRST_DIRECTION = 12;

// getGamepads is missing or throws where the page is not allowed to use gamepads.
const readPads = () => {
  try {
    return navigator.getGamepads().filter((pad) => pad !== null).filter((pad) => pad.connected && pad.mapping === 'standard');
  } catch {
    return [];
  }
};

const readPressed = (pad: Gamepad, before: Set<number>) => {
  const pressed = new Set<number>();
  pad.buttons.forEach((button, index) => {
    if (button.pressed) pressed.add(index);
  });
  for (const { button, axis, sign } of STICK_AS_DPAD) {
    const threshold = before.has(button) ? 0.4 : 0.6;
    if ((pad.axes[axis] ?? 0) * sign > threshold) pressed.add(button);
  }
  return pressed;
};

type InputOptions = {
  touch: ReturnType<typeof createTouch>;
  isMenuOpen: () => boolean;
  onAction: (action: Action) => void;
  onDevice: (device: Device) => void;
  onDisconnect: () => void;
};

export const createInput = ({ touch, isMenuOpen, onAction, onDevice, onDisconnect }: InputOptions) => {
  const held = new Set<string>();
  const smooth = { steer: 0, throttle: 0, brake: 0 };
  const latched = new Set<number>();
  const repeat = { button: -1, at: 0 };
  const resting: Device = matchMedia('(pointer: coarse)').matches ? 'touch' : 'keyboard';
  let device: Device = resting;
  let pad: Gamepad | undefined;
  let pressed = new Set<number>();
  let nextSlideRumble = 0;

  const setDevice = (next: Device) => {
    if (next === device) return;
    device = next;
    onDevice(next);
  };

  onDevice(device);

  addEventListener('keydown', (event) => {
    if (event.metaKey || event.ctrlKey || event.altKey) return;
    if (event.target instanceof HTMLAnchorElement && event.code === 'Enter') return;
    const action = (isMenuOpen() ? MENU_KEYS : DRIVE_KEYS)[event.code];
    if (action || event.code.startsWith('Arrow') || event.code === 'Space') event.preventDefault();
    setDevice('keyboard');
    const isDirection = action === 'up' || action === 'down' || action === 'left' || action === 'right';
    if (event.repeat && !isDirection) return;
    if (action !== 'confirm') held.add(event.code);
    if (action) onAction(action);
  });
  addEventListener('keyup', (event) => {
    if (event.code === 'Space') event.preventDefault();
    held.delete(event.code);
  });
  addEventListener('blur', () => held.clear());
  addEventListener('pointerdown', ({ pointerType }) => setDevice(pointerType === 'touch' ? 'touch' : 'keyboard'));

  const choosePad = () => {
    const pads = readPads();
    const current = pads.find(({ index }) => index === pad?.index);
    if (current && readPressed(current, pressed).size > 0) return current;
    return pads.find((candidate) => readPressed(candidate, pressed).size > 0) ?? current ?? pads[0];
  };

  const poll = (now: number) => {
    const before = { pad, pressed };
    pad = choosePad();
    pressed = pad ? readPressed(pad, before.pressed) : new Set();
    for (const button of latched) if (!pressed.has(button)) latched.delete(button);
    if (before.pad && pad?.index !== before.pad.index && device === 'gamepad' && pressed.size === 0) {
      setDevice(resting);
      onDisconnect();
    }

    const isMenu = isMenuOpen();
    if (!isMenu || !pressed.has(repeat.button)) repeat.button = -1;
    if (repeat.button >= 0 && now >= repeat.at) {
      repeat.at = now + REPEAT_INTERVAL;
      onAction(MENU_BUTTONS[repeat.button]);
    }

    for (const button of pressed) {
      if (before.pressed.has(button)) continue;
      setDevice('gamepad');
      const action = (isMenu ? MENU_BUTTONS : DRIVE_BUTTONS)[button];
      if (!action) continue;
      if (isMenu) latched.add(button);
      if (isMenu && button >= FIRST_DIRECTION) Object.assign(repeat, { button, at: now + REPEAT_DELAY });
      onAction(action);
    }
  };

  const read = (delta: number, steerSpeed: number): Controls => {
    const left = held.has('ArrowLeft') || held.has('KeyA');
    const right = held.has('ArrowRight') || held.has('KeyD');
    const wanted = {
      steer: Number(left) - Number(right),
      throttle: Number(held.has('ArrowUp') || held.has('KeyW') || touch.isPressed('throttle')),
      brake: Number(held.has('ArrowDown') || held.has('KeyS') || touch.isPressed('brake')),
    };
    const isReturning = wanted.steer === 0 || Math.sign(wanted.steer) !== Math.sign(smooth.steer);
    const steerRate = delta * (isReturning ? Math.max(11, steerSpeed * 1.4) : steerSpeed);
    smooth.steer += Math.max(-steerRate, Math.min(steerRate, wanted.steer - smooth.steer));
    smooth.throttle += Math.max(-delta * 8, Math.min(delta * 9, wanted.throttle - smooth.throttle));
    smooth.brake += Math.max(-delta * 9, Math.min(delta * 10, wanted.brake - smooth.brake));

    const stick = pad?.axes[0] ?? 0;
    const padSteer = Math.abs(stick) < DEADZONE ? 0 : -Math.sign(stick) * ((Math.abs(stick) - DEADZONE) / (1 - DEADZONE)) ** 1.4;
    const tiltSteer = device === 'touch' ? touch.steer() : 0;
    return {
      steer: Math.max(-1, Math.min(1, smooth.steer + padSteer + tiltSteer)),
      throttle: Math.max(smooth.throttle, pad?.buttons[7]?.value ?? 0),
      brake: Math.max(smooth.brake, pad?.buttons[6]?.value ?? 0),
      handbrake: Math.max(Number(held.has('Space') || touch.isPressed('handbrake')), Number(pressed.has(0) && !latched.has(0))),
    };
  };

  const rumble = ({ jolt, slide }: { jolt: number; slide: number }) => {
    const now = performance.now();
    const isJolt = jolt > 0.15;
    if (device !== 'gamepad' || (!isJolt && (slide < 0.3 || now < nextSlideRumble))) return;
    const duration = isJolt ? 180 : 120;
    nextSlideRumble = now + (isJolt ? duration : SLIDE_RUMBLE_INTERVAL);
    const strength = { strongMagnitude: Math.min(1, jolt), weakMagnitude: Math.min(1, Math.max(jolt * 0.6, slide * 0.35)) };
    pad?.vibrationActuator?.playEffect('dual-rumble', { duration, ...strength }).catch(() => undefined);
  };

  return { poll, read, rumble };
};
