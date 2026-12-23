# Powerstage

Play it at [powerstage.gustaf.dev](https://powerstage.gustaf.dev).

Three rally stages in the browser with a Toyota GR Yaris Rally1: a snowy forest, a sandy desert and a tarmac mountain pass, each with a finish and a best time, in full or half length. The roads are corner lists in `src/stages.ts`. WebGL2 through a small engine of its own in `src/engine`, whose lighting model follows [three.js](https://github.com/mrdoob/three.js) (MIT).

```sh
bun install
bun dev          # dev server
bun run build    # dist/, static HTML, JS and assets
bun run single   # powerstage.html, one file that runs by double-clicking it
```

W A S D or arrows drive, Space is the handbrake, C changes camera, R puts the car back on the road, Backspace restarts the stage, G hides the ghost, M mutes, P pauses. On a gamepad: left stick, RT and LT, A for the handbrake, Y camera, X back to the road, View restarts, Menu pauses. On a phone: tilt to steer, with gas, brake and handbrake on the screen. The menus work with all of them. Your best run on each stage comes back as a ghost, kept in the browser together with your settings. Sound starts muted on localhost, from a file and with `?debug` or `?autopilot`. `?stage=sand` opens the desert stage and `?stage=tarmac` the mountain pass, `?autopilot` lets the car drive itself.

## Apple TV

`tv` is a native version for Apple TV in Swift and Metal, played with a game controller. Open `tv/PowerstageTV.xcodeproj` in Xcode, set your own team and run it on the Apple TV. It uses the textures in `src/assets`, and its tests compare it with the browser game. After a change in `src`, carry it over and renew the reference values:

```sh
bun tv/golden/golden.ts tv/Core/Tests/PowerstageCoreTests/Golden/golden.json
swift test --package-path tv/Core
```

## Credits

Skies, snow, sand, bark and foliage textures and the boulders are CC0 from [Poly Haven](https://polyhaven.com), asphalt and grass textures CC0 from [ambientCG](https://ambientcg.com). The car is built and painted in code (`src/car`), with its body measured from [Toyota GR Yaris Rally WRC](https://sketchfab.com/3d-models/toyota-gr-yaris-rally-wrc-wwwvecarzcom-1c2ce5ff548f4ab49d72183d1e0f2afe) by [vecarz](https://sketchfab.com/heynic), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Trees, desert plants and sounds are generated in code. A private fan project, not affiliated with Toyota or the sponsors on the livery.
