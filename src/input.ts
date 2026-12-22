import type { Controls } from './physics';

const DEADZONE = 0.12;

export const createInput = (onAction: (key: string) => void) => {
  const held = new Set<string>();
  const smooth = { steer: 0, throttle: 0, brake: 0 };

  addEventListener('keydown', (event) => {
    if (event.metaKey || event.ctrlKey || event.altKey) return;
    if (event.code.startsWith('Arrow') || event.code === 'Space') event.preventDefault();
    if (!event.repeat) onAction(event.code);
    held.add(event.code);
  });
  addEventListener('keyup', (event) => held.delete(event.code));
  addEventListener('blur', () => held.clear());

  const read = (delta: number, steerSpeed: number): Controls => {
    const left = held.has('ArrowLeft') || held.has('KeyA');
    const right = held.has('ArrowRight') || held.has('KeyD');
    const wanted = {
      steer: Number(left) - Number(right),
      throttle: Number(held.has('ArrowUp') || held.has('KeyW')),
      brake: Number(held.has('ArrowDown') || held.has('KeyS')),
    };
    const isReturning = wanted.steer === 0 || Math.sign(wanted.steer) !== Math.sign(smooth.steer);
    const steerRate = delta * (isReturning ? Math.max(11, steerSpeed * 1.4) : steerSpeed);
    smooth.steer += Math.max(-steerRate, Math.min(steerRate, wanted.steer - smooth.steer));
    smooth.throttle += Math.max(-delta * 8, Math.min(delta * 9, wanted.throttle - smooth.throttle));
    smooth.brake += Math.max(-delta * 9, Math.min(delta * 10, wanted.brake - smooth.brake));

    const pad = navigator.getGamepads().find((candidate) => candidate?.connected && candidate.mapping === 'standard');
    const stick = pad?.axes[0] ?? 0;
    const padSteer = Math.abs(stick) < DEADZONE ? 0 : -Math.sign(stick) * ((Math.abs(stick) - DEADZONE) / (1 - DEADZONE)) ** 1.4;
    return {
      steer: Math.max(-1, Math.min(1, smooth.steer + padSteer)),
      throttle: Math.max(smooth.throttle, pad?.buttons[7]?.value ?? 0),
      brake: Math.max(smooth.brake, pad?.buttons[6]?.value ?? 0),
      handbrake: Math.max(Number(held.has('Space')), Number(pad?.buttons[0]?.pressed ?? false)),
    };
  };

  return { read };
};
