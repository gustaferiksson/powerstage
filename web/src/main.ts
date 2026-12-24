import { createAdaptiveQuality } from './adaptive-quality';
import { createAudio } from './audio';
import { createCarRig } from './car-rig';
import { createCockpit } from './car/cockpit';
import { CAMERA_VIEWS, type CameraView } from './chase-camera';
import { driveAlongRoad } from './driver';
import { Vector3 } from './engine/math';
import { createRenderer } from './engine/renderer';
import { createGhost, createRecorder, type Ghost } from './ghost';
import { createGhostCar } from './ghost-car';
import { createHud, type SettingId } from './hud';
import { type Action, createInput, type Device, type Direction } from './input';
import { loadStage, type Stage } from './load-stage';
import type { Controls } from './physics';
import { createPost } from './post';
import { readBest, saveBest } from './results';
import { createRoad, type Road } from './road';
import { GRAPHICS, saveSetting, settings } from './settings';
import { type Course, LENGTHS, planRoad, STAGE_IDS, STAGES, type StageId } from './stages';
import { createTouch } from './touch';

const START_Z = 20;
const EXPOSURE = 0.68;
const ALL_CHUNKS = 40;
const CABIN_SPEED_BLUR = 0.45;
const HIGH_PIXELS = 3840 * 2160;
const COUNTDOWN = 5;
const CAMERA_SETTLE = 5;
const STRANDED_HELP: Record<Device, string> = {
  keyboard: 'Press R to get back on the road',
  gamepad: 'Press X to get back on the road',
  touch: 'Pause and tap Back to road',
};

const renderer = createRenderer();
const { canvas } = renderer;
document.body.append(canvas);

const options = new URLSearchParams(location.search);
const post = createPost(renderer);
const audio = createAudio({ isMuted: !settings.hasSound });
const adaptive = createAdaptiveQuality();
const roads = new Map<Course, Road>();

const session = {
  mode: 'loading' as 'loading' | 'title' | 'driving' | 'paused' | 'finished',
  view: 'chase' as CameraView,
  device: 'keyboard' as Device,
  countdown: 0,
  airTime: 0,
  distance: 0,
  stageTime: 0,
  splits: [] as number[],
  strandedFor: 0,
};

const setMode = (mode: typeof session.mode) => {
  session.mode = mode;
  hud.setMode(mode);
};

const hud = createHud({
  stages: STAGE_IDS.map((id) => ({ id, name: STAGES[id].name })),
  onStart: () => startFromMenu(),
  onResume: () => resume(),
  onPause: () => pause(),
  onRecover: () => {
    resume();
    actions.recover();
  },
  onSelect: (id) => selectStage(id),
  onSetting: (id) => changeSetting(id),
  onLeave: () => leave(),
});

const touch = createTouch(hud.pads);

const loadedStages = new Map<Course, Stage>();
const rig = createCarRig();
const ghostCar = createGhostCar(rig.car);
let ghost: Ghost | null = null;
const cockpit = createCockpit(rig.car);

const courseOf = (id: StageId): Course => `${id}-${settings.length}`;
const roadOf = (id: StageId) => {
  const course = courseOf(id);
  const road = roads.get(course) ?? createRoad(planRoad(id, settings.length));
  roads.set(course, road);
  return road;
};
const showStages = (selected: StageId) => {
  const courses = STAGE_IDS.map((id) => ({ id, kilometres: roadOf(id).finishArc / 1000, best: readBest(courseOf(id))?.total }));
  hud.showStages({ selected, courses });
};

const openStage = async (id: StageId) => {
  const course = courseOf(id);
  hud.setProgress(0.2);
  const opened = loadedStages.get(course) ?? (await loadStage(id, roadOf(id)));
  loadedStages.set(course, opened);
  hud.setProgress(0.7);
  opened.vehicle.placeOnRoad(START_Z);
  opened.scene.add(rig.root, ghostCar.root);
  opened.world.update(START_Z, ALL_CHUNKS);
  renderer.prepare(opened.scene);
  showStages(id);
  return opened;
};

let stage = await openStage(STAGE_IDS.find((id) => id === options.get('stage')) ?? 'snow');
let recorder = createRecorder(stage.vehicle.state);

const enterStage = async (id: StageId) => {
  setMode('loading');
  stage.scene.remove(rig.root, ghostCar.root);
  stage = await openStage(id);
  resize();
  setMode('title');
};

const selectStage = (id: StageId) => {
  if (session.mode === 'title' && id !== stage.id) enterStage(id);
};

const start = () => {
  if (session.mode === 'loading') return;
  const { vehicle, world, chase, origin, road } = stage;
  vehicle.placeOnRoad(START_Z);
  world.update(START_Z, ALL_CHUNKS);
  chase.update({ state: vehicle.state, delta: CAMERA_SETTLE, origin, view: 'chase' });
  const trail = readBest(courseOf(stage.id))?.trail ?? [];
  ghost = trail.length > 0 ? createGhost(trail, road) : null;
  recorder = createRecorder(vehicle.state);
  const countdown = options.has('autopilot') ? 0 : COUNTDOWN;
  Object.assign(session, { distance: 0, stageTime: 0, splits: [], strandedFor: 0, airTime: 0, countdown });
  audio.start();
  setMode('driving');
  hud.reset();
  if (countdown === 0) return;
  hud.showCount(countdown);
  audio.beep('count');
};

const startFromMenu = async () => {
  if (session.device === 'touch') {
    audio.start();
    await touch.allowTilt();
    document.documentElement.requestFullscreen?.().catch(() => undefined);
  }
  start();
};

const leave = () => {
  if (session.mode !== 'paused' && session.mode !== 'finished') return;
  audio.pause();
  session.countdown = 0;
  stage.vehicle.placeOnRoad(START_Z);
  stage.world.update(START_Z, ALL_CHUNKS);
  showStages(stage.id);
  setMode('title');
};

const pause = () => {
  if (session.mode !== 'driving') return;
  audio.pause();
  setMode('paused');
};

const resume = () => {
  if (session.mode !== 'paused') return;
  audio.start();
  setMode('driving');
};

const showSettings = () => {
  const ghostLabel = settings.hasGhost ? 'On' : 'Off';
  const soundLabel = settings.hasSound ? 'On' : 'Off';
  hud.showSettings({ length: settings.length, ghost: ghostLabel, graphics: settings.graphics, sound: soundLabel, camera: session.view });
};

const changeSetting = (id: SettingId) => {
  if (id === 'length') {
    if (session.mode !== 'title') return;
    settings.length = LENGTHS[(LENGTHS.indexOf(settings.length) + 1) % LENGTHS.length];
    saveSetting(id);
    showSettings();
    enterStage(stage.id);
    return;
  }
  if (id === 'camera') {
    actions.camera();
    return;
  }
  if (id === 'sound') {
    settings.hasSound = !settings.hasSound;
    audio.setMuted(!settings.hasSound);
  }
  if (id === 'ghost') settings.hasGhost = !settings.hasGhost;
  if (id === 'graphics') {
    settings.graphics = GRAPHICS[(GRAPHICS.indexOf(settings.graphics) + 1) % GRAPHICS.length];
    adaptive.reset();
    resize();
  }
  saveSetting(id);
  showSettings();
  placeGhost();
  if (session.mode !== 'loading') render(0);
};

const actions: Record<Exclude<Action, Direction>, () => void> = {
  confirm: hud.confirm,
  back: () => {
    if (session.mode === 'paused') return resume();
    leave();
  },
  start: () => {
    if (session.mode === 'paused') return resume();
    if (session.mode === 'title') return start();
    hud.confirm();
  },
  pause: () => {
    if (session.mode === 'paused') return resume();
    pause();
  },
  leave,
  restart: () => {
    if (session.mode === 'driving' || session.mode === 'paused') start();
  },
  recover: () => {
    if (session.mode !== 'driving' || session.countdown > 0) return;
    const { state, placeOnRoad } = stage.vehicle;
    placeOnRoad(stage.road.locate(state.x, state.z).row.z);
  },
  camera: () => {
    const current = CAMERA_VIEWS.findIndex((view) => view === session.view);
    session.view = CAMERA_VIEWS[(current + 1) % CAMERA_VIEWS.length];
    showSettings();
  },
  ghost: () => {
    changeSetting('ghost');
    hud.showMessage(settings.hasGhost ? 'Ghost on' : 'Ghost off');
  },
  mute: () => {
    changeSetting('sound');
    hud.showMessage(settings.hasSound ? 'Sound on' : 'Sound off');
  },
};

const input = createInput({
  touch,
  isMenuOpen: () => session.mode !== 'driving',
  onAction: (action) => {
    if (action === 'up' || action === 'down' || action === 'left' || action === 'right') return hud.move(action);
    actions[action]();
  },
  onDevice: (device) => {
    session.device = device;
    hud.setDevice(device);
  },
  onDisconnect: pause,
});

const render = (delta: number) => {
  const { scene, chase, vehicle } = stage;
  const blurScale = session.view === 'driver' ? CABIN_SPEED_BLUR : 1;
  const hasSpeedBlur = session.mode === 'driving' && session.view !== 'trackside';
  post.render({ scene, camera: chase.camera, delta, speed: hasSpeedBlur ? Math.abs(vehicle.state.forwardSpeed) * blurScale : 0, exposure: EXPOSURE });
};

const choosePixelRatio = () => {
  const standard = Math.min(devicePixelRatio, 1.25);
  if (settings.graphics === 'low') return standard * 0.6;
  if (settings.graphics === 'medium') return standard;
  if (settings.graphics === 'high') return Math.max(standard, Math.min(Math.max(devicePixelRatio, 1.25), 2, Math.sqrt(HIGH_PIXELS / (canvas.clientWidth * canvas.clientHeight))));
  return standard * adaptive.quality();
};

const resize = () => {
  const { clientWidth, clientHeight } = canvas;
  if (clientWidth === 0 || clientHeight === 0) return;
  const pixelRatio = choosePixelRatio();
  canvas.width = Math.max(1, Math.round(clientWidth * pixelRatio));
  canvas.height = Math.max(1, Math.round(clientHeight * pixelRatio));
  const { camera } = stage.chase;
  camera.aspect = clientWidth / clientHeight;
  camera.update();
  post.resize(canvas.width, canvas.height);
};

const trackProgress = (delta: number, { arc, halfWidth }: ReturnType<Road['at']>) => {
  const { state } = stage.vehicle;
  const best = readBest(courseOf(stage.id));
  session.stageTime += delta;
  recorder.record(session.stageTime, state);
  session.distance = Math.max(0, arc - START_Z);

  if (arc >= stage.road.finishArc) {
    const result = { total: session.stageTime, splits: session.splits, trail: recorder.trail };
    if (!best || result.total < best.total) saveBest(courseOf(stage.id), result);
    hud.showFinish({ name: settings.length === 'half' ? `Half ${STAGES[stage.id].name}` : STAGES[stage.id].name, seconds: result.total, best: best?.total });
    return setMode('finished');
  }
  if (arc >= (session.splits.length + 1) * 1000) {
    session.splits.push(session.stageTime);
    const kilometre = session.splits.length;
    hud.showSplit({ kilometre, seconds: session.stageTime, best: best?.splits[kilometre - 1] });
  }

  const isStranded = Math.abs(state.offset) > halfWidth + 1.5 && Math.abs(state.forwardSpeed) < 2;
  session.strandedFor = isStranded ? session.strandedFor + delta : 0;
  if (session.strandedFor > 2) {
    hud.showMessage(STRANDED_HELP[session.device]);
    session.strandedFor = -6;
  }
};

const readControls = (delta: number): Controls => {
  const { road, vehicle } = stage;
  if (session.mode === 'driving' && !options.has('autopilot')) return input.read(delta, STAGES[stage.id].steering.speed);
  const controls = driveAlongRoad(road, vehicle.state);
  if (session.mode !== 'finished') return controls;
  const isRolling = vehicle.state.forwardSpeed > 2;
  return { steer: controls.steer, throttle: 0, brake: isRolling ? 0.6 : 0, handbrake: isRolling ? 0 : 1 };
};

const waitForGo = (delta: number, { steer, throttle }: Controls) => {
  const { state, update } = stage.vehicle;
  const { x, z, yaw, rpm } = state;
  update(delta, { steer, throttle: 0, brake: 0, handbrake: 1 }, []);
  const revs = Math.max(state.rpm, rpm + (throttle * 7600 - rpm) * Math.min(1, delta * 7));
  Object.assign(state, { x, z, yaw, velocityX: 0, velocityZ: 0, yawRate: 0, rpm: revs });

  const shown = Math.ceil(session.countdown);
  session.countdown = Math.max(0, session.countdown - delta);
  const left = Math.ceil(session.countdown);
  if (left === shown) return;
  hud.showCount(left);
  audio.beep(left === 0 ? 'go' : 'count');
  if (left === 0 && session.device === 'touch' && !touch.hasTilt()) hud.showMessage('Reload and allow motion to steer');
};

const placeGhost = () => {
  const { road, vehicle, chase, origin } = stage;
  const { state } = vehicle;
  const isRacing = session.mode === 'driving' || session.mode === 'paused';
  const rival = isRacing && settings.hasGhost ? ghost : null;
  const pose = rival?.poseAt(session.stageTime) ?? null;
  ghostCar.update({ pose, origin, player: rig.root.position, camera: chase.camera.position });
  hud.showGap(rival ? session.stageTime - rival.timeAtArc(road.locate(state.x, state.z).row.arc) : null);
};

const focus = new Vector3();
const step = (delta: number) => {
  const { road, vehicle, world, spray, tracks, chase, origin, paceNotes } = stage;
  const { state } = vehicle;
  const controls = readControls(delta);
  const isWaiting = session.mode === 'driving' && session.countdown > 0;
  if (isWaiting) waitForGo(delta, controls);
  else vehicle.update(delta, controls, world.treesNear(state.z));
  const { row } = road.locate(state.x, state.z);
  const { arc } = row;
  if (session.mode === 'driving' && !isWaiting) trackProgress(delta, row);
  if (session.mode === 'title' && arc > road.finishArc) {
    vehicle.placeOnRoad(START_Z);
    world.update(START_Z, ALL_CHUNKS);
  }

  stage.rebase();
  world.update(state.z, 1);
  rig.update(state, origin, controls.brake > 0.1 || controls.handbrake > 0.5);
  tracks.update(state, origin);

  const drivingView = isWaiting ? 'chase' : session.view;
  const view = session.mode === 'driving' ? drivingView : 'orbit';
  cockpit.setVisible(view === 'driver');
  if (view === 'driver') cockpit.update({ state, delta, handbrake: controls.handbrake });
  chase.update({ state, delta, origin, view });
  placeGhost();
  const pixelScale = canvas.height / (2 * Math.tan((chase.camera.fov * Math.PI) / 360));
  spray.update({ state, delta, origin, halfWidth: row.halfWidth, camera: chase.camera.position, pixelScale });

  const gaze = chase.camera.getWorldDirection();
  focus.set(state.x - origin.x + gaze.x * 45, state.y - origin.y, state.z - origin.z + gaze.z * 45);
  stage.followShadows(focus);

  if (session.mode === 'title') return;
  const speed = Math.hypot(state.velocityX, state.velocityZ);
  const slip = state.wheels.reduce((sum, wheel) => sum + wheel.slip, 0) / 4;
  const isOffRoad = Math.abs(state.offset) > row.halfWidth;
  audio.update({ rpm: state.rpm, gear: state.gear, throttle: controls.throttle, speed, slip, impact: state.impact, isAirborne: state.isAirborne, isOffRoad, isPaved: STAGES[stage.id].isPaved });
  if (session.mode === 'finished') return;
  const landing = state.isAirborne ? 0 : session.airTime * 1.5;
  session.airTime = state.isAirborne ? session.airTime + delta : 0;
  input.rumble({ jolt: Math.max(landing, state.impact / 10), slide: isWaiting ? 0 : slip });
  const upcoming = paceNotes.upcoming(arc);
  if (!isWaiting) audio.callNote(upcoming.slice(0, 1).find((note) => note.start - arc < 60 + speed * 2.6));
  hud.update({
    speedKmh: Math.abs(state.forwardSpeed) * 3.6,
    gear: state.gear,
    rpm: state.rpm,
    maxRpm: 8400,
    distance: session.distance,
    stageTime: session.stageTime,
    throttle: controls.throttle,
    brake: controls.brake,
    steer: controls.steer,
    notes: upcoming.slice(0, 4).map((note) => ({ note, metres: note.start - arc })),
    isOffRoad,
  });
};

resize();
showSettings();
if (!options.has('autopilot')) addEventListener('blur', pause);
addEventListener('resize', () => {
  if (session.device === 'touch' && innerHeight > innerWidth) pause();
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
  input.poll(now);
  if (session.mode === 'paused' || session.mode === 'loading') return;
  if (settings.graphics === 'auto' && adaptive.update(delta)) resize();
  step(delta);
  render(delta);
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
  get ghost() { return ghost; },
  ghostCar, adaptive,
};
if (options.has('debug')) Object.assign(window, { powerstage: debug });
