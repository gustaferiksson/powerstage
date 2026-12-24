import { createFullscreenPass } from './fullscreen';
import type { GpuTexture } from './material';
import type { createProgramFactory } from './program';
import type { Texture } from './texture';

const SIZE = 512;
const SPECULAR_LEVELS = 6;
const FACES = [
  [0, 0, -1, 0, -1, 0, 1, 0, 0],
  [0, 0, 1, 0, -1, 0, -1, 0, 0],
  [1, 0, 0, 0, 0, 1, 0, 1, 0],
  [1, 0, 0, 0, 0, -1, 0, -1, 0],
  [1, 0, 0, 0, -1, 0, 0, 0, 1],
  [-1, 0, 0, 0, -1, 0, 0, 0, -1],
];

export const samplePanorama = `
  uniform sampler2D panorama;
  uniform float rotation;
  vec3 panoramaAt( vec3 direction, float level ) {
    float turn = ( atan( direction.z, direction.x ) + rotation ) / 6.283185307 + 0.5;
    float rise = asin( clamp( direction.y, - 1.0, 1.0 ) ) / 3.141592654 + 0.5;
    return textureLod( panorama, vec2( turn, rise ), level ).rgb;
  }`;

const filterShader = `
  #define PI 3.141592654
  uniform mat3 face;
  uniform float roughness;
  uniform float isDiffuse;
  varying vec2 vUv;
  ${samplePanorama}

  void main() {
    vec3 normal = normalize( face * vec3( vUv * 2.0 - 1.0, 1.0 ) );
    if ( roughness == 0.0 ) {
      gl_FragColor = vec4( panoramaAt( normal, 0.0 ), 1.0 );
      return;
    }
    vec3 side = normalize( cross( abs( normal.y ) < 0.99 ? vec3( 0.0, 1.0, 0.0 ) : vec3( 1.0, 0.0, 0.0 ), normal ) );
    vec3 over = cross( normal, side );
    vec2 size = vec2( textureSize( panorama, 0 ) );
    float a2 = pow( roughness, 4.0 );
    vec4 sum = vec4( 0.0 );
    const int COUNT = 256;
    for ( int index = 0; index < COUNT; index ++ ) {
      uint bits = uint( index );
      bits = ( bits << 16u ) | ( bits >> 16u );
      bits = ( ( bits & 0x55555555u ) << 1u ) | ( ( bits & 0xAAAAAAAAu ) >> 1u );
      bits = ( ( bits & 0x33333333u ) << 2u ) | ( ( bits & 0xCCCCCCCCu ) >> 2u );
      bits = ( ( bits & 0x0F0F0F0Fu ) << 4u ) | ( ( bits & 0xF0F0F0F0u ) >> 4u );
      bits = ( ( bits & 0x00FF00FFu ) << 8u ) | ( ( bits & 0xFF00FF00u ) >> 8u );
      float height = ( float( index ) + 0.5 ) / float( COUNT );
      float turn = float( bits ) * 2.3283064365386963e-10 * 2.0 * PI;
      float cosine = isDiffuse > 0.5 ? sqrt( 1.0 - height ) : sqrt( ( 1.0 - height ) / ( 1.0 + ( a2 - 1.0 ) * height ) );
      float sine = sqrt( 1.0 - cosine * cosine );
      vec3 sampled = side * cos( turn ) * sine + over * sin( turn ) * sine + normal * cosine;
      vec3 light = isDiffuse > 0.5 ? sampled : reflect( - normal, sampled );
      float weight = isDiffuse > 0.5 ? 1.0 : max( dot( normal, light ), 0.0 );
      if ( weight <= 0.0 ) continue;
      float spread = cosine * cosine * ( a2 - 1.0 ) + 1.0;
      float density = isDiffuse > 0.5 ? cosine / PI : a2 / ( PI * spread * spread ) / 4.0;
      float level = 0.5 * log2( size.x * size.y / ( 4.0 * PI * float( COUNT ) * max( density, 1e-4 ) ) ) + 1.0;
      sum += vec4( panoramaAt( light, max( level, 0.0 ) ), 1.0 ) * weight;
    }
    gl_FragColor = vec4( sum.rgb / sum.a, 1.0 );
  }`;

export const filterEnvironment = (
  gl: WebGL2RenderingContext,
  build: ReturnType<typeof createProgramFactory>,
  source: { panorama: Texture; rotation: number },
): GpuTexture => {
  const draw = createFullscreenPass(gl, build, filterShader);
  const handle = gl.createTexture();
  const framebuffer = gl.createFramebuffer();
  gl.bindTexture(gl.TEXTURE_CUBE_MAP, handle);
  gl.texStorage2D(gl.TEXTURE_CUBE_MAP, SPECULAR_LEVELS + 1, gl.RGBA16F, SIZE, SIZE);
  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MAG_FILTER, gl.LINEAR);

  for (let level = 0; level <= SPECULAR_LEVELS; level++) {
    const size = SIZE >> level;
    const isDiffuse = level === SPECULAR_LEVELS ? 1 : 0;
    FACES.forEach((face, side) => {
      gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_CUBE_MAP_POSITIVE_X + side, handle, level);
      draw({ ...source, face, isDiffuse, roughness: Math.min(1, level / (SPECULAR_LEVELS - 1)) }, { framebuffer, width: size, height: size });
    });
  }
  gl.deleteFramebuffer(framebuffer);
  return { target: gl.TEXTURE_CUBE_MAP, handle };
};
