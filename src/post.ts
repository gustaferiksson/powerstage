import { HalfFloatType, type PerspectiveCamera, RawShaderMaterial, type Scene, ShaderMaterial, Vector2, WebGLRenderTarget, type WebGLRenderer } from 'three';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { ShaderPass } from 'three/addons/postprocessing/ShaderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';

const createFilmMaterial = () =>
  new RawShaderMaterial({
    uniforms: {
      tDiffuse: { value: null },
      toneMappingExposure: { value: 1 },
      speedBlur: { value: 0 },
      time: { value: 0 },
      aspect: { value: 1 },
    },
    vertexShader: `
      precision highp float;
      uniform mat4 modelViewMatrix;
      uniform mat4 projectionMatrix;
      attribute vec3 position;
      attribute vec2 uv;
      varying vec2 vUv;
      void main() {
        vUv = uv;
        gl_Position = projectionMatrix * modelViewMatrix * vec4( position, 1.0 );
      }`,
    fragmentShader: `
      precision highp float;
      uniform sampler2D tDiffuse;
      uniform float speedBlur;
      uniform float time;
      uniform float aspect;
      varying vec2 vUv;
      #include <tonemapping_pars_fragment>
      #include <colorspace_pars_fragment>
      void main() {
        vec2 fromCentre = vUv - vec2( 0.5, 0.52 );
        float radius = length( fromCentre * vec2( aspect, 1.0 ) );
        float blur = speedBlur * smoothstep( 0.28, 1.0, radius );
        float dither = fract( sin( dot( gl_FragCoord.xy + time, vec2( 12.9898, 78.233 ) ) ) * 43758.5453 );
        vec3 color = vec3( 0.0 );
        for ( int step = 0; step < 8; step ++ ) {
          float amount = ( float( step ) + dither ) / 8.0 * blur;
          color += texture2D( tDiffuse, vUv - fromCentre * amount ).rgb;
        }
        color = ACESFilmicToneMapping( color / 8.0 );
        color = sRGBTransferOETF( vec4( color, 1.0 ) ).rgb;
        float vignette = 1.0 - 0.3 * smoothstep( 0.45, 1.15, radius );
        color *= vignette;
        color += ( dither - 0.5 ) * 0.022;
        gl_FragColor = vec4( color, 1.0 );
      }`,
  });

const createHighlightLimiter = () =>
  new ShaderMaterial({
    uniforms: { tDiffuse: { value: null } },
    vertexShader: `
      varying vec2 vUv;
      void main() {
        vUv = uv;
        gl_Position = projectionMatrix * modelViewMatrix * vec4( position, 1.0 );
      }`,
    fragmentShader: `
      uniform sampler2D tDiffuse;
      varying vec2 vUv;
      void main() {
        gl_FragColor = vec4( clamp( texture2D( tDiffuse, vUv ).rgb, 0.0, 9.0 ), 1.0 );
      }`,
  });

export const createPost = (renderer: WebGLRenderer, scene: Scene, camera: PerspectiveCamera) => {
  const target = new WebGLRenderTarget(1, 1, { type: HalfFloatType, samples: 4 });
  const composer = new EffectComposer(renderer, target);
  const bloom = new UnrealBloomPass(new Vector2(1, 1), 0.16, 0.7, 2.2);
  const film = new ShaderPass(createFilmMaterial());
  composer.addPass(new RenderPass(scene, camera));
  composer.addPass(new ShaderPass(createHighlightLimiter()));
  composer.addPass(bloom);
  composer.addPass(film);

  const resize = (width: number, height: number) => {
    composer.setPixelRatio(renderer.getPixelRatio());
    composer.setSize(width, height);
    film.uniforms.aspect.value = width / height;
  };

  const render = (options: { delta: number; speed: number; exposure: number }) => {
    film.uniforms.speedBlur.value = Math.min(0.07, Math.max(0, options.speed - 14) * 0.0017);
    film.uniforms.time.value = (film.uniforms.time.value + options.delta * 61) % 100;
    film.uniforms.toneMappingExposure.value = options.exposure;
    composer.render(options.delta);
  };

  return { resize, render };
};
