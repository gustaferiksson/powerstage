import { TextureLoader } from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { MeshoptDecoder } from 'three/addons/libs/meshopt_decoder.module.js';

const loader = new GLTFLoader().setMeshoptDecoder(MeshoptDecoder);

// Sandboxed hosts block fetch() of blob URLs, which the default ImageBitmapLoader relies on.
loader.register((parser) => {
  parser.textureLoader = new TextureLoader(parser.options.manager);
  return { name: 'image-element-textures' };
});

export const loadModel = async (url: string) => {
  const model = await loader.loadAsync(url);
  return model.scene;
};
