import { NoToneMapping, PCFShadowMap, Scene, Vector3, WebGLRenderer } from 'three';
import { createAudio } from './audio';
import { createCarRig } from './car-rig';
import { CAMERA_VIEWS, type CameraView, createChaseCamera } from './chase-camera';
import { driveAlongRoad } from './driver';
import { createHud } from './hud';
import { createInput } from './input';
import { createPaceNotes } from './pacenotes';
import { createVehicle } from './physics';
import { createPost } from './post';
import { ROAD_HALF_WIDTH, roadRow } from './road';
import { createSky } from './sky';
import { createSnowSpray } from './snow-spray';
import { createTyreTracks } from './tyre-tracks';
import { createWorld } from './world';

const START_Z = 20;
const REBASE_DISTANCE = 800;
const EXPOSURE = 0.68;
const BEST_SPLIT_KEY = 'powerstage.best-kilometre';

const renderer = new WebGLRenderer({ antialias: false, powerPreference: 'high-performance' });
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = PCFShadowMap;
renderer.toneMapping = NoToneMapping;
document.body.append(renderer.domElement);

const options = new URLSearchParams(location.search);
const scene = new Scene();
const origin = new Vector3();
const vehicle = createVehicle();
const { state } = vehicle;
const chase = createChaseCamera();
const post = createPost(renderer, scene, chase.camera);
const audio = createAudio();
const paceNotes = createPaceNotes();

const session = {
  mode: 'loading' as 'loading' | 'title' | 'driving' | 'paused',
  view: 'chase' as CameraView,
  distance: 0,
  stageTime: 0,
  splitStart: 0,
  strandedFor: 0,
  slowFrames: 0,
};

const start = () => {
  if (session.mode !== 'title') return;
  vehicle.placeOnRoad(START_Z);
  Object.assign(session, { mode: 'driving', distance: 0, stageTime: 0, splitStart: 0, strandedFor: 0 });
  audio.start();
  hud.setMode('driving');
};

const hud = createHud({ onStart: start });

const pause = () => {
  if (session.mode !== 'driving') return;
  session.mode = 'paused';
  audio.pause();
  hud.setMode('paused');
};

const resume = () => {
  session.mode = 'driving';
  audio.start();
  hud.setMode('driving');
};

const handleKey = (code: string) => {
  if (code === 'Enter') start();
  if (code === 'KeyM') hud.showMessage(audio.toggleMute() ? 'Sound off' : 'Sound on');
  if (code === 'KeyC' && session.mode === 'driving') {
    const current = CAMERA_VIEWS.findIndex((view) => view === session.view);
    session.view = CAMERA_VIEWS[(current + 1) % CAMERA_VIEWS.length];
  }
  if (code === 'KeyR' && session.mode === 'driving') vehicle.placeOnRoad(state.z);
  if (code !== 'KeyP' && code !== 'Escape') return;
  if (session.mode === 'driving') pause();
  else if (session.mode === 'paused') resume();
};
const input = createInput(handleKey);

const resize = () => {
  renderer.setSize(innerWidth, innerHeight);
  chase.camera.aspect = innerWidth / innerHeight;
  post.resize(innerWidth, innerHeight);
};
renderer.setPixelRatio(Math.min(devicePixelRatio, 1.5));
resize();
addEventListener('resize', resize);
document.addEventListener('visibilitychange', () => {
  if (document.hidden) pause();
});

hud.setMode('loading');
hud.setProgress(0.1);
const [sky, world] = await Promise.all([createSky(scene), createWorld(renderer.capabilities.getMaxAnisotropy())]);
hud.setProgress(0.6);

const rig = createCarRig();
const spray = createSnowSpray();
const tracks = createTyreTracks();
scene.add(world.root, rig.root, ...spray.objects, ...tracks.objects);

const rebase = () => {
  const deltaX = state.x - origin.x;
  const deltaZ = state.z - origin.z;
  if (Math.hypot(deltaX, deltaZ) < REBASE_DISTANCE) return;
  const next = new Vector3(Math.round(state.x), Math.round(state.y), Math.round(state.z));
  const shift = origin.clone().sub(next);
  spray.shift(shift);
  tracks.shift(shift);
  origin.copy(next);
  world.root.position.copy(origin).negate();
};

const trackProgress = (delta: number) => {
  const before = Math.floor(session.distance / 1000);
  const row = roadRow(state.z);
  const alongRoad = state.velocityX * Math.sin(row.heading) + state.velocityZ * Math.cos(row.heading);
  session.stageTime += delta;
  session.distance = Math.max(0, session.distance + alongRoad * delta);
  const kilometre = Math.floor(session.distance / 1000);
  if (kilometre > before) {
    const seconds = session.stageTime - session.splitStart;
    const stored = Number(localStorage.getItem(BEST_SPLIT_KEY));
    const best = stored > 0 ? stored : null;
    hud.showSplit({ kilometre, seconds, best });
    if (best === null || seconds < best) localStorage.setItem(BEST_SPLIT_KEY, String(seconds));
    session.splitStart = session.stageTime;
  }

  const isStranded = Math.abs(state.offset) > ROAD_HALF_WIDTH + 1.5 && Math.abs(state.forwardSpeed) < 2;
  session.strandedFor = isStranded ? session.strandedFor + delta : 0;
  if (session.strandedFor > 2) {
    hud.showMessage('Press R to get back on the road');
    session.strandedFor = -6;
  }
};

const adaptResolution = (delta: number) => {
  session.slowFrames = Math.max(0, session.slowFrames + (delta > 0.021 ? 1 : -0.5));
  if (session.slowFrames < 90 || renderer.getPixelRatio() <= 0.7) return;
  session.slowFrames = 0;
  renderer.setPixelRatio(renderer.getPixelRatio() * 0.85);
  resize();
};

const focus = new Vector3();
const step = (delta: number) => {
  const isDriving = session.mode === 'driving';
  const controls = isDriving && !options.has('autopilot') ? input.read(delta) : driveAlongRoad(state);
  vehicle.update(delta, controls, world.treesNear(state.z));
  if (isDriving) trackProgress(delta);

  rebase();
  world.update(state.z, 1);
  rig.update(state, origin, controls.brake > 0.1 || controls.handbrake > 0.5);
  tracks.update(state, origin);

  const view = isDriving ? session.view : 'orbit';
  chase.update({ state, delta, origin, view });
  const pixelScale = renderer.domElement.height / (2 * Math.tan((chase.camera.fov * Math.PI) / 360));
  spray.update({ state, delta, origin, camera: chase.camera.position, pixelScale });

  focus.set(
    state.x - origin.x + chase.camera.getWorldDirection(new Vector3()).x * 45,
    state.y - origin.y,
    state.z - origin.z + chase.camera.getWorldDirection(new Vector3()).z * 45,
  );
  sky.followShadows(focus);

  if (!isDriving) return;
  const speed = Math.hypot(state.velocityX, state.velocityZ);
  const slip = state.wheels.reduce((sum, wheel) => sum + wheel.slip, 0) / 4;
  const isOffRoad = Math.abs(state.offset) > ROAD_HALF_WIDTH;
  const upcoming = paceNotes.update(state.z);
  audio.update({ rpm: state.rpm, throttle: controls.throttle, speed, slip, impact: state.impact, isAirborne: state.isAirborne, isOffRoad });
  audio.callNote(upcoming.filter((note) => note.z - state.z < 60 + speed * 2.6));
  hud.update({
    speedKmh: Math.abs(state.forwardSpeed) * 3.6,
    gear: state.gear,
    rpm: state.rpm,
    maxRpm: 8400,
    distance: session.distance,
    stageTime: session.stageTime,
    throttle: controls.throttle,
    brake: controls.brake,
    notes: upcoming.slice(0, 4).map((note) => ({ note, metres: note.z - state.z })),
    isOffRoad,
  });
};

world.update(state.z, 40);
hud.setProgress(0.9);
await renderer.compileAsync(scene, chase.camera);
session.mode = 'title';
hud.setMode('title');

const loop = { last: performance.now(), frames: 0 };
const renderFrame = (now: number) => {
  const delta = Math.min(0.05, Math.max(0.001, (now - loop.last) / 1000));
  loop.last = now;
  if (session.mode === 'paused') return;
  step(delta);
  const hasSpeedBlur = session.mode === 'driving' && session.view !== 'trackside';
  post.render({ delta, speed: hasSpeedBlur ? Math.abs(state.forwardSpeed) : 0, exposure: EXPOSURE });
  adaptResolution(delta);
  loop.frames += 1;
  if (loop.frames === 3) Object.assign(window, { __ready: true });
};
renderer.setAnimationLoop(renderFrame);

if (options.has('debug')) Object.assign(window, { powerstage: { state, session, vehicle, renderer, loop, scene, start, chase, origin, renderFrame } });
