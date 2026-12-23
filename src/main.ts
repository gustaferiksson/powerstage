import { createAudio } from './audio';
import { createCarRig } from './car-rig';
import { createCockpit } from './car/cockpit';
import { CAMERA_VIEWS, type CameraView } from './chase-camera';
import { driveAlongRoad } from './driver';
import { Vector3 } from './engine/math';
import { createRenderer } from './engine/renderer';
import { createHud } from './hud';
import { createInput } from './input';
import { loadStage, type Stage } from './load-stage';
import type { Controls } from './physics';
import { createPost } from './post';
import { readBest, saveBest } from './results';
import { createRoad, ROAD_HALF_WIDTH } from './road';
import { STAGE_IDS, STAGES, type StageId } from './stages';

const START_Z = 20;
const EXPOSURE = 0.68;
const ALL_CHUNKS = 40;
const CABIN_SPEED_BLUR = 0.45;

const renderer = createRenderer();
const { canvas } = renderer;
document.body.append(canvas);

const options = new URLSearchParams(location.search);
const post = createPost(renderer);
const audio = createAudio();
const roads = { snow: createRoad(STAGES.snow.road), sand: createRoad(STAGES.sand.road) };

const session = {
  mode: 'loading' as 'loading' | 'title' | 'driving' | 'paused' | 'finished',
  view: 'chase' as CameraView,
  distance: 0,
  stageTime: 0,
  splits: [] as number[],
  strandedFor: 0,
  slowFrames: 0,
  quality: 1,
};

const setMode = (mode: typeof session.mode) => {
  session.mode = mode;
  hud.setMode(mode);
};

const hud = createHud({
  stages: STAGE_IDS.map((id) => ({ id, name: STAGES[id].name, kilometres: roads[id].finishArc / 1000 })),
  onStart: () => start(),
  onSelect: (id) => selectStage(id),
  onLeave: () => leave(),
});

const loadedStages = new Map<StageId, Stage>();
const rig = createCarRig();
const cockpit = createCockpit(rig.car);

const openStage = async (id: StageId) => {
  hud.setProgress(0.2);
  const opened = loadedStages.get(id) ?? (await loadStage(id, roads[id]));
  loadedStages.set(id, opened);
  hud.setProgress(0.7);
  opened.vehicle.placeOnRoad(START_Z);
  opened.scene.add(rig.root);
  opened.world.update(START_Z, ALL_CHUNKS);
  renderer.prepare(opened.scene);
  hud.showStages({ selected: id, bests: { snow: readBest('snow')?.total, sand: readBest('sand')?.total } });
  return opened;
};

let stage = await openStage(options.get('stage') === 'sand' ? 'sand' : 'snow');

const selectStage = async (id: StageId) => {
  if (session.mode !== 'title' || id === stage.id) return;
  setMode('loading');
  stage.scene.remove(rig.root);
  stage = await openStage(id);
  resize();
  setMode('title');
};

const start = () => {
  if (session.mode !== 'title' && session.mode !== 'finished') return;
  stage.vehicle.placeOnRoad(START_Z);
  stage.world.update(START_Z, ALL_CHUNKS);
  Object.assign(session, { distance: 0, stageTime: 0, splits: [], strandedFor: 0 });
  audio.start();
  setMode('driving');
};

const leave = () => {
  if (session.mode !== 'paused' && session.mode !== 'finished') return;
  audio.pause();
  stage.vehicle.placeOnRoad(START_Z);
  stage.world.update(START_Z, ALL_CHUNKS);
  hud.showStages({ selected: stage.id, bests: { snow: readBest('snow')?.total, sand: readBest('sand')?.total } });
  setMode('title');
};

const pause = () => {
  if (session.mode !== 'driving') return;
  audio.pause();
  setMode('paused');
};

const handleKey = (code: string) => {
  if (code === 'Enter' || code === 'NumpadEnter') start();
  if (code === 'KeyT') leave();
  if (code === 'KeyM') hud.showMessage(audio.toggleMute() ? 'Sound off' : 'Sound on');
  if (['ArrowLeft', 'ArrowRight', 'KeyA', 'KeyD'].includes(code)) selectStage(stage.id === 'snow' ? 'sand' : 'snow');
  if (code === 'KeyC' && session.mode === 'driving') {
    const current = CAMERA_VIEWS.findIndex((view) => view === session.view);
    session.view = CAMERA_VIEWS[(current + 1) % CAMERA_VIEWS.length];
  }
  const { state, placeOnRoad } = stage.vehicle;
  if (code === 'KeyR' && session.mode === 'driving') placeOnRoad(stage.road.locate(state.x, state.z).row.z);
  if (code !== 'KeyP' && code !== 'Escape') return;
  if (session.mode === 'driving') return pause();
  if (session.mode !== 'paused') return;
  audio.start();
  setMode('driving');
};
const input = createInput(handleKey);

const render = (delta: number) => {
  const { scene, chase, vehicle } = stage;
  const blurScale = session.view === 'driver' ? CABIN_SPEED_BLUR : 1;
  const hasSpeedBlur = session.mode === 'driving' && session.view !== 'trackside';
  post.render({ scene, camera: chase.camera, delta, speed: hasSpeedBlur ? Math.abs(vehicle.state.forwardSpeed) * blurScale : 0, exposure: EXPOSURE });
};

const resize = () => {
  const { clientWidth, clientHeight } = canvas;
  if (clientWidth === 0 || clientHeight === 0) return;
  const pixelRatio = Math.min(devicePixelRatio, 1.25) * session.quality;
  canvas.width = Math.max(1, Math.round(clientWidth * pixelRatio));
  canvas.height = Math.max(1, Math.round(clientHeight * pixelRatio));
  const { camera } = stage.chase;
  camera.aspect = clientWidth / clientHeight;
  camera.update();
  post.resize(canvas.width, canvas.height);
};

const trackProgress = (delta: number, arc: number) => {
  const { state } = stage.vehicle;
  const best = readBest(stage.id);
  session.stageTime += delta;
  session.distance = Math.max(0, arc - START_Z);

  if (arc >= stage.road.finishArc) {
    const result = { total: session.stageTime, splits: session.splits };
    if (!best || result.total < best.total) saveBest(stage.id, result);
    hud.showFinish({ name: STAGES[stage.id].name, seconds: result.total, best: best?.total });
    return setMode('finished');
  }
  if (arc >= (session.splits.length + 1) * 1000) {
    session.splits.push(session.stageTime);
    const kilometre = session.splits.length;
    hud.showSplit({ kilometre, seconds: session.stageTime, best: best?.splits[kilometre - 1] });
  }

  const isStranded = Math.abs(state.offset) > ROAD_HALF_WIDTH + 1.5 && Math.abs(state.forwardSpeed) < 2;
  session.strandedFor = isStranded ? session.strandedFor + delta : 0;
  if (session.strandedFor > 2) {
    hud.showMessage('Press R to get back on the road');
    session.strandedFor = -6;
  }
};

const adaptResolution = (delta: number) => {
  session.slowFrames = Math.max(0, session.slowFrames + (delta > 0.021 ? 1 : -0.08));
  if (session.slowFrames < 30 || session.quality <= 0.6) return;
  session.slowFrames = 0;
  session.quality *= 0.85;
  resize();
  render(0);
};

const readControls = (delta: number): Controls => {
  const { road, vehicle } = stage;
  if (session.mode === 'driving' && !options.has('autopilot')) return input.read(delta, STAGES[stage.id].steering.speed);
  const controls = driveAlongRoad(road, vehicle.state);
  if (session.mode !== 'finished') return controls;
  const isRolling = vehicle.state.forwardSpeed > 2;
  return { steer: controls.steer, throttle: 0, brake: isRolling ? 0.6 : 0, handbrake: isRolling ? 0 : 1 };
};

const focus = new Vector3();
const step = (delta: number) => {
  const { road, vehicle, world, spray, tracks, chase, origin, paceNotes } = stage;
  const { state } = vehicle;
  const controls = readControls(delta);
  vehicle.update(delta, controls, world.treesNear(state.z));
  const { arc } = road.locate(state.x, state.z).row;
  if (session.mode === 'driving') trackProgress(delta, arc);
  if (session.mode === 'title' && arc > road.finishArc) {
    vehicle.placeOnRoad(START_Z);
    world.update(START_Z, ALL_CHUNKS);
  }

  stage.rebase();
  world.update(state.z, 1);
  rig.update(state, origin, controls.brake > 0.1 || controls.handbrake > 0.5);
  tracks.update(state, origin);

  const view = session.mode === 'driving' ? session.view : 'orbit';
  cockpit.setVisible(view === 'driver');
  if (view === 'driver') cockpit.update({ state, delta, handbrake: controls.handbrake });
  chase.update({ state, delta, origin, view });
  const pixelScale = canvas.height / (2 * Math.tan((chase.camera.fov * Math.PI) / 360));
  spray.update({ state, delta, origin, camera: chase.camera.position, pixelScale });

  const gaze = chase.camera.getWorldDirection();
  focus.set(state.x - origin.x + gaze.x * 45, state.y - origin.y, state.z - origin.z + gaze.z * 45);
  stage.followShadows(focus);

  if (session.mode === 'title') return;
  const speed = Math.hypot(state.velocityX, state.velocityZ);
  const slip = state.wheels.reduce((sum, wheel) => sum + wheel.slip, 0) / 4;
  const isOffRoad = Math.abs(state.offset) > ROAD_HALF_WIDTH;
  audio.update({ rpm: state.rpm, throttle: controls.throttle, speed, slip, impact: state.impact, isAirborne: state.isAirborne, isOffRoad });
  if (session.mode === 'finished') return;
  const upcoming = paceNotes.upcoming(arc);
  audio.callNote(upcoming.slice(0, 1).find((note) => note.start - arc < 60 + speed * 2.6));
  hud.update({
    speedKmh: Math.abs(state.forwardSpeed) * 3.6,
    gear: state.gear,
    rpm: state.rpm,
    maxRpm: 8400,
    distance: session.distance,
    stageTime: session.stageTime,
    throttle: controls.throttle,
    brake: controls.brake,
    notes: upcoming.slice(0, 4).map((note) => ({ note, metres: note.start - arc })),
    isOffRoad,
  });
};

resize();
addEventListener('resize', () => {
  resize();
  render(0);
});
document.addEventListener('visibilitychange', () => {
  if (document.hidden) pause();
});
setMode('title');

const loop = { last: performance.now(), frames: 0 };
const renderFrame = (now: number) => {
  const delta = Math.min(0.05, Math.max(0.001, (now - loop.last) / 1000));
  loop.last = now;
  if (session.mode === 'paused' || session.mode === 'loading') return;
  step(delta);
  render(delta);
  adaptResolution(delta);
  loop.frames += 1;
  if (loop.frames === 3) Object.assign(window, { __ready: true });
};
const animate = (now: number) => {
  requestAnimationFrame(animate);
  renderFrame(now);
};
requestAnimationFrame(animate);

const debug = {
  session, renderer, loop, start, renderFrame, step,
  get stage() { return stage; },
  get state() { return stage.vehicle.state; },
  get vehicle() { return stage.vehicle; },
  get scene() { return stage.scene; },
  get chase() { return stage.chase; },
  get origin() { return stage.origin; },
};
if (options.has('debug')) Object.assign(window, { powerstage: debug });
