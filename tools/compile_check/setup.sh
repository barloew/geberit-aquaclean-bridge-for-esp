#!/usr/bin/env bash
# One-time setup of the local compile check in an empty environment (see CLAUDE.md, "Compiling the firmware").
# Usage: tools/compile_check/setup.sh [esphome version]   (default: the version CI uses)
set -euo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
WORK=${AQUACLEAN_CC:-$HOME/.cache/aquaclean-compile-check}
VER=${1:-$(sed -n 's/.*pip install esphome==//p' "$REPO/.github/workflows/validate.yml")}
PY=${PYTHON:-python3}
mkdir -p "$WORK/git"

# ESPHome, one venv per version, and the tools for the registry copy
[ -x "$WORK/esphome-$VER/bin/esphome" ] || { "$PY" -m venv "$WORK/esphome-$VER"; "$WORK/esphome-$VER/bin/pip" -q install "esphome==$VER"; }
[ -x "$WORK/pack/bin/python" ] || { "$PY" -m venv "$WORK/pack"; "$WORK/pack/bin/pip" -q install idf-component-manager pyyaml; }

# Sources of the registry components, from their own repositories
export GIT_TERMINAL_PROMPT=0
get() { [ -d "$WORK/git/$1" ] || git -c advice.detachedHead=false clone -q --depth 1 ${3:+-b "$3"} "https://github.com/$2" "$WORK/git/$1"; }
for v in 1.14.0 1.15.0 1.16.1; do get "mdns-$v" espressif/esp-protocols "mdns-v$v"; done
for v in 1.0.0 1.2.0; do get "mqtt-$v" espressif/esp-mqtt "v$v"; done
get multipart-parser zorxx/multipart-parser
get arduinojson bblanchon/ArduinoJson v7.4.3
get noise-c esphome/noise-c v0.1.31
if [ ! -d "$WORK/git/idf-extra-components" ]; then
  git clone -q --filter=blob:none https://github.com/espressif/idf-extra-components "$WORK/git/idf-extra-components"
fi
git -C "$WORK/git/idf-extra-components" submodule -q update --init --depth 1 libsodium/libsodium

"$WORK/pack/bin/python" "$REPO/tools/compile_check/pack_components.py" "$WORK"
echo "Ready: tools/compile_check/compile.sh mqtt|api [language] [esphome version]"
