import { BufferAttribute, BufferGeometry } from './engine/geometry';
import { createMaterial } from './engine/material';
import { Color } from './engine/math';
import { Group, Mesh } from './engine/scene';
import { loadImage, Texture } from './engine/texture';

type TextureRef = { index: number };
type Gltf = {
  extensionsRequired?: string[];
  nodes: { name: string; mesh: number; translation?: [number, number, number]; rotation?: number[]; scale?: number[]; matrix?: number[]; skin?: number }[];
  meshes: { primitives: { attributes: Record<string, number>; indices: number; material: number }[] }[];
  materials: {
    name: string;
    alphaMode?: string;
    doubleSided?: boolean;
    normalTexture?: TextureRef;
    pbrMetallicRoughness: {
      baseColorFactor?: [number, number, number, number];
      baseColorTexture?: TextureRef;
      metallicRoughnessTexture?: TextureRef;
      roughnessFactor?: number;
      metallicFactor?: number;
    };
    extensions?: { KHR_materials_clearcoat?: { clearcoatFactor?: number; clearcoatRoughnessFactor?: number } };
  }[];
  textures: { source?: number; extensions?: { EXT_texture_webp?: { source: number } } }[];
  images: { mimeType: string; bufferView: number }[];
  accessors: { bufferView: number; byteOffset?: number; componentType: number; count: number; type: string }[];
  bufferViews: { byteOffset?: number; byteLength: number; byteStride?: number }[];
};

const SUPPORTED_EXTENSIONS = ['EXT_texture_webp', 'KHR_mesh_quantization'];
const COMPONENTS: Record<string, number> = { SCALAR: 1, VEC2: 2, VEC3: 3 };
const READERS: Record<number, { size: number; largest: number; read: (view: DataView, offset: number) => number }> = {
  5120: { size: 1, largest: 127, read: (view, offset) => view.getInt8(offset) },
  5123: { size: 2, largest: 65535, read: (view, offset) => view.getUint16(offset, true) },
  5125: { size: 4, largest: 1, read: (view, offset) => view.getUint32(offset, true) },
  5126: { size: 4, largest: 1, read: (view, offset) => view.getFloat32(offset, true) },
};

const openGlb = async (url: string) => {
  const response = await fetch(url);
  const file = await response.arrayBuffer();
  const jsonLength = new DataView(file).getUint32(12, true);
  const gltf: Gltf = JSON.parse(new TextDecoder().decode(new Uint8Array(file, 20, jsonLength)));
  const unsupported = (gltf.extensionsRequired ?? []).filter((name) => !SUPPORTED_EXTENSIONS.includes(name));
  if (unsupported.length > 0) throw new Error(`${url} needs ${unsupported.join(', ')}`);
  return { gltf, binary: file.slice(28 + jsonLength) };
};

const readAccessor = (options: { gltf: Gltf; binary: ArrayBuffer; index: number; isIndices: boolean }) => {
  const { gltf, binary, index, isIndices } = options;
  const accessor = gltf.accessors[index];
  const view = gltf.bufferViews[accessor.bufferView];
  const reader = READERS[accessor.componentType];
  const itemSize = COMPONENTS[accessor.type];
  if (!reader || !itemSize) throw new Error(`Unsupported model data ${accessor.componentType} ${accessor.type}`);
  const data = new DataView(binary, (view.byteOffset ?? 0) + (accessor.byteOffset ?? 0));
  const stride = view.byteStride ?? reader.size * itemSize;
  const divisor = isIndices ? 1 : reader.largest;
  const values = isIndices ? new Uint32Array(accessor.count) : new Float32Array(accessor.count * itemSize);
  for (let element = 0; element < accessor.count; element++) {
    for (let component = 0; component < itemSize; component++) {
      values[element * itemSize + component] = reader.read(data, element * stride + component * reader.size) / divisor;
    }
  }
  return { values, itemSize };
};

export const loadModel = async (url: string) => {
  const { gltf, binary } = await openGlb(url);
  const images = await Promise.all(
    gltf.images.map(async ({ mimeType, bufferView }) => {
      const { byteOffset = 0, byteLength } = gltf.bufferViews[bufferView];
      // An image element, because sandboxed hosts block fetch() of blob URLs.
      const blobUrl = URL.createObjectURL(new Blob([new Uint8Array(binary, byteOffset, byteLength)], { type: mimeType }));
      const image = await loadImage(blobUrl);
      URL.revokeObjectURL(blobUrl);
      return image;
    }),
  );

  const textureFor = (ref: TextureRef | undefined, isSrgb: boolean) => {
    if (!ref) return null;
    const { source, extensions } = gltf.textures[ref.index];
    const image = images[extensions?.EXT_texture_webp?.source ?? source ?? 0];
    return new Texture(image, { isSrgb, isRepeating: true, isFlipped: false });
  };
  const materials = gltf.materials.map(({ name, alphaMode, doubleSided, normalTexture, pbrMetallicRoughness: surface, extensions }) => {
    const [red, green, blue, opacity] = surface.baseColorFactor ?? [1, 1, 1, 1];
    const isTransparent = alphaMode === 'BLEND';
    return createMaterial({
      name,
      color: new Color(red, green, blue),
      opacity,
      isTransparent,
      writesDepth: !isTransparent,
      isDoubleSided: doubleSided ?? false,
      map: textureFor(surface.baseColorTexture, true),
      normalMap: textureFor(normalTexture, false),
      roughnessMap: textureFor(surface.metallicRoughnessTexture, false),
      roughness: surface.roughnessFactor ?? 1,
      metalness: surface.metallicFactor ?? 1,
      clearcoat: extensions?.KHR_materials_clearcoat?.clearcoatFactor ?? 0,
      clearcoatRoughness: extensions?.KHR_materials_clearcoat?.clearcoatRoughnessFactor ?? 0,
    });
  });

  return gltf.nodes.map((node) => {
    if (node.rotation || node.scale || node.matrix || node.skin !== undefined) throw new Error(`${node.name} is not baked`);
    const group = new Group();
    group.name = node.name;
    group.position.set(...(node.translation ?? [0, 0, 0]));
    const meshes = gltf.meshes[node.mesh].primitives.map(({ attributes, indices, material }) => {
      const geometry = new BufferGeometry();
      for (const [name, semantic] of [['position', 'POSITION'], ['normal', 'NORMAL'], ['uv', 'TEXCOORD_0']]) {
        const { values, itemSize } = readAccessor({ gltf, binary, index: attributes[semantic], isIndices: false });
        geometry.setAttribute(name, new BufferAttribute(new Float32Array(values), itemSize));
      }
      const { values } = readAccessor({ gltf, binary, index: indices, isIndices: true });
      geometry.setIndex(new BufferAttribute(new Uint32Array(values), 1));
      return new Mesh(geometry, materials[material]);
    });
    group.add(...meshes);
    return { group, meshes };
  });
};
