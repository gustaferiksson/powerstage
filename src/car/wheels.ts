import { BoxGeometry, CylinderGeometry, ExtrudeGeometry, Group, LatheGeometry, MeshPhysicalMaterial, MeshStandardMaterial, Path, RingGeometry, Shape, TorusGeometry, Vector2 } from 'three';
import { add, flush, smooth, type Bucket } from './kit';
import { sidewallTexture } from './textures';

export const createWheelFactory = () => {
  const rubber = new MeshStandardMaterial({ color: 0x101113, roughness: 0.92 });
  const rim = new MeshPhysicalMaterial({ color: 0x6a6e73, metalness: 0.8, roughness: 0.45 });
  const disc = new MeshStandardMaterial({ color: 0xa9a49c, metalness: 0.9, roughness: 0.34 });
  const stud = new MeshStandardMaterial({ color: 0xc9d2da, metalness: 0.7, roughness: 0.4 });
  const caliper = new MeshStandardMaterial({ color: 0xc0141c, roughness: 0.4, metalness: 0.3 });
  const label = new MeshStandardMaterial({ map: sidewallTexture(), transparent: true, roughness: 0.7, polygonOffset: true, polygonOffsetFactor: -2 });

  return (x: number, z: number) => {
    const out = Math.sign(x);
    const steer = new Group();
    const spin = new Group();
    steer.position.set(x, 0.325, z);
    steer.add(spin);

    const spinning: Bucket = new Map();
    const fixed: Bucket = new Map();
    const turned = <T extends { rotateY: (a: number) => unknown }>(g: T) => {
      if (out < 0) g.rotateY(Math.PI);
      return g;
    };
    const axle = <T extends { rotateZ: (a: number) => unknown; rotateY: (a: number) => unknown }>(g: T) => {
      g.rotateZ(-Math.PI / 2);
      return turned(g);
    };

    const profile = smooth([[0.226, -0.088], [0.245, -0.104], [0.275, -0.109], [0.3, -0.102], [0.314, -0.086], [0.3195, -0.06], [0.321, 0], [0.3195, 0.06], [0.314, 0.086], [0.3, 0.102], [0.275, 0.109], [0.245, 0.104], [0.226, 0.088], [0.215, 0]], 112);
    add(spinning, rubber, axle(new LatheGeometry(profile.map(([r, a]) => new Vector2(r, a)), 96)));
    for (let i = 0; i < 64; i++)
      for (let row = 0; row < 5; row++) {
        const angle = ((i + (row % 2) * 0.5) / 64) * Math.PI * 2;
        const isShoulder = row === 0 || row === 4;
        const block = new BoxGeometry(0.031, 0.01, 0.022);
        block.rotateY((row < 2 ? 1 : -1) * 0.35);
        if (isShoulder) block.rotateZ(row === 0 ? 0.42 : -0.42);
        block.translate((row - 2) * 0.039, isShoulder ? 0.314 : 0.3205, 0);
        block.rotateX(angle);
        add(spinning, rubber, block);
        if (isShoulder || (i + row) % 2) continue;
        const pin = new CylinderGeometry(0.0022, 0.003, 0.004, 6);
        pin.translate((row - 2) * 0.039, 0.327, 0);
        pin.rotateX(angle);
        add(spinning, stud, pin);
      }

    const dish = [[0.232, -0.09], [0.214, -0.08], [0.214, 0.055], [0.222, 0.082], [0.236, 0.094], [0.232, 0.1], [0.212, 0.093], [0.2, 0.07]];
    add(spinning, rim, axle(new LatheGeometry(dish.map(([r, a]) => new Vector2(r, a)), 48)));
    const face = new Shape().absarc(0, 0, 0.207, 0, Math.PI * 2);
    const holes = Array.from({ length: 12 }, (_, i) => {
      const turn = (i / 12) * Math.PI * 2;
      return new Path().absellipse(Math.cos(turn) * 0.153, Math.sin(turn) * 0.153, 0.036, 0.024, 0, Math.PI * 2, false, turn);
    });
    face.holes.push(...holes);
    const plate = new ExtrudeGeometry(face, { depth: 0.02, bevelThickness: 0.008, bevelSize: 0.006, bevelSegments: 4, curveSegments: 32 });
    plate.rotateY(Math.PI / 2);
    plate.translate(0.05, 0, 0);
    add(spinning, rim, turned(plate));
    const lip = new TorusGeometry(0.214, 0.009, 12, 96);
    lip.rotateY(Math.PI / 2);
    lip.translate(0.094, 0, 0);
    add(spinning, rim, turned(lip));
    add(spinning, rim, axle(new CylinderGeometry(0.072, 0.094, 0.014, 48).translate(0, 0.084, 0)));
    add(spinning, disc, axle(new CylinderGeometry(0.026, 0.028, 0.02, 32).translate(0, 0.094, 0)));
    for (let i = 0; i < 5; i++) {
      const nut = new CylinderGeometry(0.011, 0.011, 0.02, 8);
      nut.rotateZ(Math.PI / 2);
      nut.translate(0.088, 0.05, 0);
      nut.rotateX((i / 5) * Math.PI * 2);
      add(spinning, disc, turned(nut));
    }
    add(spinning, disc, axle(new CylinderGeometry(0.184, 0.184, 0.026, 56).translate(0, -0.012, 0)));
    const wall = new RingGeometry(0.238, 0.303, 64);
    wall.rotateY(Math.PI / 2);
    wall.translate(0.1105, 0, 0);
    add(spinning, label, turned(wall));
    add(fixed, caliper, new BoxGeometry(0.075, 0.16, 0.085).translate(out * 0.015, 0.07, -0.155));

    flush(spinning, spin, false);
    flush(fixed, steer, false);
    return { steer, spin };
  };
};
