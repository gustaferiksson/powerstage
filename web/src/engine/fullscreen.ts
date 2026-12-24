import type { UniformValue } from './material';
import type { createProgramFactory } from './program';

export type Target = { framebuffer: WebGLFramebuffer | null; width: number; height: number };

const vertex = `
  varying vec2 vUv;
  void main() {
    vUv = vec2( gl_VertexID % 2, gl_VertexID / 2 ) * 2.0;
    gl_Position = vec4( vUv * 2.0 - 1.0, 1.0, 1.0 );
  }`;

export const createFullscreenPass = (gl: WebGL2RenderingContext, build: ReturnType<typeof createProgramFactory>, fragment: string) => {
  const program = build(vertex, fragment);
  const empty = gl.createVertexArray();

  return (uniforms: Record<string, UniformValue>, target: Target) => {
    gl.bindFramebuffer(gl.FRAMEBUFFER, target.framebuffer);
    gl.viewport(0, 0, target.width, target.height);
    program.use();
    for (const [name, value] of Object.entries(uniforms)) program.set(name, value);
    gl.bindVertexArray(empty);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  };
};
