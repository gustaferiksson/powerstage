import sandColorUrl from './assets/sand-color.webp';
import sandNormalUrl from './assets/sand-normal.webp';
import snowColorUrl from './assets/snow-color.webp';
import snowNormalUrl from './assets/snow-normal.webp';
import { createMaterial } from './engine/material';
import { loadImage, Texture } from './engine/texture';
import type { Clock } from './scenery/sculpt';
import type { StageId } from './stages';

const SNOW = {
  albedo: `
        float away = abs( vRoadOffset );
        float wobble = texture2D( groundColor, vGround / 24.0 ).r;
        packed = 1.0 - smoothstep( 3.2, 4.0, away + ( wobble - 0.45 ) * 1.6 );
        float streaks = texture2D( groundColor, vec2( vRoadOffset / 1.7, vRoadAlong / 40.0 ) ).r;
        float streaksFine = texture2D( groundColor, vec2( vRoadOffset / 0.55, vRoadAlong / 15.0 ) ).r;
        iceAmount = packed * clamp( ( 0.45 - streaks ) * 2.2, 0.0, 1.0 );
        vec3 fine = texture2D( groundColor, vGround / 3.0 ).rgb;
        vec3 broad = texture2D( groundColor, vGround / 20.0 ).rgb;
        float detail = ( fine.g * 0.6 + broad.g * 0.4 ) / 0.42;
        vec3 freshSnow = vec3( 0.86, 0.89, 0.93 ) * mix( 1.0, detail, 0.35 );
        vec3 roadSnow = vec3( 0.74, 0.78, 0.84 ) * mix( 1.0, ( streaks * 0.5 + streaksFine * 0.5 ) / 0.42, 0.6 );
        vec3 ice = vec3( 0.36, 0.43, 0.52 ) * mix( 1.0, streaksFine / 0.42, 0.7 );
        float powder = smoothstep( 0.392, 0.425, blowing( 7.0 ) );
        iceAmount *= 1.0 - powder * 0.7;
        diffuseColor.rgb = min( mix( mix( mix( freshSnow, roadSnow, packed ), ice, iceAmount * 0.92 ), vec3( 0.9, 0.92, 0.95 ), powder * 0.85 ), vec3( 0.95 ) );
      `,
  roughness: `
        roughnessFactor = mix( mix( 0.9, 0.68, packed ), 0.3, iceAmount * 0.8 );
      `,
  normal: `
        vec2 bump = ( texture2D( groundNormal, vGround / 3.0 ).xy - 0.5 ) * 1.5
          + ( texture2D( groundNormal, vGround / 0.75 ).xy - 0.5 ) * 0.7
          + ( texture2D( groundNormal, vGround / 20.0 ).xy - 0.5 ) * 1.1;
        vec2 streakBump = ( texture2D( groundNormal, vec2( vRoadOffset / 1.1, vRoadAlong / 11.0 ) ).xy - 0.5 ) * vec2( 2.4, 0.35 );
        bump = mix( bump, streakBump + bump * 0.35, packed );
        normal = normalize( normal + ( viewMatrix * vec4( bump.x, 0.0, bump.y, 0.0 ) ).xyz * 0.62 );
      `,
  light: `
        float nearness = 1.0 - smoothstep( 4.0, 26.0, length( vViewPosition ) );
        if ( nearness > 0.0 ) {
          vec3 crystal = hash3( floor( vGround * 240.0 ) );
          vec3 facet = normalize( crystal - 0.5 + normal * 0.6 );
          float glint = pow( max( dot( facet, normalize( normalize( vViewPosition ) + sunDirection ) ), 0.0 ), 260.0 );
          outgoingLight += directDiffuse * glint * 22.0 * nearness * ( 1.0 - packed * 0.7 );
        }
      `,
};

const SAND = {
  albedo: `
        float away = abs( vRoadOffset );
        float wobble = texture2D( groundColor, vGround / 24.0 ).g / 0.18;
        packed = 1.0 - smoothstep( 3.0, 4.3, away + ( wobble - 1.0 ) * 1.4 );
        vec3 fine = texture2D( groundColor, vGround / 2.4 ).rgb;
        vec3 broad = texture2D( groundColor, vGround / 20.0 ).rgb;
        float grain = ( fine.g * 0.6 + broad.g * 0.4 ) / 0.18;
        float streaks = texture2D( groundColor, vec2( vRoadOffset / 1.9, vRoadAlong / 40.0 ) ).g / 0.18;
        float drifted = packed * smoothstep( 0.95, 1.35, streaks * 0.6 + wobble * 0.4 );
        vec3 dune = vec3( 0.62, 0.385, 0.2 ) * mix( 1.0, grain, 0.35 );
        vec3 track = mix( fine, broad, 0.35 ) * vec3( 0.98, 1.0, 1.08 ) * mix( 1.0, streaks, 0.5 );
        float veil = smoothstep( 0.18, 0.24, blowing( 9.0 ) );
        diffuseColor.rgb = min( mix( mix( dune, mix( track, dune * 0.92, drifted * 0.7 ), packed ), vec3( 0.74, 0.5, 0.29 ), veil * 0.6 ), vec3( 0.9 ) );
      `,
  roughness: `
        roughnessFactor = mix( 0.95, 0.86, packed );
      `,
  normal: `
        vec2 bump = ( texture2D( groundNormal, vGround / 2.4 ).xy - 0.5 ) * 1.3
          + ( texture2D( groundNormal, vGround / 20.0 ).xy - 0.5 ) * 0.8;
        vec2 streakBump = ( texture2D( groundNormal, vec2( vRoadOffset / 1.3, vRoadAlong / 12.0 ) ).xy - 0.5 ) * vec2( 1.8, 0.4 );
        float swirl = texture2D( groundColor, vGround / 40.0 ).g * 26.0 + texture2D( groundColor, vGround / 12.0 ).g * 7.0;
        float ripple = sin( dot( vGround, vec2( 23.9808, 9.0059 ) ) + swirl );
        float rippleFade = ( 1.0 - packed ) * ( 1.0 - smoothstep( 7.0, 38.0, length( vViewPosition ) ) );
        bump = mix( bump, streakBump + bump * 0.6, packed ) + vec2( 0.94, 0.35 ) * ripple * 0.34 * rippleFade;
        normal = normalize( normal + ( viewMatrix * vec4( bump.x, 0.0, bump.y, 0.0 ) ).xyz * 0.6 );
      `,
  light: '',
};

const GROUNDS = {
  snow: { colorUrl: snowColorUrl, normalUrl: snowNormalUrl, shader: SNOW },
  sand: { colorUrl: sandColorUrl, normalUrl: sandNormalUrl, shader: SAND },
};

export const createGroundMaterial = async ({ stage, anisotropy, clock }: { stage: StageId; anisotropy: number; clock: Clock }) => {
  const { colorUrl, normalUrl, shader } = GROUNDS[stage];
  const [colorImage, normalImage] = await Promise.all([loadImage(colorUrl), loadImage(normalUrl)]);

  return createMaterial({
    roughness: 0.85,
    hooks: {
      ...shader,
      uniforms: {
        groundColor: new Texture(colorImage, { isSrgb: true, isRepeating: true, anisotropy }),
        groundNormal: new Texture(normalImage, { isRepeating: true, anisotropy }),
        get time() {
          return clock.time;
        },
      },
      vertexDeclarations: `
        attribute float roadOffset;
        attribute float roadAlong;
        attribute vec2 ground;
        varying float vRoadOffset;
        varying float vRoadAlong;
        varying vec2 vGround;`,
      vertex: `
        vRoadOffset = roadOffset;
        vRoadAlong = roadAlong;
        vGround = ground;`,
      declarations: `
        uniform sampler2D groundColor;
        uniform sampler2D groundNormal;
        uniform float time;
        varying float vRoadOffset;
        varying float vRoadAlong;
        varying vec2 vGround;
        float packed;
        float iceAmount;
        float blowing( float speed ) {
          float bend = sin( vGround.x * 0.2094395 - time ) * 0.12;
          float gust = sin( ( vGround.x - time * speed * 0.7 ) * 0.1047198 + 1.6 * sin( vGround.y * 0.1570796 ) );
          return texture2D( groundColor, vec2( ( vGround.x - time * speed ) / 24.0, vGround.y / 3.0 + bend ) ).g * ( 1.0 + 0.09 * gust );
        }
        vec3 hash3( vec2 p ) {
          vec3 q = vec3( dot( p, vec2( 127.1, 311.7 ) ), dot( p, vec2( 269.5, 183.3 ) ), dot( p, vec2( 419.2, 371.9 ) ) );
          return fract( sin( q ) * 43758.5453 );
        }`,
    },
  });
};
