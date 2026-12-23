import asphaltColorUrl from './assets/asphalt-color.webp';
import asphaltNormalUrl from './assets/asphalt-normal.webp';
import grassColorUrl from './assets/grass-color.webp';
import grassNormalUrl from './assets/grass-normal.webp';
import sandColorUrl from './assets/sand-color.webp';
import sandNormalUrl from './assets/sand-normal.webp';
import snowColorUrl from './assets/snow-color.webp';
import snowNormalUrl from './assets/snow-normal.webp';
import { createMaterial } from './engine/material';
import { loadImage, Texture } from './engine/texture';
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
        diffuseColor.rgb = min( mix( mix( freshSnow, roadSnow, packed ), ice, iceAmount * 0.92 ), vec3( 0.95 ) );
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
        diffuseColor.rgb = min( mix( dune, mix( track, dune * 0.92, drifted * 0.7 ), packed ), vec3( 0.9 ) );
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

const TARMAC = {
  albedo: `
        float away = abs( vRoadOffset );
        vec3 fine = texture2D( groundColor, vGround / 1.4 ).rgb / 0.19;
        float middling = texture2D( groundColor, vGround / 6.1, 2.0 ).r / 0.19;
        float broad = texture2D( groundColor, vGround / 23.0, 4.0 ).r / 0.19;
        float ragged = middling - 1.0;
        packed = 1.0 - smoothstep( 3.66, 3.72, away + ragged * 0.16 );

        float side = vRoadOffset < 0.0 ? - 1.0 : 1.0;
        vec3 dice = hash3( vec2( floor( vRoadAlong / 19.0 ), side + 3.0 ) );
        vec2 reach = vec2( 0.4 + dice.y * 0.6, 0.5 + dice.z * 2.2 );
        vec2 inset = reach - abs( vec2( vRoadOffset - side * 1.75, mod( vRoadAlong, 19.0 ) - 5.0 - dice.x * 9.0 ) );
        float blur = fwidth( away ) + 0.006;
        float mended = step( 0.72, fract( dice.x * 7.0 ) );
        float patched = mended * smoothstep( 0.0, blur, min( inset.x, inset.y ) );
        float seam = mended * smoothstep( 0.02 + blur, 0.01, abs( min( inset.x, inset.y ) ) ) * min( 1.0, 0.04 / blur );
        vec3 asphalt = vec3( 0.128, 0.13, 0.134 ) * mix( vec3( 1.0 ), fine, 0.7 ) * mix( 1.0, broad, 0.45 ) * mix( 1.0, middling, 0.15 );
        asphalt *= mix( 1.0, 0.7, patched ) * mix( 1.0, 0.5, seam );

        float dash = step( mod( vRoadAlong, 9.0 ), 3.0 );
        vec2 stripes = clamp( ( vec2( 0.06, 0.055 ) - abs( vec2( away - 3.4, vRoadOffset ) ) ) / blur + 0.5, 0.0, 1.0 ) * min( 1.0, 0.11 / blur );
        float paint = max( stripes.x, stripes.y * dash * ( 1.0 - patched ) ) * smoothstep( 0.35, 0.75, fine.g * 0.5 + middling * 0.5 ) * 0.88;
        asphalt = mix( asphalt, vec3( 0.56, 0.56, 0.53 ), paint );
        float dirt = smoothstep( 2.7, 3.8, away + ragged * 1.3 );
        asphalt = mix( asphalt, vec3( 0.2, 0.17, 0.125 ) * fine, dirt * 0.42 );

        vec3 blades = texture2D( grassColor, vGround / 1.6 ).rgb;
        vec3 tufts = texture2D( grassColor, vGround / 11.0 ).rgb;
        float meadow = texture2D( grassColor, vGround / 60.0 ).g / 0.155;
        vec3 grass = mix( blades, tufts, 0.4 ) * mix( vec3( 0.6, 0.76, 0.66 ), vec3( 0.96, 0.9, 0.78 ), clamp( meadow * 1.5 - 1.0, 0.0, 1.0 ) );
        vec3 gravel = vec3( 0.25, 0.22, 0.175 ) * mix( vec3( 1.0 ), fine, 1.2 );
        vec3 verge = mix( gravel, grass, smoothstep( 3.85, 4.5, away + ( tufts.g / 0.155 - 1.0 ) * 0.7 + ragged ) );
        diffuseColor.rgb = mix( verge, asphalt, packed );
      `,
  roughness: `
        roughnessFactor = mix( 0.95, 0.84, packed );
      `,
  normal: `
        vec2 grit = ( texture2D( groundNormal, vGround / 1.4 ).xy - 0.5 ) * 1.1;
        vec2 turf = ( texture2D( grassNormal, vGround / 1.6 ).xy - 0.5 ) * 1.2 + ( texture2D( grassNormal, vGround / 11.0 ).xy - 0.5 ) * 0.9;
        vec2 bump = mix( turf, grit, packed );
        normal = normalize( normal + ( viewMatrix * vec4( bump.x, 0.0, bump.y, 0.0 ) ).xyz * 0.6 );
      `,
  light: '',
};

const GROUNDS = {
  snow: { textures: { groundColor: snowColorUrl, groundNormal: snowNormalUrl }, shader: SNOW },
  sand: { textures: { groundColor: sandColorUrl, groundNormal: sandNormalUrl }, shader: SAND },
  tarmac: { textures: { groundColor: asphaltColorUrl, groundNormal: asphaltNormalUrl, grassColor: grassColorUrl, grassNormal: grassNormalUrl }, shader: TARMAC },
};

export const createGroundMaterial = async (stage: StageId, anisotropy: number) => {
  const { textures, shader } = GROUNDS[stage];
  const loading = Object.entries(textures).map(async ([name, url]): Promise<[string, Texture]> => {
    const image = await loadImage(url);
    return [name, new Texture(image, { isSrgb: name.endsWith('Color'), isRepeating: true, anisotropy })];
  });
  const samplers = await Promise.all(loading);

  return createMaterial({
    roughness: 0.85,
    hooks: {
      ...shader,
      uniforms: Object.fromEntries(samplers),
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
        ${samplers.map(([name]) => `uniform sampler2D ${name};`).join(' ')}
        varying float vRoadOffset;
        varying float vRoadAlong;
        varying vec2 vGround;
        float packed;
        float iceAmount;
        vec3 hash3( vec2 p ) {
          vec3 q = vec3( dot( p, vec2( 127.1, 311.7 ) ), dot( p, vec2( 269.5, 183.3 ) ), dot( p, vec2( 419.2, 371.9 ) ) );
          return fract( sin( q ) * 43758.5453 );
        }`,
    },
  });
};
