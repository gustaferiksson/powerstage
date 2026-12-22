import type { BufferAttribute, BufferGeometry } from './geometry';
import type { GpuTexture } from './material';
import { InstancedMesh, type Mesh, type Points } from './scene';
import type { Texture } from './texture';

export const createTextureUploader = (gl: WebGL2RenderingContext) => {
  const uploaded = new WeakMap<Texture, GpuTexture>();
  const anisotropic = gl.getExtension('EXT_texture_filter_anisotropic');

  return (texture: Texture) => {
    const known = uploaded.get(texture);
    if (known) return known;
    const { isSrgb, isRepeating, isFlipped, isPremultiplied, anisotropy } = texture.options;
    const handle = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, handle);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, isFlipped);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, isPremultiplied);
    gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL, gl.NONE);
    gl.texImage2D(gl.TEXTURE_2D, 0, isSrgb ? gl.SRGB8_ALPHA8 : gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, texture.image);
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
    const wrap = isRepeating ? gl.REPEAT : gl.CLAMP_TO_EDGE;
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, wrap);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, wrap);
    if (anisotropic) gl.texParameterf(gl.TEXTURE_2D, anisotropic.TEXTURE_MAX_ANISOTROPY_EXT, anisotropy);
    const entry = { target: gl.TEXTURE_2D, handle };
    uploaded.set(texture, entry);
    texture.freeGpu = () => {
      gl.deleteTexture(handle);
      uploaded.delete(texture);
    };
    return entry;
  };
};

export const createGeometryBinder = (gl: WebGL2RenderingContext, locate: (name: string) => number) => {
  const buffers = new WeakMap<object, { handle: WebGLBuffer; version: number }>();
  const geometryArrays = new WeakMap<BufferGeometry, WebGLVertexArrayObject>();
  const instances = new WeakMap<InstancedMesh, { matrices: WebGLBuffer; colors: WebGLBuffer; arrays: Map<BufferGeometry, WebGLVertexArrayObject> }>();

  const uploadAttribute = (attribute: BufferAttribute<Float32Array | Uint32Array>, target: number) => {
    const known = buffers.get(attribute);
    if (!known) {
      const handle = gl.createBuffer();
      gl.bindBuffer(target, handle);
      gl.bufferData(target, attribute.array, attribute.isDynamic ? gl.DYNAMIC_DRAW : gl.STATIC_DRAW);
      buffers.set(attribute, { handle, version: attribute.version });
      attribute.freeGpu = () => {
        gl.deleteBuffer(handle);
        buffers.delete(attribute);
      };
      return;
    }
    gl.bindBuffer(target, known.handle);
    if (known.version === attribute.version) return;
    known.version = attribute.version;
    const ranges = attribute.updateRanges.length > 0 ? attribute.updateRanges : [{ start: 0, count: attribute.array.length }];
    for (const { start, count } of ranges) gl.bufferSubData(target, start * 4, attribute.array, start, count);
    attribute.clearUpdateRanges();
  };

  const describe = (geometry: BufferGeometry) => {
    const array = gl.createVertexArray();
    gl.bindVertexArray(array);
    for (const [name, attribute] of Object.entries(geometry.attributes)) {
      if (!attribute) continue;
      uploadAttribute(attribute, gl.ARRAY_BUFFER);
      gl.enableVertexAttribArray(locate(name));
      gl.vertexAttribPointer(locate(name), attribute.itemSize, gl.FLOAT, false, 0, 0);
    }
    if (geometry.index) uploadAttribute(geometry.index, gl.ELEMENT_ARRAY_BUFFER);
    return array;
  };

  const uploadInstances = (mesh: InstancedMesh) => {
    const matrices = gl.createBuffer();
    const colors = gl.createBuffer();
    const arrays = new Map<BufferGeometry, WebGLVertexArrayObject>();
    gl.bindBuffer(gl.ARRAY_BUFFER, matrices);
    gl.bufferData(gl.ARRAY_BUFFER, Float32Array.from(mesh.matrices.flatMap(({ elements }) => elements)), gl.STATIC_DRAW);
    gl.bindBuffer(gl.ARRAY_BUFFER, colors);
    const tints = mesh.colors?.flatMap(({ r, g, b }) => [r, g, b]) ?? mesh.matrices.flatMap(() => [1, 1, 1]);
    gl.bufferData(gl.ARRAY_BUFFER, Float32Array.from(tints), gl.STATIC_DRAW);
    mesh.freeGpu = () => {
      gl.deleteBuffer(matrices);
      gl.deleteBuffer(colors);
      for (const array of arrays.values()) gl.deleteVertexArray(array);
      instances.delete(mesh);
    };
    const entry = { matrices, colors, arrays };
    instances.set(mesh, entry);
    return entry;
  };

  const bindInstanced = (mesh: InstancedMesh) => {
    const { matrices, colors, arrays } = instances.get(mesh) ?? uploadInstances(mesh);
    const known = arrays.get(mesh.geometry);
    if (known) return gl.bindVertexArray(known);
    arrays.set(mesh.geometry, describe(mesh.geometry));
    const matrixLocation = locate('instanceMatrix');
    gl.bindBuffer(gl.ARRAY_BUFFER, matrices);
    for (let column = 0; column < 4; column++) {
      gl.enableVertexAttribArray(matrixLocation + column);
      gl.vertexAttribPointer(matrixLocation + column, 4, gl.FLOAT, false, 64, column * 16);
      gl.vertexAttribDivisor(matrixLocation + column, 1);
    }
    gl.bindBuffer(gl.ARRAY_BUFFER, colors);
    gl.enableVertexAttribArray(locate('instanceColor'));
    gl.vertexAttribPointer(locate('instanceColor'), 3, gl.FLOAT, false, 0, 0);
    gl.vertexAttribDivisor(locate('instanceColor'), 1);
  };

  return (mesh: Mesh | Points) => {
    if (mesh instanceof InstancedMesh) return bindInstanced(mesh);
    const { geometry } = mesh;
    const known = geometryArrays.get(geometry);
    if (!known) {
      const array = describe(geometry);
      geometryArrays.set(geometry, array);
      geometry.freeGpu = () => {
        gl.deleteVertexArray(array);
        geometryArrays.delete(geometry);
      };
      return;
    }
    gl.bindVertexArray(known);
    for (const attribute of Object.values(geometry.attributes)) if (attribute?.isDynamic) uploadAttribute(attribute, gl.ARRAY_BUFFER);
  };
};
