export type Pedal = 'throttle' | 'brake' | 'handbrake';

const REACH = 18;
const TILT_DEADZONE = 1.5;
const TILT_LOCK = 28;
const TILT_CURVE = 1.25;

const readTilt = ({ beta, gamma }: DeviceOrientationEvent) => {
  if (beta === null || gamma === null) return null;
  const pitch = (beta * Math.PI) / 180;
  const roll = (gamma * Math.PI) / 180;
  const turned = (screen.orientation.angle * Math.PI) / 180;
  const rightEdgeRise = -Math.cos(pitch) * Math.sin(roll) * Math.cos(turned) - Math.sin(pitch) * Math.sin(turned);
  return (Math.asin(Math.max(-1, Math.min(1, rightEdgeRise))) * 180) / Math.PI;
};

export const createTouch = (pedals: Record<Pedal, HTMLElement>) => {
  const fingers = new Map<number, PointerEvent>();
  const pressed = new Set<string>();
  const tilt = { steer: 0, hasSignal: false };

  const refresh = () => {
    for (const [pedal, element] of Object.entries(pedals)) {
      const { left, right, top, bottom } = element.getBoundingClientRect();
      const isPressed = [...fingers.values()].some(({ clientX: x, clientY: y }) => x > left - REACH && x < right + REACH && y > top - REACH && y < bottom + REACH);
      element.classList.toggle('is-pressed', isPressed);
      if (isPressed) pressed.add(pedal);
      else pressed.delete(pedal);
    }
  };

  const track = (event: PointerEvent) => {
    if (event.pointerType !== 'touch' || (event.type === 'pointermove' && !fingers.has(event.pointerId))) return;
    fingers.set(event.pointerId, event);
    refresh();
  };
  const release = ({ pointerId }: PointerEvent) => {
    if (fingers.delete(pointerId)) refresh();
  };

  addEventListener('pointerdown', track);
  addEventListener('pointermove', track);
  addEventListener('pointerup', release);
  addEventListener('pointercancel', release);
  // iOS opens its text magnifier on a long press unless touchstart is cancelled.
  addEventListener('touchstart', (event) => {
    if (event.target instanceof Element && event.target.closest('button, a')) return;
    event.preventDefault();
  }, { passive: false });
  addEventListener('contextmenu', (event) => {
    if (fingers.size > 0) event.preventDefault();
  });
  addEventListener('blur', () => {
    fingers.clear();
    refresh();
  });
  addEventListener('deviceorientation', (event) => {
    const degrees = readTilt(event);
    if (degrees === null) return;
    const amount = Math.max(0, Math.min(1, (Math.abs(degrees) - TILT_DEADZONE) / (TILT_LOCK - TILT_DEADZONE)));
    Object.assign(tilt, { hasSignal: true, steer: Math.sign(degrees) * amount ** TILT_CURVE });
  });

  // iOS only hands out motion data after a prompt opened from a tap.
  const allowTilt = async () => {
    if (!('DeviceOrientationEvent' in window) || !('requestPermission' in DeviceOrientationEvent)) return;
    const { requestPermission } = DeviceOrientationEvent;
    if (typeof requestPermission !== 'function') return;
    try {
      await requestPermission.call(DeviceOrientationEvent);
    } catch {
      return;
    }
  };

  return { allowTilt, isPressed: (pedal: Pedal) => pressed.has(pedal), steer: () => tilt.steer, hasTilt: () => tilt.hasSignal };
};
