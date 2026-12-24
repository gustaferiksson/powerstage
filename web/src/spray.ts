import { BufferAttribute, BufferGeometry } from './engine/geometry';
import type { PointsMaterial } from './engine/material';
import { Vector3 } from './engine/math';
import { Points } from './engine/scene';
import { Texture } from './engine/texture';
import type { VehicleState } from './physics';
import type { StageDefinition } from './stages';

const SPRAY_COUNT = 6000;
const FLAKE_COUNT = 1400;
const FLAKE_BOX = 36;

const vertexShader = `
  attribute vec3 position;
  attribute float size;
  attribute float opacity;
  attribute float ground;
  uniform mat4 modelMatrix;
  uniform mat4 viewMatrix;
  uniform mat4 projectionMatrix;
  uniform float pixelScale;
  varying float vOpacity;
  varying vec3 vView;
  varying float vSpin;
  varying float vLift;
  varying float vSize;
  void main() {
    vLift = position.y - ground;
    vSize = size;
    vSpin = float( gl_VertexID ) * 2.4;
    vec4 viewPosition = viewMatrix * modelMatrix * vec4( position, 1.0 );
    vOpacity = opacity * smoothstep( 0.4, 1.6, - viewPosition.z );
    vView = transpose( mat3( viewMatrix ) ) * viewPosition.xyz;
    gl_PointSize = min( size * pixelScale / max( 0.1, - viewPosition.z ), 420.0 );
    gl_Position = projectionMatrix * viewPosition;
    vec4 nearer = projectionMatrix * vec4( viewPosition.xy, viewPosition.z + min( size * 0.4, - viewPosition.z * 0.2 ), 1.0 );
    gl_Position.z = nearer.z / nearer.w * gl_Position.w;
  }`;

const fragmentShader = `
  uniform vec3 sunDirection;
  uniform vec3 shade;
  uniform vec3 sunlit;
  uniform sampler2D puff;
  varying float vSpin;
  varying float vLift;
  varying float vSize;
  varying float vOpacity;
  varying vec3 vView;
  void main() {
    vec2 centre = gl_PointCoord - 0.5;
    vec2 turned = mat2( cos( vSpin ), sin( vSpin ), - sin( vSpin ), cos( vSpin ) ) * centre + 0.5;
    float alpha = texture2D( puff, turned ).a * vOpacity * smoothstep( 0.5, 0.3, length( centre ) );
    alpha *= smoothstep( - 0.05, 0.12 + vSize * 0.3, vLift - centre.y * vSize );
    if ( alpha < 0.004 ) discard;
    float backlight = pow( max( dot( normalize( vView ), sunDirection ), 0.0 ), 4.0 );
    vec3 light = shade + sunlit * ( 0.5 + 1.5 * backlight );
    gl_FragColor = vec4( light, alpha );
  }`;

const paintPuff = () => {
  const canvas = document.createElement('canvas');
  canvas.width = 256;
  canvas.height = 256;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  for (let blob = 0; blob < 260; blob++) {
    const angle = Math.random() * Math.PI * 2;
    const reach = Math.random() ** 0.8 * 88;
    const x = 128 + Math.cos(angle) * reach;
    const y = 128 + Math.sin(angle) * reach;
    const radius = 5 + Math.random() * 34;
    const gradient = context.createRadialGradient(x, y, 0, x, y, radius);
    gradient.addColorStop(0, `rgba(255,255,255,${0.04 + 2.2 / (radius + 8)})`);
    gradient.addColorStop(1, 'rgba(255,255,255,0)');
    context.fillStyle = gradient;
    context.fillRect(0, 0, 256, 256);
  }
  return new Texture(canvas);
};
const puff = paintPuff();

type SprayLook = { sunDirection: Vector3; spray: StageDefinition['spray'] };

const createParticles = (count: number, { sunDirection, spray }: SprayLook) => {
  const geometry = new BufferGeometry();
  const position = new BufferAttribute(new Float32Array(count * 3), 3).makeDynamic();
  const size = new BufferAttribute(new Float32Array(count), 1).makeDynamic();
  const opacity = new BufferAttribute(new Float32Array(count), 1).makeDynamic();
  const ground = new BufferAttribute(new Float32Array(count).fill(-1e6), 1).makeDynamic();
  geometry.setAttribute('ground', ground);
  geometry.setAttribute('position', position);
  geometry.setAttribute('size', size);
  geometry.setAttribute('opacity', opacity);
  const material = { kind: 'points', vertexShader, fragmentShader, uniforms: { sunDirection, shade: spray.shade, sunlit: spray.sunlit, pixelScale: 900, puff } } satisfies PointsMaterial;
  const points = new Points(geometry, material);
  return { points, position, ground, size, opacity, material };
};

export const createSpray = (look: SprayLook) => {
  const spray = createParticles(SPRAY_COUNT, look);
  const flakes = createParticles(FLAKE_COUNT, look);
  const velocities = new Float32Array(SPRAY_COUNT * 3);
  const ages = new Float32Array(SPRAY_COUNT).fill(1);
  const lifetimes = new Float32Array(SPRAY_COUNT).fill(1);
  const startSizes = new Float32Array(SPRAY_COUNT);
  const strengths = new Float32Array(SPRAY_COUNT);
  const debts = [0, 0, 0, 0];
  let next = 0;

  for (let flake = 0; flake < FLAKE_COUNT; flake++) {
    flakes.position.setXYZ(flake, (Math.random() - 0.5) * FLAKE_BOX, (Math.random() - 0.5) * FLAKE_BOX, (Math.random() - 0.5) * FLAKE_BOX);
    flakes.size.setX(flake, 0.018 + Math.random() * 0.03);
    flakes.opacity.setX(flake, (0.35 + Math.random() * 0.5) * look.spray.floating);
  }

  const emit = (options: { state: VehicleState; delta: number; origin: Vector3; halfWidth: number }) => {
    const { state, delta, origin, halfWidth } = options;
    const speed = Math.hypot(state.velocityX, state.velocityZ);
    const isInBank = Math.abs(state.offset) > halfWidth - 0.6;
    state.wheels.forEach((wheel, index) => {
      if (wheel.load <= 0 || (speed < 1.5 && wheel.slip < 0.2)) return;
      const amount = Math.min(1, speed / 32) * look.spray.rolling + Math.max(0, wheel.slip - look.spray.fromSlip) * 1.1 + (isInBank ? Math.min(1.2, speed / 14) * look.spray.bank : 0);
      debts[index] += amount * delta * (wheel.isFront ? 420 : 900);
      while (debts[index] >= 1) {
        debts[index] -= 1;
        const particle = next;
        next = (next + 1) % SPRAY_COUNT;
        const isCloud = Math.random() < look.spray.clouds;
        const outward = Math.sign(wheel.left) * (0.4 + Math.random() * 1.5) * (0.5 + amount);
        const throwBack = 0.12 + Math.random() * 0.5;
        spray.position.setXYZ(
          particle,
          wheel.x - origin.x + (Math.random() - 0.5) * 0.4,
          wheel.ground - origin.y + 0.06,
          wheel.z - origin.z + (Math.random() - 0.5) * 0.3,
        );
        spray.ground.setX(particle, wheel.ground - origin.y);
        velocities[particle * 3] = state.velocityX * throwBack + Math.cos(state.yaw) * outward;
        velocities[particle * 3 + 1] = (0.5 + Math.random() * (isCloud ? 1.9 : 3.6)) * (0.45 + amount * 0.75);
        velocities[particle * 3 + 2] = state.velocityZ * throwBack - Math.sin(state.yaw) * outward;
        ages[particle] = 0;
        lifetimes[particle] = isCloud ? 1.1 + Math.random() * 1.5 : 0.35 + Math.random() * 0.5;
        startSizes[particle] = isCloud ? 0.7 + Math.random() * 0.8 : 0.018 + Math.random() ** 2 * 0.05;
        strengths[particle] = (isCloud ? 0.21 : 0.7) * Math.min(1, 0.35 + amount * 0.6);
      }
    });
  };

  const update = (options: { state: VehicleState; delta: number; origin: Vector3; halfWidth: number; camera: Vector3; pixelScale: number }) => {
    const { delta, camera, pixelScale } = options;
    emit(options);
    for (let particle = 0; particle < SPRAY_COUNT; particle++) {
      const life = lifetimes[particle];
      if (ages[particle] >= life) {
        spray.opacity.setX(particle, 0);
        continue;
      }
      ages[particle] += delta;
      const progress = Math.min(1, ages[particle] / life);
      const drag = Math.exp(-delta * (life > 1 ? 2.6 : 0.9));
      const gravity = life > 1 ? 1.1 : 8;
      velocities[particle * 3] *= drag;
      velocities[particle * 3 + 1] = velocities[particle * 3 + 1] * drag - gravity * delta;
      velocities[particle * 3 + 2] *= drag;
      spray.position.setXYZ(
        particle,
        spray.position.getX(particle) + velocities[particle * 3] * delta,
        spray.position.getY(particle) + velocities[particle * 3 + 1] * delta,
        spray.position.getZ(particle) + velocities[particle * 3 + 2] * delta,
      );
      const growth = life > 1 ? 1 + progress * 4.2 : 1;
      spray.size.setX(particle, startSizes[particle] * growth);
      spray.opacity.setX(particle, strengths[particle] * (1 - progress) ** 1.4);
    }

    const half = FLAKE_BOX / 2;
    for (let flake = 0; flake < FLAKE_COUNT; flake++) {
      const x = flakes.position.getX(flake) + (0.5 + Math.sin(flake) * 0.3) * delta;
      const y = flakes.position.getY(flake) - (0.7 + (flake % 7) * 0.07) * delta;
      const z = flakes.position.getZ(flake) + Math.cos(flake * 1.7) * 0.35 * delta;
      flakes.position.setXYZ(
        flake,
        camera.x + ((((x - camera.x + half) % FLAKE_BOX) + FLAKE_BOX) % FLAKE_BOX) - half,
        camera.y + ((((y - camera.y + half) % FLAKE_BOX) + FLAKE_BOX) % FLAKE_BOX) - half,
        camera.z + ((((z - camera.z + half) % FLAKE_BOX) + FLAKE_BOX) % FLAKE_BOX) - half,
      );
    }

    spray.ground.needsUpdate = true;
    for (const { position, size, opacity, material } of [spray, flakes]) {
      position.needsUpdate = true;
      size.needsUpdate = true;
      opacity.needsUpdate = true;
      material.uniforms.pixelScale = pixelScale;
    }
  };

  const shift = (offset: Vector3) => {
    spray.points.geometry.translate(offset.x, offset.y, offset.z);
    for (let particle = 0; particle < SPRAY_COUNT; particle++) spray.ground.setX(particle, spray.ground.getX(particle) + offset.y);
    flakes.points.geometry.translate(offset.x, offset.y, offset.z);
  };

  return { objects: [spray.points, flakes.points], update, shift };
};
