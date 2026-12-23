import { type PerspectiveCamera, viewFrom } from './camera';
import { filterEnvironment, samplePanorama } from './environment';
import { createFullscreenPass, type Target } from './fullscreen';
import { createGeometryBinder, createTextureUploader } from './gpu-memory';
import type { GpuTexture, StandardMaterial } from './material';
import { frustumPlanes, Matrix4, Vector3 } from './math';
import { createAttributeLocations, createProgramFactory, type Program } from './program';
import { InstancedMesh, Mesh, Points, type Scene, type Sky } from './scene';
import { writeShadowShader, writeStandardShader } from './standard-shader';

const backgroundShader = `
  uniform mat4 unproject;
  uniform float intensity;
  varying vec2 vUv;
  ${samplePanorama}
  void main() {
    vec4 far = unproject * vec4( vUv * 2.0 - 1.0, 1.0, 1.0 );
    gl_FragColor = vec4( panoramaAt( normalize( far.xyz / far.w ), 0.0 ) * intensity, 1.0 );
  }`;

const createShadowMap = (gl: WebGL2RenderingContext, size: number) => {
  const handle = gl.createTexture();
  const framebuffer = gl.createFramebuffer();
  gl.bindTexture(gl.TEXTURE_2D, handle);
  gl.texStorage2D(gl.TEXTURE_2D, 1, gl.DEPTH_COMPONENT24, size, size);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL);
  gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer);
  gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, handle, 0);
  gl.drawBuffers([gl.NONE]);
  const texture: GpuTexture = { target: gl.TEXTURE_2D, handle };
  return { texture, framebuffer };
};

const sunMatrices = (sun: Sky['sun']) => {
  const { radius, far } = sun.shadow;
  const eye = sun.target.clone().addScaledVector(sun.direction, sun.distance);
  const projection = new Matrix4();
  projection.elements = [1 / radius, 0, 0, 0, 0, 1 / radius, 0, 0, 0, 0, -2 / (far - 1), 0, 0, 0, -(far + 1) / (far - 1), 1];
  const toUnit = new Matrix4();
  toUnit.elements = [0.5, 0, 0, 0, 0, 0.5, 0, 0, 0, 0, 0.5, 0, 0.5, 0.5, 0.5, 1];
  const clip = new Matrix4().multiplyMatrices(projection, viewFrom({ eye, target: sun.target, up: new Vector3(0, 1, 0) }));
  return { clip, lookup: new Matrix4().multiplyMatrices(toUnit, clip) };
};

const isInside = (mesh: Mesh, planes: number[][]) => {
  if (!mesh.frustumCulled) return true;
  const { centre, radius } = mesh.boundingSphere;
  const { x, y, z } = centre.clone().applyMatrix4(mesh.matrixWorld);
  return planes.every((plane) => plane[0] * x + plane[1] * y + plane[2] * z + plane[3] > -radius);
};

export const createRenderer = () => {
  const canvas = document.createElement('canvas');
  const context = canvas.getContext('webgl2', { antialias: false, alpha: false, depth: false, powerPreference: 'high-performance' });
  if (!context) throw new Error('WebGL2 is unavailable');
  const gl = context;
  if (!gl.getExtension('EXT_color_buffer_float') && !gl.getExtension('EXT_color_buffer_half_float')) throw new Error('Float render targets are unavailable');

  const locate = createAttributeLocations();
  const buildProgram = createProgramFactory(gl, { locate, uploadTexture: createTextureUploader(gl) });
  const bindGeometry = createGeometryBinder(gl, locate);
  const drawBackground = createFullscreenPass(gl, buildProgram, backgroundShader);
  const programs = new Map<string, Program>();
  const materialPrograms = new WeakMap<object, Program[]>();
  const skies = new WeakMap<Sky, { environment: GpuTexture; shadow: ReturnType<typeof createShadowMap> }>();

  const cachedProgram = ({ vertex, fragment }: { vertex: string; fragment: string }) => {
    const key = vertex + fragment;
    const known = programs.get(key);
    if (known) return known;
    const program = buildProgram(vertex, fragment);
    programs.set(key, program);
    return program;
  };

  const programFor = (material: StandardMaterial, use: { isInstanced: boolean; isShadow: boolean }) => {
    const slots = materialPrograms.get(material) ?? [];
    const slot = (use.isInstanced ? 1 : 0) + (use.isShadow ? 2 : 0);
    if (slots[slot]) return slots[slot];
    const write = use.isShadow ? writeShadowShader : writeStandardShader;
    slots[slot] = cachedProgram(write(material, use.isInstanced));
    materialPrograms.set(material, slots);
    return slots[slot];
  };

  const prepareSky = (sky: Sky) => {
    const known = skies.get(sky);
    if (known) return known;
    gl.disable(gl.DEPTH_TEST);
    gl.disable(gl.BLEND);
    gl.disable(gl.CULL_FACE);
    const environment = filterEnvironment(gl, buildProgram, { panorama: sky.panorama, rotation: sky.rotation });
    const entry = { environment, shadow: createShadowMap(gl, sky.sun.shadow.size) };
    skies.set(sky, entry);
    return entry;
  };

  const collect = (scene: Scene) => {
    const meshes: Mesh[] = [];
    const points: Points[] = [];
    const visit = (object: Scene['children'][number]) => {
      if (!object.visible) return;
      const isEmpty = object instanceof InstancedMesh && object.matrices.length === 0;
      if (object instanceof Mesh && !isEmpty) meshes.push(object);
      if (object instanceof Points) points.push(object);
      for (const child of object.children) visit(child);
    };
    visit(scene);
    return { meshes, points };
  };

  const draw = (mesh: Mesh) => {
    const { geometry } = mesh;
    const count = geometry.index?.count ?? geometry.attributes.position.count;
    const instances = mesh instanceof InstancedMesh ? mesh.matrices.length : 1;
    if (geometry.index) gl.drawElementsInstanced(gl.TRIANGLES, count, gl.UNSIGNED_INT, 0, instances);
    else gl.drawArraysInstanced(gl.TRIANGLES, 0, count, instances);
  };

  const drawShadows = (meshes: Mesh[], options: { clip: Matrix4; framebuffer: WebGLFramebuffer; size: number }) => {
    gl.bindFramebuffer(gl.FRAMEBUFFER, options.framebuffer);
    gl.viewport(0, 0, options.size, options.size);
    gl.enable(gl.DEPTH_TEST);
    gl.depthMask(true);
    gl.disable(gl.BLEND);
    gl.cullFace(gl.FRONT);
    gl.clear(gl.DEPTH_BUFFER_BIT);
    const planes = frustumPlanes(options.clip);
    for (const mesh of meshes) {
      if (!mesh.castShadow || !isInside(mesh, planes)) continue;
      const { material } = mesh;
      const program = programFor(material, { isInstanced: mesh instanceof InstancedMesh, isShadow: true });
      program.use();
      program.set('modelMatrix', mesh.matrixWorld);
      program.set('shadowProjection', options.clip);
      program.set('alphaTest', material.alphaTest);
      if (material.map) program.set('map', material.map);
      if (material.isDoubleSided) gl.disable(gl.CULL_FACE);
      else gl.enable(gl.CULL_FACE);
      bindGeometry(mesh);
      draw(mesh);
    }
    gl.cullFace(gl.BACK);
  };

  const applyMaterial = (material: StandardMaterial, program: Program) => {
    const { emissive, emissiveIntensity: glow } = material;
    program.set('diffuse', material.color);
    program.set('opacity', material.opacity);
    program.set('alphaTest', material.alphaTest);
    program.set('roughness', material.roughness);
    program.set('metalness', material.metalness);
    program.set('clearcoat', material.clearcoat);
    program.set('clearcoatRoughness', material.clearcoatRoughness);
    program.set('emissive', [emissive.r * glow, emissive.g * glow, emissive.b * glow]);
    program.set('bumpScale', material.bumpScale);
    program.set('uvRepeat', material.map?.options.repeat ?? [1, 1]);
    program.set('bumpRepeat', material.bumpMap?.options.repeat ?? [1, 1]);
    const { map, normalMap, roughnessMap, bumpMap, emissiveMap } = material;
    for (const [name, texture] of Object.entries({ map, normalMap, roughnessMap, bumpMap, emissiveMap })) if (texture) program.set(name, texture);
    for (const [name, value] of Object.entries(material.hooks.uniforms ?? {})) program.set(name, value);

    if (material.isDoubleSided) gl.disable(gl.CULL_FACE);
    else gl.enable(gl.CULL_FACE);
    if (material.isTransparent) gl.enable(gl.BLEND);
    else gl.disable(gl.BLEND);
    if (material.hasAlphaToCoverage) gl.enable(gl.SAMPLE_ALPHA_TO_COVERAGE);
    else gl.disable(gl.SAMPLE_ALPHA_TO_COVERAGE);
    if (material.polygonOffset) gl.enable(gl.POLYGON_OFFSET_FILL);
    else gl.disable(gl.POLYGON_OFFSET_FILL);
    gl.polygonOffset(material.polygonOffset, material.polygonOffset);
    gl.depthMask(material.writesDepth);
  };

  const render = (options: { scene: Scene; camera: PerspectiveCamera; target: Target }) => {
    const { scene, camera, target } = options;
    const { sky } = scene;
    if (!sky) throw new Error('The scene has no sky');
    const { environment, shadow } = prepareSky(sky);
    const { sun, fog } = sky;
    scene.updateWorld(null, false);
    const { meshes, points } = collect(scene);
    const { clip, lookup } = sunMatrices(sun);
    drawShadows(meshes, { clip, framebuffer: shadow.framebuffer, size: sun.shadow.size });

    const viewProjection = new Matrix4().multiplyMatrices(camera.projection, camera.view);
    const planes = frustumPlanes(viewProjection);
    const depthOf = ({ matrixWorld: { elements } }: Mesh) => {
      const view = camera.view.elements;
      return -(view[2] * elements[12] + view[6] * elements[13] + view[10] * elements[14]);
    };
    const visible = meshes.filter((mesh) => isInside(mesh, planes)).map((mesh) => ({ mesh, depth: depthOf(mesh) }));
    const opaque = visible.filter(({ mesh }) => !mesh.material.isTransparent).sort((a, b) => a.depth - b.depth);
    const transparent = visible.filter(({ mesh }) => mesh.material.isTransparent).sort((a, b) => a.mesh.renderOrder - b.mesh.renderOrder || b.depth - a.depth);

    gl.bindFramebuffer(gl.FRAMEBUFFER, target.framebuffer);
    gl.viewport(0, 0, target.width, target.height);
    gl.depthMask(true);
    gl.clear(gl.DEPTH_BUFFER_BIT);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LEQUAL);
    gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA);

    const { x, y, z } = sun.direction;
    const view = camera.view.elements;
    const sunDirection = [0, 1, 2].map((row) => view[row] * x + view[row + 4] * y + view[row + 8] * z);
    const frame = {
      viewMatrix: camera.view,
      projectionMatrix: camera.projection,
      shadowMatrix: lookup,
      shadowNormalBias: sun.shadow.normalBias,
      shadowBias: sun.shadow.bias,
      shadowTexel: 1 / sun.shadow.size,
      shadowMap: shadow.texture,
      environment,
      environmentIntensity: sky.intensity,
      sunDirection,
      sunColor: sun.color,
      ambientColor: sky.ambient,
      fogColor: fog.color,
      fogSunTint: fog.sunTint,
      fogDensity: fog.density,
    };
    const drawMeshes = (list: { mesh: Mesh }[]) => {
      const started = new Set<Program>();
      const last = { material: null as StandardMaterial | null, program: null as Program | null };
      for (const { mesh } of list) {
        const { material } = mesh;
        const program = programFor(material, { isInstanced: mesh instanceof InstancedMesh, isShadow: false });
        program.use();
        if (!started.has(program)) for (const [name, value] of Object.entries(frame)) program.set(name, value);
        started.add(program);
        if (last.material !== material || last.program !== program) applyMaterial(material, program);
        Object.assign(last, { material, program });
        program.set('modelMatrix', mesh.matrixWorld);
        program.set('receivesShadow', mesh.receiveShadow ? 1 : 0);
        bindGeometry(mesh);
        if (!material.isTransparent || !material.isDoubleSided) {
          draw(mesh);
          continue;
        }
        gl.enable(gl.CULL_FACE);
        gl.cullFace(gl.FRONT);
        draw(mesh);
        gl.cullFace(gl.BACK);
        draw(mesh);
        last.material = null;
      }
    };
    drawMeshes(opaque);

    gl.disable(gl.SAMPLE_ALPHA_TO_COVERAGE);
    gl.disable(gl.POLYGON_OFFSET_FILL);
    gl.disable(gl.CULL_FACE);
    gl.disable(gl.BLEND);
    gl.depthMask(false);
    const turnOnly = new Matrix4().copy(camera.view);
    turnOnly.elements.splice(12, 3, 0, 0, 0);
    const unproject = new Matrix4().multiplyMatrices(camera.projection, turnOnly).invert();
    drawBackground({ panorama: sky.panorama, rotation: sky.rotation, intensity: sky.intensity, unproject }, target);

    drawMeshes(transparent);
    gl.disable(gl.POLYGON_OFFSET_FILL);
    gl.disable(gl.CULL_FACE);
    gl.enable(gl.BLEND);
    gl.depthMask(false);
    for (const cloud of points) {
      const { material, geometry, matrixWorld } = cloud;
      const program = cachedProgram({ vertex: material.vertexShader, fragment: material.fragmentShader });
      program.use();
      program.set('modelMatrix', matrixWorld);
      program.set('viewMatrix', camera.view);
      program.set('projectionMatrix', camera.projection);
      for (const [name, value] of Object.entries(material.uniforms)) program.set(name, value);
      bindGeometry(cloud);
      gl.drawArrays(gl.POINTS, 0, geometry.attributes.position.count);
    }
    gl.disable(gl.DEPTH_TEST);
    gl.disable(gl.BLEND);
  };

  const prepare = (scene: Scene) => {
    if (scene.sky) prepareSky(scene.sky);
    scene.traverse((object) => {
      if (!(object instanceof Mesh)) return;
      const isInstanced = object instanceof InstancedMesh;
      programFor(object.material, { isInstanced, isShadow: false });
      if (object.castShadow) programFor(object.material, { isInstanced, isShadow: true });
    });
  };

  return { canvas, gl, buildProgram, prepare, render };
};
