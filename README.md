# Powerstage

A rally game for Apple TV in Swift and Metal, played with a game controller. The career starts in a Golf GTI and goes through four seasons to a Toyota GR Yaris Rally1, with a Volvo 240 Turbo, Ford Escort, Lancia Delta, Subaru Impreza and Audi Sport Quattro S1 to buy on the way and engine, gearbox, dampers and more to upgrade. The stages are a snowy forest, a sandy desert, a tarmac mountain pass, and three built from map data: Colin's Crest in Sweden, Ouninpohja in Finland and Col de Turini in France. All of them can be driven by day or by night. Every day also has a new stage of its own, and there are sponsor goals, trophies and liveries to earn.

Open `PowerstageTV.xcodeproj` in Xcode, set your own team and run it on the Apple TV. The schemes `PowerstagePad` and `PowerstageMac` build the same game for iPad and Mac, also played with a controller.

`Core` holds the driving, roads and scenery, `Render` the Metal renderer and game flow, `Audio` the sound and `App` the app for all three.

```sh
swift test --package-path Core
swift test --package-path Audio
```

## Browser version

The game began in the browser, and that version is still playable at [powerstage.gustaf.dev](https://powerstage.gustaf.dev). It lives in `web` and no longer gets new features. It runs on WebGL2 through a small engine of its own in `web/src/engine`, whose lighting model follows [three.js](https://github.com/mrdoob/three.js) (MIT).

```sh
cd web
bun install
bun dev          # dev server
bun run build    # dist/, static HTML, JS and assets
bun run single   # powerstage.html, one file that runs by double-clicking it
```

W A S D or arrows drive, Space is the handbrake, C changes camera, R puts the car back on the road, Backspace restarts the stage, G hides the ghost, M mutes, P pauses. On a gamepad: left stick, RT and LT, A for the handbrake, Y camera, X back to the road, View restarts, Menu pauses. On a phone: tilt to steer, with gas, brake and handbrake on the screen. The menus work with all of them. Your best run on each stage comes back as a ghost, kept in the browser together with your settings. Sound starts muted on localhost, from a file and with `?debug` or `?autopilot`. `?stage=sand` opens the desert stage and `?stage=tarmac` the mountain pass, `?autopilot` lets the car drive itself.

## Credits

Skies, snow, sand, bark and foliage textures and the boulders are CC0 from [Poly Haven](https://polyhaven.com), asphalt and grass textures CC0 from [ambientCG](https://ambientcg.com). The car is built and painted in code (`src/car`), with its body measured from [Toyota GR Yaris Rally WRC](https://sketchfab.com/3d-models/toyota-gr-yaris-rally-wrc-wwwvecarzcom-1c2ce5ff548f4ab49d72183d1e0f2afe) by [vecarz](https://sketchfab.com/heynic), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Trees, desert plants, the other cars and sounds are generated in code. A private fan project, not affiliated with the car makers or the sponsors on the liveries.

Map data © OpenStreetMap contributors, available under the [Open Database License](https://www.openstreetmap.org/copyright). The road tables in `Core/Sources/PowerstageCore/Routes` are available under the same license.

Ouninpohja heights: contains data from the National Land Survey of Finland, elevation model 2 m, 2018, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

Col de Turini heights: IGN, [RGE ALTI®](https://geoservices.ign.fr/rgealti), updated 1 October 2026, [Licence Ouverte 2.0](https://www.etalab.gouv.fr/licence-ouverte-open-licence/).

Vargåsen heights: Copernicus DEM GLO-90, © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018, provided under COPERNICUS by the European Union and ESA; all rights reserved. Served by [Open-Meteo](https://open-meteo.com).
