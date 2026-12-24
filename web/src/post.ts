import type { PerspectiveCamera } from './engine/camera';
import { createFullscreenPass, type Target } from './engine/fullscreen';
import type { GpuTexture } from './engine/material';
import type { createRenderer } from './engine/renderer';
import type { Scene } from './engine/scene';

const BLOOM_KERNELS = [6, 10, 14, 18, 22];
const HIGHLIGHT_LIMIT = 9;
const MSAA_SAMPLES = 4;

const brightShader = `
  uniform sampler2D scene;
  varying vec2 vUv;
  void main() {
    vec3 color = clamp( texture( scene, vUv ).rgb, 0.0, ${HIGHLIGHT_LIMIT}.0 );
    float brightness = dot( color, vec3( 0.2126, 0.7152, 0.0722 ) );
    gl_FragColor = vec4( color * smoothstep( 2.2, 2.21, brightness ), 1.0 );
  }`;

const blurShader = (kernel: number) => {
  const sigma = kernel / 3;
  const weights = Array.from({ length: kernel }, (_, tap) => (0.39894 * Math.exp((-0.5 * tap * tap) / (sigma * sigma))) / sigma);
  const taps = weights.slice(1).map((weight, index) => `
    sum += ( texture( source, vUv + stride * ${index + 1}.0 ).rgb + texture( source, vUv - stride * ${index + 1}.0 ).rgb ) * ${weight.toFixed(6)};`);
  return `
    uniform sampler2D source;
    uniform vec2 stride;
    varying vec2 vUv;
    void main() {
      vec3 sum = texture( source, vUv ).rgb * ${weights[0].toFixed(6)};
      ${taps.join('')}
      gl_FragColor = vec4( sum, 1.0 );
    }`;
};

const filmShader = `
  uniform sampler2D scene;
  uniform sampler2D bloom0;
  uniform sampler2D bloom1;
  uniform sampler2D bloom2;
  uniform sampler2D bloom3;
  uniform sampler2D bloom4;
  uniform float exposure;
  uniform float speedBlur;
  uniform float time;
  uniform float aspect;
  varying vec2 vUv;

  vec3 filmCurve( vec3 color ) {
    const mat3 toFilm = mat3( 0.59719, 0.07600, 0.02840, 0.35458, 0.90834, 0.13383, 0.04823, 0.01566, 0.83777 );
    const mat3 toScreen = mat3( 1.60475, - 0.10208, - 0.00327, - 0.53108, 1.10813, - 0.07276, - 0.07367, - 0.00605, 1.07602 );
    vec3 light = toFilm * color * exposure / 0.6;
    vec3 curved = ( light * ( light + 0.0245786 ) - 0.000090537 ) / ( light * ( 0.983729 * light + 0.4329510 ) + 0.238081 );
    return clamp( toScreen * curved, 0.0, 1.0 );
  }

  void main() {
    vec2 fromCentre = vUv - vec2( 0.5, 0.52 );
    float radius = length( fromCentre * vec2( aspect, 1.0 ) );
    float blur = speedBlur * smoothstep( 0.28, 1.0, radius );
    float dither = fract( sin( dot( gl_FragCoord.xy + time, vec2( 12.9898, 78.233 ) ) ) * 43758.5453 );
    vec3 color = vec3( 0.0 );
    for ( int step = 0; step < 8; step ++ ) {
      float amount = ( float( step ) + dither ) / 8.0 * blur;
      color += clamp( texture( scene, vUv - fromCentre * amount ).rgb, 0.0, ${HIGHLIGHT_LIMIT}.0 );
    }
    vec3 bloom = texture( bloom0, vUv ).rgb * 0.44 + texture( bloom1, vUv ).rgb * 0.52 + texture( bloom2, vUv ).rgb * 0.6
      + texture( bloom3, vUv ).rgb * 0.68 + texture( bloom4, vUv ).rgb * 0.76;
    color = filmCurve( color / 8.0 + bloom * 0.48 );
    color = mix( 1.055 * pow( color, vec3( 0.41666 ) ) - 0.055, color * 12.92, vec3( lessThanEqual( color, vec3( 0.0031308 ) ) ) );
    color *= 1.0 - 0.3 * smoothstep( 0.45, 1.15, radius );
    gl_FragColor = vec4( color + ( dither - 0.5 ) * 0.022, 1.0 );
  }`;

const createColorTarget = (gl: WebGL2RenderingContext, width: number, height: number) => {
  const handle = gl.createTexture();
  const framebuffer = gl.createFramebuffer();
  gl.bindTexture(gl.TEXTURE_2D, handle);
  gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA16F, width, height);
  for (const filter of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, filter, gl.LINEAR);
  for (const wrap of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D, wrap, gl.CLAMP_TO_EDGE);
  gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer);
  gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, handle, 0);
  const texture: GpuTexture = { target: gl.TEXTURE_2D, handle };
  const dispose = () => {
    gl.deleteTexture(handle);
    gl.deleteFramebuffer(framebuffer);
  };
  return { texture, target: { framebuffer, width, height }, dispose };
};

const createMultisampledTarget = (gl: WebGL2RenderingContext, width: number, height: number) => {
  const framebuffer = gl.createFramebuffer();
  const color = gl.createRenderbuffer();
  const depth = gl.createRenderbuffer();
  gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer);
  gl.bindRenderbuffer(gl.RENDERBUFFER, color);
  gl.renderbufferStorageMultisample(gl.RENDERBUFFER, MSAA_SAMPLES, gl.RGBA16F, width, height);
  gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.RENDERBUFFER, color);
  gl.bindRenderbuffer(gl.RENDERBUFFER, depth);
  gl.renderbufferStorageMultisample(gl.RENDERBUFFER, MSAA_SAMPLES, gl.DEPTH_COMPONENT24, width, height);
  gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, depth);
  if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) throw new Error('Could not create the render target');
  const target: Target = { framebuffer, width, height };
  const dispose = () => {
    gl.deleteFramebuffer(framebuffer);
    gl.deleteRenderbuffer(color);
    gl.deleteRenderbuffer(depth);
  };
  return { target, dispose };
};

const createTargets = (gl: WebGL2RenderingContext, width: number, height: number) => {
  const scene = createMultisampledTarget(gl, width, height);
  const resolved = createColorTarget(gl, width, height);
  const sizes = BLOOM_KERNELS.map((_, level) => [Math.max(1, Math.round(width / 2 ** (level + 1))), Math.max(1, Math.round(height / 2 ** (level + 1)))]);
  const bright = createColorTarget(gl, sizes[0][0], sizes[0][1]);
  const levels = sizes.map(([x, y]) => ({ across: createColorTarget(gl, x, y), down: createColorTarget(gl, x, y) }));
  const dispose = () => {
    for (const target of [scene, resolved, bright, ...levels.flatMap(({ across, down }) => [across, down])]) target.dispose();
  };
  return { scene, resolved, bright, levels, dispose };
};

export const createPost = (renderer: ReturnType<typeof createRenderer>) => {
  const { gl, buildProgram } = renderer;
  const drawBright = createFullscreenPass(gl, buildProgram, brightShader);
  const drawBlurs = BLOOM_KERNELS.map((kernel) => createFullscreenPass(gl, buildProgram, blurShader(kernel)));
  const drawFilm = createFullscreenPass(gl, buildProgram, filmShader);
  let targets = createTargets(gl, 1, 1);
  let time = 0;

  const resize = (width: number, height: number) => {
    targets.dispose();
    targets = createTargets(gl, width, height);
  };

  const render = (options: { scene: Scene; camera: PerspectiveCamera; delta: number; speed: number; exposure: number }) => {
    const { resolved, bright, levels } = targets;
    const { width, height } = resolved.target;
    renderer.render({ scene: options.scene, camera: options.camera, target: targets.scene.target });
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, targets.scene.target.framebuffer);
    gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, resolved.target.framebuffer);
    gl.blitFramebuffer(0, 0, width, height, 0, 0, width, height, gl.COLOR_BUFFER_BIT, gl.NEAREST);
    gl.invalidateFramebuffer(gl.READ_FRAMEBUFFER, [gl.COLOR_ATTACHMENT0, gl.DEPTH_ATTACHMENT]);

    drawBright({ scene: resolved.texture }, bright.target);
    levels.forEach(({ across, down }, level) => {
      const source = level === 0 ? bright.texture : levels[level - 1].down.texture;
      drawBlurs[level]({ source, stride: [1 / across.target.width, 0] }, across.target);
      drawBlurs[level]({ source: across.texture, stride: [0, 1 / down.target.height] }, down.target);
    });

    time = (time + options.delta * 61) % 100;
    const [bloom0, bloom1, bloom2, bloom3, bloom4] = levels.map(({ down }) => down.texture);
    const speedBlur = Math.min(0.07, Math.max(0, options.speed - 14) * 0.0017);
    drawFilm(
      { scene: resolved.texture, bloom0, bloom1, bloom2, bloom3, bloom4, exposure: options.exposure, speedBlur, time, aspect: width / height },
      { framebuffer: null, width, height },
    );
  };

  return { resize, render };
};
