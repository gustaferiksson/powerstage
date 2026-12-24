import './dom';
import { createRoad, noise } from '../web/src/road';
import { randomFrom, createForest, forestDensityAt } from '../web/src/trees';
import { createDesert } from '../web/src/desert';
import { createTerrainChunk } from '../web/src/terrain';
import { createRoadsideChunk } from '../web/src/roadside';
import { createScenery } from '../web/src/scenery';
import { createCarRig } from '../web/src/car-rig';
import { createVehicle } from '../web/src/physics';
import { driveAlongRoad } from '../web/src/driver';
import { createChaseCamera } from '../web/src/chase-camera';
import { createPaceNotes } from '../web/src/pacenotes';
import { createMaterial } from '../web/src/engine/material';
import { createTyreTracks } from '../web/src/tyre-tracks';
import { planRoad, STAGE_IDS, STAGES } from '../web/src/stages';
import { createCockpit } from '../web/src/car/cockpit';
import { createGhost, createRecorder, decodeTrail, encodeTrail } from '../web/src/ghost';
import { createGhostCar } from '../web/src/ghost-car';
import { driveAlongRoad as steerAlong } from '../web/src/driver';
import { Color, Vector3 } from '../web/src/engine/math';
import { createSky } from '../web/src/sky';
import { createSpray } from '../web/src/spray';
const out = process.argv[2];
const geometries: any[] = []; const known = new Map<any, number>();
const attr = (a: any) => { const n = a.itemSize, c = a.count; const sum = Array(n).fill(0), min = Array(n).fill(Infinity), max = Array(n).fill(-Infinity); for (let i = 0; i < a.array.length; i++) { const k = i % n, v = a.array[i]; sum[k] += v; min[k] = Math.min(min[k], v); max[k] = Math.max(max[k], v); }
  const samples: number[][] = []; for (let s = 0; s < 24; s++) { const v = Math.floor((s * c) / 24); samples.push([...a.array.subarray(v * n, v * n + n)]); } return { itemSize: n, count: c, mean: sum.map((v) => v / c), min, max, samples }; };
const geo = (g: any) => { if (known.has(g)) return known.get(g); const id = geometries.length; known.set(g, id); const index = g.index ? { count: g.index.array.length, sum: [...g.index.array].reduce((a: number, b: number) => a + b, 0), hash: g.index.array.reduce((h: number, v: number) => (Math.imul(h, 31) + v) | 0, 7) } : null;
  const s = g.boundingSphere; geometries.push({ attributes: Object.fromEntries(Object.entries(g.attributes).filter(([, a]) => a).map(([k, a]) => [k, attr(a)])), index, sphere: [...s.centre.toArray(), s.radius] }); return id; };
const describe = (root: any) => { root.updateWorld(null, false); const list: any[] = []; root.traverse((o: any) => { if (!o.material) return; const m = o.material;
  const e: any = { geometry: geo(o.geometry), world: o.matrixWorld.elements, name: o.name, visible: o.visible, castShadow: o.castShadow, receiveShadow: o.receiveShadow, renderOrder: o.renderOrder };
  if (m.kind === 'standard') e.material = [m.color.r, m.color.g, m.color.b, m.roughness, m.metalness, m.bumpScale, m.emissive.r, m.emissive.g, m.emissive.b, m.emissiveIntensity, m.clearcoat, m.clearcoatRoughness, m.opacity, m.alphaTest, m.polygonOffset, +m.isTransparent, +m.isDoubleSided, +m.isUnlit, +m.hasAlphaToCoverage, +m.hasVertexColors, +m.writesDepth, +!!m.map, +!!m.normalMap, +!!m.roughnessMap, +!!m.bumpMap, +!!m.emissiveMap];
  if (o.matrices) { e.matrices = o.matrices.map((x: any) => x.elements); e.colors = o.colors?.map((c: any) => [c.r, c.g, c.b]) ?? null; }
  list.push(e); }); return list; };
const golden: any = { random: [1, 4, 13, -9000, 7919 * 100 + 47].map((seed) => { const r = randomFrom(seed); return { seed, values: Array.from({ length: 40 }, r) }; }),
  noise: Array.from({ length: 200 }, (_, i) => { const x = (i - 100) * 7.37 + 0.13, y = i * 3.91 - 311.7; return [x, y, noise(x, y), forestDensityAt(x, y)]; }), stages: {} };
golden.rig = describe(createCarRig().root);
const CHUNKS = [-3, -1, 0, 2, 3, 5, 12, 17, 28, 30, 33, 41, 55, 61, 77, 80, 90, 105];
golden.halves = {};
for (const id of STAGE_IDS) {
  const road = createRoad(planRoad(id, 'half')); const v = createVehicle(road, STAGES[id]), q = v.state; let frames = 0, off = 0;
  while (frames < 20000) { v.update(1 / 60, steerAlong(road, q), []); frames++; const { row } = road.locate(q.x, q.z); if (Math.abs(q.offset) > row.halfWidth) off++; if (row.arc >= road.finishArc) break; }
  golden.halves[id] = { finishArc: road.finishArc, finishFrames: frames, offRoad: off, rows: Array.from({ length: 60 }, (_, i) => { const r = road.at(-320 + i * 63.1); return [r.z, r.x, r.elevation, r.halfWidth]; }) };
  console.log(id, 'half', frames / 60, 'off', off);
}
for (const id of STAGE_IDS) {
  const road = createRoad(planRoad(id, 'full'));
  const s: any = (golden.stages[id] = { finishArc: road.finishArc, bends: road.bends.map((b) => [b.start, b.end, b.middle, b.sign, b.radius]),
    jumps: road.jumps.map((j) => [j.lip, j.height, j.ramp, j.landing]), chicanes: road.chicanes.map(([a, b]) => [a.start, a.middle, a.sign, b.middle, b.end, b.sign]), rails: road.rails.map((r) => [r.start, r.end, r.side]) });
  s.rows = Array.from({ length: 640 }, (_, i) => { const r = road.at(-320 + i * 7.9); return [r.z, r.x, r.heading, r.curvature, r.arc, r.elevation, r.camber, r.halfWidth]; });
  s.zAtArc = Array.from({ length: 80 }, (_, i) => [i * 53.7 - 100, road.zAtArc(i * 53.7 - 100)]);
  const r = randomFrom(99);
  s.places = Array.from({ length: 500 }, (_, i) => { const z = r() * 4200 - 100; const spread = i % 3 === 0 ? 4 : i % 3 === 1 ? 30 : 460; const x = road.at(z).x + (r() * 2 - 1) * spread; const p = road.locate(x, z); return [x, z, p.row.z, p.offset, p.distance, road.heightAt(x, z), road.heightAt(x, z, 0.4), +road.isOpenGround(p), +road.isRailed(p.row.arc, Math.sign(p.offset))]; });
  s.notes = createPaceNotes(road).upcoming(0).length; const notes = createPaceNotes(road); const all = new Map(); for (let a = 0; a < road.finishArc; a += 100) for (const n of notes.upcoming(a)) all.set(n.id, [n.id, n.start, n.end, ['left', 'right', 'crest', 'jump', 'chicane-left', 'chicane-right'].indexOf(n.kind), n.severity, +n.isLong]); s.notes = [...all.values()];
  const D = 1 / 60;
  const pack = (q: any) => [q.x, q.y, q.z, q.yaw, q.pitch, q.roll, q.velocityX, q.velocityY, q.velocityZ, q.yawRate, q.steerAngle, q.gear, q.rpm, q.offset, q.handbrake, ...q.wheels.flatMap((w: any) => [w.compression, w.slip, w.spin])];
  const v = createVehicle(road, STAGES[id]); const q = v.state; let frames = 0, off = 0; s.autopilot = []; 
  const tracks = createTyreTracks(road, STAGES[id].tracks); const origin = new Vector3();
  while (frames < 20000) { v.update(D, driveAlongRoad(road, q), []); if (frames < 600) tracks.update(q, origin); frames++; if (Math.abs(q.offset) > road.locate(q.x, q.z).row.halfWidth) off++; if (frames % 60 === 0) s.autopilot.push(pack(q)); if (road.locate(q.x, q.z).row.arc >= road.finishArc) break; }
  s.finishFrames = frames; s.offRoad = off; s.trackRibbon = describe(tracks.objects[2]);
  { const v = createVehicle(road, STAGES[id]), q = v.state; v.placeOnRoad(300); const slide = createTyreTracks(road, STAGES[id].tracks); for (let i = 0; i < 420; i++) { v.update(D, { ...driveAlongRoad(road, q), handbrake: i > 300 ? 1 : 0 }, []); slide.update(q, origin); } s.slideRibbon = describe(slide.objects[2]);
    const written = (slide.objects[2].geometry as any).attributes.position.array.filter((n: number) => n !== 0).length; console.log(id, 'slide ribbon numbers', written); }
  { const v = createVehicle(road, STAGES[id]), q = v.state; v.placeOnRoad(300); s.scripted = [];
  const c = (throttle: number, brake: number, steer: number, handbrake: number) => ({ throttle, brake, steer, handbrake });
  const script = [c(1, 0, 0, 0), c(1, 0, 0.6, 0), c(0.5, 0, 1, 1), c(1, 0, -0.5, 0), c(0, 1, 0, 0), c(0, 1, 0.3, 0), c(1, 0, -1, 0), c(0, 0, 1, 1)];
  const trees = Array.from({ length: 30 }, (_, i) => ({ x: road.at(300 + i * 4).x + (i % 2 ? 5 : -5), z: 300 + i * 4, radius: 0.3 }));
  for (let i = 0; i < 60 * 16; i++) { v.update(D, script[Math.floor(i / 120)], trees); if (i % 6 === 5) s.scripted.push([...pack(q), q.impact]); }
  }
  { const v = createVehicle(road, STAGES[id]), q = v.state; s.caught = []; let most = 0, countered = 0;
  for (let i = 0; i < 600; i++) { const turn = Math.floor((i - 480) / 30) % 2 ? -1 : 1; v.update(D, i < 480 ? driveAlongRoad(road, q) : { throttle: 0, brake: 0.7, steer: turn, handbrake: 0 }, []); if (i >= 480) { most = Math.max(most, q.brakeSlide); countered += +(turn * q.yawRate < 0); s.caught.push([...pack(q), q.brakeSlide]); } }
  console.log(id, 'brake slide', most, 'frames countering', countered); }
  { const v = createVehicle(road, STAGES[id]), q = v.state; s.held = [];
  for (let i = 0; i < 90; i++) { const { x, z, yaw, rpm } = q; v.update(D, { steer: 0.3, throttle: 0, brake: 0, handbrake: 1 }, []); Object.assign(q, { x, z, yaw, velocityX: 0, velocityZ: 0, yawRate: 0, rpm: Math.max(q.rpm, rpm + (0.6 * 7600 - rpm) * Math.min(1, D * 7)) }); if (i % 10 === 9) s.held.push(pack(q)); } }
  { const v = createVehicle(road, STAGES[id]), q = v.state; const recorder = createRecorder(q); let time = 0;
    const car = createCarRig(); const ghostCar = createGhostCar(car.car);
    while (time < 40) { v.update(D, driveAlongRoad(road, q), []); time += D; recorder.record(time, q); }
    const stored = encodeTrail(recorder.trail); const trail = decodeTrail(stored, time); const ghost = createGhost(trail, road);
    const at = (t: number) => { const p = ghost.poseAt(t); return p ? [t, p.x, p.y, p.z, p.yaw, p.pitch, p.roll, p.steerAngle, p.rolled] : [t]; };
    const poses = [3.21, 17.7].map((t) => { const p = ghost.poseAt(t)!; ghostCar.update({ pose: p, origin: new Vector3(3, 4, 5), player: new Vector3(p.x + 4, p.y - 4, p.z), camera: new Vector3(p.x - 3, p.y + 3, p.z - 5 - 7) }); return describe(ghostCar.root).map(({ geometry, ...rest }: any) => ({ geometry, ...rest })); });
    const glow = (ghostCar.root as any); let opacity = 0; glow.traverse((o: any) => { if (o.renderOrder === 4) opacity = o.material.hooks.uniforms.ghostOpacity; });
    s.ghost = { stored, seconds: time, poses: Array.from({ length: 90 }, (_, i) => at(i * 0.47)), times: Array.from({ length: 60 }, (_, i) => [i * 17.3, ghost.timeAtArc(i * 17.3)]), car: poses, opacity }; }
  { const v = createVehicle(road, STAGES[id]), q = v.state; v.placeOnRoad(300); const inside = createCarRig(); const cockpit = createCockpit(inside.car); cockpit.setVisible(true); s.cockpit = [];
    for (let i = 0; i < 300; i++) { const c = driveAlongRoad(road, q); const handbrake = i > 200 && i < 260 ? 1 : 0; v.update(D, { ...c, handbrake }, []); inside.update(q, new Vector3(3, 4, 5), false); cockpit.update({ state: q, delta: D, handbrake }); if (i % 60 !== 59) continue;
      const scene = describe(inside.root); let readout: number[] = []; inside.root.traverse((o: any) => { const u = o.material?.hooks?.uniforms; if (u && 'gear' in u) readout = [u.gear, u.speed, u.revs, u.lights]; }); s.cockpit.push({ scene, readout }); } }
  { const v = createVehicle(road, STAGES[id]), q = v.state; const unseeded = Math.random; Math.random = randomFrom(7);
    const spray = createSpray({ sunDirection: new Vector3(0, 1, 0), spray: STAGES[id].spray }); const at = new Vector3(3, 4, 5); s.spray = [];
    for (let i = 0; i < 900; i++) { v.update(D, driveAlongRoad(road, q), []); if (i === 600) { spray.shift(new Vector3(-20, 1, -30)); at.set(23, 3, 35); }
      spray.update({ state: q, delta: D, origin: at, halfWidth: road.locate(q.x, q.z).row.halfWidth, camera: new Vector3(q.x - at.x, q.y - at.y + 2, q.z - at.z - 6), pixelScale: 900 });
      if (i % 150 === 149) s.spray.push(spray.objects.map((p) => Object.fromEntries(['position', 'size', 'opacity', 'ground'].map((k) => [k, attr(p.geometry.attributes[k])])))); }
    Math.random = unseeded; }
  s.cameras = {};
  for (const view of ['chase', 'far', 'bonnet', 'driver', 'trackside', 'orbit'] as const) { const v = createVehicle(road, STAGES[id]), q = v.state; const chase = createChaseCamera(road); chase.camera.aspect = 16 / 9; const list: any[] = []; for (let i = 0; i < 600; i++) { v.update(D, driveAlongRoad(road, q), []); chase.update({ state: q, delta: D, origin: new Vector3(3, 4, 5), view }); if (i % 60 === 59) list.push([...chase.camera.position.toArray(), chase.camera.fov, ...chase.camera.view.elements, ...chase.camera.projection.elements]); } s.cameras[view] = list; }
  const rig = createCarRig(); { const v = createVehicle(road, STAGES[id]), q = v.state; const poses: any[] = []; for (let i = 0; i < 600; i++) { const ctl = driveAlongRoad(road, q); v.update(D, ctl, []); rig.update(q, new Vector3(3, 4, 5), ctl.brake > 0.1); if (i % 60 === 59) { rig.root.updateWorld(null, false); const m: number[][] = []; rig.root.traverse((o: any) => { if (o.material) m.push(o.matrixWorld.elements); }); poses.push(m); } } s.poses = poses; }
  const sky = await createSky(STAGES[id].sky); sky.followShadows(new Vector3(12.3, 4.5, 678.9)); s.sky = [...sky.sky.sun.direction.toArray(), ...sky.sky.sun.target.toArray(), sky.sky.rotation];
  const material = createMaterial({}); const plants = id === 'sand' ? createDesert(road) : await createForest(road, id === 'snow' ? { snowfall: 420, foliage: new Color(1, 1, 1) } : { snowfall: 0, foliage: new Color(1.15, 1.6, 0.95) }); const scenery = await createScenery(road, id, { time: 0 });
  const chunkAt = (arc: number) => Math.floor(road.zAtArc(arc) / 40);
  const sights = [road.finishArc - 25, road.finishArc, road.finishArc + 12, road.finishArc + 30, ...road.jumps.flatMap(({ lip, ramp }) => [lip - ramp - 30, lip + 5]), ...road.chicanes.map(([entry]) => entry.end), ...road.rails.slice(0, 4).map(({ start }) => start + 2)];
  const herds = Array.from({ length: 100 }, (_, i) => i + 2).filter((index) => { let animals = 0; scenery.createSceneryChunk(index).group.traverse((o: any) => { if (JSON.stringify(o.material?.hooks ?? '', (key, value) => (key === 'uniforms' ? undefined : value)).includes('ahead')) animals += o.matrices?.length ?? 0; }); return animals > 0; });
  console.log(id, 'herds in chunks', herds.join(' '));
  s.chunks = [...new Set([...CHUNKS, ...sights.map(chunkAt), ...herds.slice(0, 3)])].map((index) => { const p = plants.createChunk(index); const g = scenery.createSceneryChunk(index); p.setDistance(100); g.setDistance(index % 2 ? 100 : 30); const flat = (l: any[]) => l.map((t) => [t.x, t.z, t.radius]); return { index, terrain: describe(createTerrainChunk(road, index, material)), plants: describe(p.group), roadside: describe(createRoadsideChunk(road, index, id).group), scenery: describe(g.group), colliders: flat([...p.colliders, ...g.colliders]) }; });
  console.log(id, 'finish', frames / 60, 'off', off, 'road', road.finishArc);
}
golden.geometries = geometries;
const slim = (key: string, value: any) => typeof value === 'number' && !Number.isInteger(value) ? +value.toPrecision(10) : value;
await Bun.write(out, JSON.stringify(golden, slim));
console.log(geometries.length, 'geometries');
