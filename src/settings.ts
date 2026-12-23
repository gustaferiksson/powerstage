import { readStored, writeStored } from './storage';

export const GRAPHICS = ['auto', 'low', 'medium', 'high'] as const;
type Graphics = (typeof GRAPHICS)[number];

const options = new URLSearchParams(location.search);
const isDevelopment = ['localhost', '127.0.0.1'].includes(location.hostname) || location.protocol === 'file:' || options.has('debug') || options.has('autopilot');

const defaultSound = isDevelopment ? 'off' : 'on';

export const settings: { hasGhost: boolean; graphics: Graphics; hasSound: boolean } = {
  hasGhost: readStored('powerstage.ghost') !== 'off',
  graphics: GRAPHICS.find((level) => level === readStored('powerstage.graphics')) ?? 'auto',
  hasSound: (readStored('powerstage.sound') ?? defaultSound) !== 'off',
};

export const saveSetting = (id: 'ghost' | 'graphics' | 'sound') => {
  if (id === 'graphics') return writeStored('powerstage.graphics', settings.graphics);
  const isOn = id === 'ghost' ? settings.hasGhost : settings.hasSound;
  return writeStored(`powerstage.${id}`, isOn ? 'on' : 'off');
};
