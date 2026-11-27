#!/bin/bash
# Takes the README screenshots: demo data, in English, cropped to the panel.
# Usage: tools/screenshots.sh   (the plugin must be enabled in the bar)
set -euo pipefail
cd "$(dirname "$0")/.."
dest=assets/screenshots
mkdir -p "$dest"
# Shots go to a temporary folder first: any file written inside the plugin
# makes Omarchy reload it, which would end the demo mid-way.
out=$(mktemp -d)

ipc() { omarchy-shell 42-compagnon "$@"; }

# Waits until the panel's card stops moving (three equal reads in a row),
# then prints "x y w h".
card_rect() {
  local prev="" rect="" same=0
  for _ in $(seq 1 60); do
    sleep 0.3
    rect=$(ipc panelRect)
    if [[ -n $rect && $rect == "$prev" ]]; then
      same=$((same + 1))
      (( same >= 2 )) && break
    else
      same=0
    fi
    prev=$rect
  done
  [[ -n $rect ]] || { echo "the panel did not open" >&2; return 1; }
  python3 -c 'import json, sys; d = json.loads(sys.argv[1]); print(d["x"], d["y"], d["w"], d["h"])' "$rect"
}

# Each tab from a closed panel: a panel that changes content while open
# moves and resizes, and a request during its opening animation closes it.
shoot() {
  local tab=$1 name=$2 x y w h
  ipc close
  sleep 0.8
  ipc tab "$tab"
  read -r x y w h < <(card_rect)
  sleep 1.5          # let it settle: a request during the opening animation closes the panel
  grim -g "$x,$y ${w}x$h" "$out/$name.png"
  echo "$name.png  (${w}x$h)"
}

run() {
  ipc close
  sleep 0.8
  ipc demo on
  sleep 1.5
  shoot focus focus
  shoot study study
  shoot agenda agenda
  shoot exam exam
  shoot settings settings
  shoot welcome welcome
}

# Back to the real data whatever happens. Not with an EXIT trap: bash also
# runs it when the $(...) subshells above exit, which ended the demo early.
trap 'ipc close; ipc demo off; exit 130' INT TERM
set +e
( set -e; run )
status=$?
ipc close
ipc demo off
if (( status == 0 )); then
  cp "$out"/*.png "$dest"/
  echo "saved in $dest/"
fi
rm -rf "$out"
exit $status
