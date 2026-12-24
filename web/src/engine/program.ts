import type { GpuTexture, UniformValue } from './material';
import { Color, Matrix4, Vector3 } from './math';
import { Texture } from './texture';

const FIXED_ATTRIBUTES = { position: 0, normal: 1, uv: 2, color: 3, instanceMatrix: 8, instanceColor: 12 };
const SHARED_UNITS = ['shadowMap', 'environment'];
const FREE_LOCATIONS = [4, 5, 6, 7, 13, 14, 15];

export type Program = ReturnType<typeof createProgramFactory> extends (vertex: string, fragment: string) => infer Built ? Built : never;

export const createAttributeLocations = () => {
  const locations = new Map<string, number>(Object.entries(FIXED_ATTRIBUTES));
  return (name: string) => {
    const known = locations.get(name);
    if (known !== undefined) return known;
    const next = FREE_LOCATIONS[locations.size - Object.keys(FIXED_ATTRIBUTES).length];
    if (next === undefined) throw new Error(`No attribute location left for ${name}`);
    locations.set(name, next);
    return next;
  };
};

export const createProgramFactory = (
  gl: WebGL2RenderingContext,
  tools: { locate: (name: string) => number; uploadTexture: (texture: Texture) => GpuTexture },
) => {
  const compile = (type: number, source: string) => {
    const shader = gl.createShader(type);
    if (!shader) throw new Error('Could not create a shader');
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    return shader;
  };

  return (vertex: string, fragment: string) => {
    const vertexSource = `#version 300 es
      precision highp float;
      #define attribute in
      #define varying out
      ${vertex}`;
    const fragmentSource = `#version 300 es
      precision highp float;
      precision highp sampler2DShadow;
      #define varying in
      #define texture2D texture
      #define gl_FragColor outColor
      out vec4 outColor;
      ${fragment}`;
    const handle = gl.createProgram();
    const shaders = [compile(gl.VERTEX_SHADER, vertexSource), compile(gl.FRAGMENT_SHADER, fragmentSource)];
    for (const shader of shaders) gl.attachShader(handle, shader);
    for (const [, name] of vertexSource.matchAll(/attribute \w+ (\w+);/g)) gl.bindAttribLocation(handle, tools.locate(name), name);
    gl.linkProgram(handle);
    if (!gl.getProgramParameter(handle, gl.LINK_STATUS)) {
      const logs = shaders.map((shader) => gl.getShaderInfoLog(shader));
      throw new Error(`Shader failed: ${[gl.getProgramInfoLog(handle), ...logs].join('\n')}`);
    }
    for (const shader of shaders) gl.deleteShader(shader);

    const uniforms = new Map<string, { location: WebGLUniformLocation; type: number; unit: number }>();
    const samplers: number[] = [gl.SAMPLER_2D, gl.SAMPLER_CUBE, gl.SAMPLER_2D_SHADOW];
    const count: number = gl.getProgramParameter(handle, gl.ACTIVE_UNIFORMS);
    let nextUnit = SHARED_UNITS.length;
    gl.useProgram(handle);
    for (let index = 0; index < count; index++) {
      const info = gl.getActiveUniform(handle, index);
      const location = info && gl.getUniformLocation(handle, info.name);
      if (!info || !location) continue;
      const isSampler = samplers.includes(info.type);
      const shared = SHARED_UNITS.indexOf(info.name);
      const own = isSampler && shared < 0 ? nextUnit++ : shared;
      if (isSampler) gl.uniform1i(location, own);
      uniforms.set(info.name, { location, type: info.type, unit: own });
    }

    const set = (name: string, value: UniformValue) => {
      const uniform = uniforms.get(name);
      if (!uniform) return;
      const { location, type, unit } = uniform;
      if (unit >= 0) {
        const texture = value instanceof Texture ? tools.uploadTexture(value) : value;
        if (typeof texture !== 'object' || !('handle' in texture)) throw new Error(`${name} needs a texture`);
        gl.activeTexture(gl.TEXTURE0 + unit);
        gl.bindTexture(texture.target, texture.handle);
        return;
      }
      if (typeof value === 'number') {
        if (type === gl.FLOAT) gl.uniform1f(location, value);
        else gl.uniform1i(location, value);
        return;
      }
      if (value instanceof Vector3) return gl.uniform3f(location, value.x, value.y, value.z);
      if (value instanceof Color) return gl.uniform3f(location, value.r, value.g, value.b);
      if (value instanceof Matrix4) return gl.uniformMatrix4fv(location, false, value.elements);
      if (value instanceof Texture || 'handle' in value) throw new Error(`${name} is not a sampler`);
      if (type === gl.FLOAT_VEC2) return gl.uniform2fv(location, value);
      if (type === gl.FLOAT_VEC3) return gl.uniform3fv(location, value);
      if (type === gl.FLOAT_MAT3) return gl.uniformMatrix3fv(location, false, value);
      gl.uniform1fv(location, value);
    };

    return { use: () => gl.useProgram(handle), set };
  };
};
