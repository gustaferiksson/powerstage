import { createPlane } from '../engine/geometry';
import { createMaterial } from '../engine/material';
import { Mesh } from '../engine/scene';
import { Texture } from '../engine/texture';
import type { VehicleState } from '../physics';

const FIRST_LIGHT_RPM = 5600;
const SHIFT_RPM = 8100;

const paintDigits = () => {
  const canvas = document.createElement('canvas');
  canvas.width = 640;
  canvas.height = 96;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('2D canvas is unavailable');
  context.fillStyle = '#000';
  context.fillRect(0, 0, 640, 96);
  context.font = '700 100px "Helvetica Neue", Arial, sans-serif';
  context.textAlign = 'center';
  context.textBaseline = 'alphabetic';
  context.fillStyle = '#fff';
  for (let digit = 0; digit < 10; digit++) context.fillText(String(digit), digit * 64 + 32, 84);
  return new Texture(canvas);
};

const declarations = `
  uniform float gear;
  uniform float speed;
  uniform float revs;
  uniform float lights;

  float digitAt( vec2 corner, vec2 size, float digit ) {
    vec2 cell = ( vMapUv - corner ) / size;
    vec2 texels = fwidth( vMapUv ) / size * vec2( 64.0, 96.0 );
    if ( any( lessThan( cell, vec2( 0.0 ) ) ) || any( greaterThan( cell, vec2( 1.0 ) ) ) ) return 0.0;
    return textureLod( map, vec2( ( digit + cell.x ) / 10.0, cell.y ), log2( max( 1.0, max( texels.x, texels.y ) ) ) ).r;
  }

  float numberAt( vec2 corner, vec2 size, float value ) {
    float ink = 0.0;
    for ( int place = 0; place < 4; place ++ ) {
      float unit = pow( 10.0, float( place ) );
      if ( place > 0 && value < unit ) break;
      ink += digitAt( corner - vec2( size.x * float( place ), 0.0 ), size, mod( floor( value / unit + 0.001 ), 10.0 ) );
    }
    return ink;
  }`;

const albedo = `
  vec3 screen = vec3( 0.006, 0.008, 0.011 );
  float column = vMapUv.x * 12.0;
  if ( vMapUv.y > 0.84 ) {
    float spot = 1.0 - smoothstep( 0.26, 0.34, length( ( vec2( fract( column ), ( vMapUv.y - 0.84 ) / 0.16 ) - 0.5 ) * vec2( 1.0, 0.95 ) ) );
    float index = floor( column );
    vec3 hue = index < 5.0 ? vec3( 0.05, 1.0, 0.12 ) : index < 9.0 ? vec3( 1.0, 0.05, 0.02 ) : vec3( 0.08, 0.2, 1.0 );
    screen += hue * spot * ( index < lights ? 1.7 : 0.025 );
  } else {
    screen += vec3( 1.5 ) * digitAt( vec2( 0.385, 0.07 ), vec2( 0.23, 0.68 ), gear );
    screen += vec3( 1.2, 1.25, 1.3 ) * numberAt( vec2( 0.855, 0.27 ), vec2( 0.1, 0.32 ), speed );
    screen += vec3( 1.3, 0.75, 0.08 ) * numberAt( vec2( 0.265, 0.33 ), vec2( 0.075, 0.24 ), revs );
    float bar = step( 0.12, vMapUv.y ) * step( vMapUv.y, 0.17 ) * step( abs( abs( vMapUv.x - 0.5 ) - 0.31 ), 0.145 );
    screen += vec3( 0.1, 0.35, 0.5 ) * bar;
  }
  diffuseColor.rgb = screen;`;

export const createDisplay = () => {
  const uniforms = { gear: 1, speed: 0, revs: 0, lights: 0 };
  const material = createMaterial({ map: paintDigits(), isUnlit: true, hooks: { uniforms, declarations, albedo } });
  const mesh = new Mesh(createPlane({ width: 0.182, height: 0.09 }).rotateY(Math.PI), material);

  const update = (state: VehicleState, clock: number) => {
    const isFlashing = state.rpm > SHIFT_RPM && Math.floor(clock * 14) % 2 === 0;
    const lit = Math.ceil((12 * (state.rpm - FIRST_LIGHT_RPM)) / (SHIFT_RPM - FIRST_LIGHT_RPM));
    uniforms.gear = state.gear;
    uniforms.speed = Math.round(Math.abs(state.forwardSpeed) * 3.6);
    uniforms.revs = Math.round(state.rpm / 100) * 100;
    uniforms.lights = isFlashing ? 0 : lit;
  };

  return { mesh, update };
};
