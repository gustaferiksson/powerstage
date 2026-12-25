# Cars

One folder per car in `Cars/`, with one function that the rest of the game calls: `buildGolf() -> CarBody`. `Car.swift` picks it in `buildBody`. A car without a body yet returns the Yaris.

## Add a body

1. Fill in `buildVolvo()` in `Cars/Volvo/Volvo.swift`. Stay inside your folder: others use the shared files. Ask for a change there instead.
2. Start from `Cars/Golf`. It is built from the shared parts and is the example to copy. The Yaris is older and has a shell of its own.
3. Every name that is not `private` starts with the name of the car, and so does every file name. The cars share one Swift module.

Measure in metres from the point on the road midway between the axles: x to the left, y up, z forward. Axles, track and wheel radius come from `CarSpec` (`CarSetup.swift`), so draw the arches where those numbers put the wheels. Look up the real length, width, height and overhangs first, and write the outline from them.

## Shared parts

- `Hull.swift`: a box with flat sides and soft edges. A boxy car is two of them, the lower body and the glasshouse. It also gives points on its surface (`flank`, `front`, `rear`, `pillar`), so that lamps, mirrors and badges sit on the body and not in the air, and it makes bumpers (`wrap`) and arch lips (`arch`).
- `Livery.swift`: one texture with the car from the left, right, front, rear and top. Paint, panel gaps, grilles and window frames are drawn here. `cut` makes holes: windows and wheel arches.
- `Lamps.swift`: lamp glass that follows the body, round lamps with their rings, and the paint for them.
- `Fittings.swift`: door mirrors, mud flaps, roll cage, wing blade, honeycomb mesh, arch liners and cabin linings.
- `Wheels.swift`: `WheelLook` sets rim size, width, number and shape of the spokes, crossed or dished spokes, hub, brake position, lip colour, bolts, colour and tyre text.
- `ClassicCabin.swift`: dash, doors, pillars and headlining around the driver, taken from the hulls. `Cabin` in `CarBody.swift` places the eye, and the steering wheel, hands, levers and dials follow it.

## Look at it

```sh
cd Render && swift build -c release
.build/release/render-scene volvo.png tarmac 0 car=volvo studio=yes
```

The sheet shows front, front three-quarter, side, rear three-quarter, rear and the driver's view, and prints triangles, meshes and materials. It builds the whole game, so work in a copy of the repository when somebody else is changing it. For one view up close, use `eye=x,y,z look=x,y,z` in place of `studio`. Compare with photos of the real car, and go on until you would recognise it without a badge.

`swift test --package-path Core` must pass. The Yaris is locked by the golden tests: never regenerate them for a car.

## Budget

At most 90,000 triangles, 33 meshes and 15 materials for the whole car with its wheels, and one livery texture at 480 pixels per metre. Merge everything with the same material into one mesh. The car is drawn twice when the ghost is on.

## Faults to avoid

These were all pointed out on the Yaris:

- Bubbly panels. Keep flat sides flat, and creases and panel gaps sharp.
- Blocky wheels, and rims without depth.
- Boxy mirrors, or mirrors that do not touch the door.
- Lamps that float off the body or sink into it.
- A roll cage through the roof or the glass. `createCage` stays inside the glasshouse.
- Holes where you see through the car: check the arches and the underside from low down.
- A front that looks like another make. Get the grille, the lamps and the gap between them right before anything else.
- Real sponsors: draw livery art of your own in the spirit of the era. No tobacco.
