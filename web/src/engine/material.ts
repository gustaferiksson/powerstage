import { Color, type Matrix4, type Vector3 } from './math';
import type { Texture } from './texture';

export type GpuTexture = { target: number; handle: WebGLTexture };
export type UniformValue = number | readonly number[] | Vector3 | Color | Matrix4 | Texture | GpuTexture;

export type ShaderHooks = {
  uniforms?: Record<string, UniformValue>;
  vertexDeclarations?: string;
  vertex?: string;
  declarations?: string;
  albedo?: string;
  tint?: string;
  roughness?: string;
  normal?: string;
  light?: string;
};

const DEFAULTS = {
  name: '',
  color: new Color(0xffffff),
  map: null as Texture | null,
  roughness: 1,
  roughnessMap: null as Texture | null,
  metalness: 0,
  normalMap: null as Texture | null,
  bumpMap: null as Texture | null,
  bumpScale: 1,
  emissive: new Color(0),
  emissiveMap: null as Texture | null,
  emissiveIntensity: 1,
  clearcoat: 0,
  clearcoatRoughness: 0,
  opacity: 1,
  alphaTest: 0,
  isTransparent: false,
  isDoubleSided: false,
  isUnlit: false,
  hasAlphaToCoverage: false,
  hasVertexColors: false,
  writesDepth: true,
  polygonOffset: 0,
  hooks: {} as ShaderHooks,
};

export type StandardMaterial = typeof DEFAULTS & { kind: 'standard' };

export const createMaterial = (options: Partial<typeof DEFAULTS>): StandardMaterial => ({ ...DEFAULTS, ...options, kind: 'standard' });

export type PointsMaterial = { kind: 'points'; vertexShader: string; fragmentShader: string; uniforms: Record<string, UniformValue> };
