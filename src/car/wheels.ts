import { BoxGeometry, CylinderGeometry, Group, LatheGeometry, MeshPhysicalMaterial, MeshStandardMaterial, RingGeometry, TorusGeometry, Vector2 } from 'three';
import { add, flush, type Bucket } from './kit';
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

    const profile = [[0.228, -0.09], [0.25, -0.1], [0.29, -0.104], [0.308, -0.095], [0.314, -0.075], [0.314, 0.075], [0.308, 0.095], [0.29, 0.104], [0.25, 0.1], [0.228, 0.09]];
    add(spinning, rubber, axle(new LatheGeometry(profile.map(([r, a]) => new Vector2(r, a)), 64)));
    for (let i = 0; i < 44; i++)
      for (let row = 0; row < 4; row++) {
        const angle = ((i + row * 0.45) / 44) * Math.PI * 2;
        const block = new BoxGeometry(0.038, 0.016, 0.031);
        block.rotateY((row < 2 ? 1 : -1) * 0.35);
        block.translate((row - 1.5) * 0.044, 0.317, 0);
        block.rotateX(angle);
        add(spinning, rubber, block);
        const pin = new BoxGeometry(0.007, 0.008, 0.007);
        pin.translate((row - 1.5) * 0.044, 0.3255, 0);
        pin.rotateX(angle);
        add(spinning, stud, pin);
      }

    const dish = [[0.232, -0.09], [0.214, -0.08], [0.214, 0.055], [0.222, 0.082], [0.236, 0.094], [0.232, 0.1], [0.212, 0.093], [0.2, 0.07]];
    add(spinning, rim, axle(new LatheGeometry(dish.map(([r, a]) => new Vector2(r, a)), 48)));
    for (let i = 0; i < 12; i++) {
      const spoke = new BoxGeometry(0.02, 0.158, 0.028);
      spoke.rotateZ(-Math.atan(0.058 / 0.142));
      spoke.translate(0.062, 0.14, 0);
      spoke.rotateX((i / 12) * Math.PI * 2);
      add(spinning, rim, turned(spoke));
    }
    const lip = new TorusGeometry(0.212, 0.01, 8, 56);
    lip.rotateY(Math.PI / 2);
    lip.translate(0.094, 0, 0);
    add(spinning, rim, turned(lip));
    add(spinning, rim, axle(new CylinderGeometry(0.07, 0.082, 0.05, 32).translate(0, 0.022, 0)));
    add(spinning, disc, axle(new CylinderGeometry(0.032, 0.042, 0.04, 6).translate(0, 0.056, 0)));
    for (let i = 0; i < 5; i++) {
      const nut = new CylinderGeometry(0.011, 0.011, 0.02, 8);
      nut.rotateZ(Math.PI / 2);
      nut.translate(0.05, 0.056, 0);
      nut.rotateX((i / 5) * Math.PI * 2);
      add(spinning, disc, turned(nut));
    }
    add(spinning, disc, axle(new CylinderGeometry(0.184, 0.184, 0.026, 56).translate(0, -0.012, 0)));
    const wall = new RingGeometry(0.238, 0.303, 64);
    wall.rotateY(Math.PI / 2);
    wall.translate(0.1075, 0, 0);
    add(spinning, label, turned(wall));
    add(fixed, caliper, new BoxGeometry(0.075, 0.16, 0.085).translate(out * 0.015, 0.07, -0.155));

    flush(spinning, spin, false);
    flush(fixed, steer, false);
    return { steer, spin };
  };
};
