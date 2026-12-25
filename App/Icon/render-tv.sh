#!/bin/sh
# Needs librsvg (rsvg-convert).
set -eu
cd "$(dirname "$0")"
art=AppIcon.icon/Assets
brand=TV.xcassets/Brand.brandassets
sky='<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffa21f"/><stop offset="1" stop-color="#ff7a0a"/></linearGradient><rect x="-2000" width="4600" height="1024" fill="url(#sky)"/>'

shapes() {
  for name in "$@"; do sed -E 's/^<svg[^>]*>//; s/<\/svg>$//' "$art/$name.svg"; done
}

render() {
  printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="%s">%s</svg>' "$1" "$4" | rsvg-convert -w "$2" -o "$3"
}

stack() {
  render "$card" "$2" "$brand/$1.imagestack/Sky.imagestacklayer/Content.imageset/sky$3.png" "$sky"
  render "$card" "$2" "$brand/$1.imagestack/Forest.imagestacklayer/Content.imageset/forest$3.png" "$(shapes forest)"
  render "$card" "$2" "$brand/$1.imagestack/Car.imagestacklayer/Content.imageset/car$3.png" "$(shapes car glass paint stripe lamps)"
  render "$card" "$2" "$brand/$1.imagestack/Snow.imagestacklayer/Content.imageset/snow$3.png" "$(shapes snow)"
}

shelf() {
  name=$(sed -E 's/^<svg[^>]*>//; s/<\/svg>$//' wordmark.svg)
  scene="$sky$(shapes forest car glass paint stripe lamps snow)<g transform=\"$4\">$name</g>"
  render "$2" "$3" "$brand/$1.imageset/shelf.png" "$scene"
  render "$2" $(($3 * 2)) "$brand/$1.imageset/shelf@2x.png" "$scene"
}

card="-238 84 1500 900"
stack "App Icon" 400 ""
stack "App Icon" 800 "@2x"
stack "App Icon - App Store" 1280 ""
shelf "Top Shelf Image" "-1170 84 2400 900" 1920 "translate(-1040 440) scale(0.6)"
shelf "Top Shelf Image Wide" "-1690 84 2900 900" 2320 "translate(-1530 440) scale(0.88)"
