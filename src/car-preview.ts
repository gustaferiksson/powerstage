import { ACESFilmicToneMapping, Box3, Vector3, DirectionalLight, Mesh, MeshStandardMaterial, PCFShadowMap, PMREMGenerator, PerspectiveCamera, PlaneGeometry, Scene, Color, WebGLRenderer } from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { createCar } from './car';

const views: Record<string, [number, number, number]> = {
  rear34: [3.1, 1.9, -4.6],
  front34: [3.6, 1.6, 4.3],
  side: [6.4, 1.0, 0],
  right: [-6.4, 1.0, 0],
  front: [0, 1.3, 6],
  rear: [0, 1.5, -6],
  chase: [0, 2.4, -6.2],
  top: [0.01, 7.5, -0.6],
};

const renderer = new WebGLRenderer({ antialias: true });
renderer.setSize(innerWidth, innerHeight);
renderer.toneMapping = ACESFilmicToneMapping;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = PCFShadowMap;
document.body.appendChild(renderer.domElement);

const scene = new Scene();
scene.background = new Color(0xaebccb);
scene.environment = new PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
scene.environmentIntensity = 0.75;

const sun = new DirectionalLight(0xfff0dc, 2.4);
sun.position.set(5, 4, -3);
sun.castShadow = true;
sun.shadow.mapSize.set(2048, 2048);
sun.shadow.camera.left = sun.shadow.camera.bottom = -4;
sun.shadow.camera.right = sun.shadow.camera.top = 4;
sun.shadow.bias = -0.0005;
sun.shadow.normalBias = 0.02;
scene.add(sun);

const ground = new Mesh(new PlaneGeometry(60, 60).rotateX(-Math.PI / 2), new MeshStandardMaterial({ color: 0xdfe7ef, roughness: 0.9 }));
ground.receiveShadow = true;
const car = createCar();
scene.add(ground, car.root);

const camera = new PerspectiveCamera(32, innerWidth / innerHeight, 0.1, 200);
camera.position.set(...(views[new URLSearchParams(location.search).get('view') ?? 'rear34'] ?? views.rear34));
camera.lookAt(0, 0.7, 0);

renderer.render(scene, camera);
requestAnimationFrame(() => {
  renderer.render(scene, camera);
  console.info('calls', renderer.info.render.calls, 'triangles', renderer.info.render.triangles);
  const meshes = car.root.getObjectsByProperty('isMesh', true) as Mesh[];
  console.info('car meshes', meshes.length, 'triangles', meshes.reduce((sum, mesh) => sum + mesh.geometry.getAttribute('position').count / 3, 0));
  const box = new Box3().setFromObject(car.root);
  console.info('size', box.getSize(new Vector3()).toArray().join(' '), 'min', box.min.toArray().join(' '));
  Object.assign(window, { __ready: true });
});
