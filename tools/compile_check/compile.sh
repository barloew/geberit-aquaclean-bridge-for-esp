#!/usr/bin/env bash
# Compiles the working tree (uncommitted changes included) for the AtomS3 Lite. Run setup.sh once first.
# Usage: tools/compile_check/compile.sh mqtt|api [language] [esphome version]
#   HOMEKIT=1         build Apple Home in, as the web-installer images do
#   IDF=5.5.6         another ESP-IDF than the ESPHome version recommends
# Exit code 0 = the firmware compiles and links.
set -uo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
WORK=${AQUACLEAN_CC:-$HOME/.cache/aquaclean-compile-check}
ROUTE=${1:?mqtt or api}; LANGUAGE_CODE=${2:-nl}
VER=${3:-$(sed -n 's/.*pip install esphome==//p' "$REPO/.github/workflows/validate.yml")}
DIR="$WORK/build-$ROUTE-$VER${HOMEKIT:+-homekit}${IDF:+-idf$IDF}"
mkdir -p "$DIR" "$WORK/dl"
rm -rf "$DIR/components" "$DIR/packages" "$DIR/homekit_sdk"
cp -r "$REPO/components" "$REPO/packages" "$REPO/homekit_sdk" "$DIR/"

cat > "$DIR/compile-check.yaml" <<EOF
substitutions: {name: aquaclean-compilecheck, friendly_name: CC, language: $LANGUAGE_CODE, maintenance_disclaimer_accepted: "false"}
esphome: {name: "\${name}", friendly_name: "\${friendly_name}"}
packages:
  board: !include packages/board-atoms3-lite.yaml
  aquaclean: !include packages/aquaclean.yaml
  route: !include packages/route_$ROUTE.yaml
external_components: [{source: {type: local, path: components}, components: [geberit_aquaclean]}]
logger:
ota: [{platform: esphome, password: !secret aquaclean_ota_password}]
wifi: {ssid: !secret wifi_ssid, password: !secret wifi_password}
EOF
[ -n "${HOMEKIT:-}" ] && echo 'geberit_aquaclean: {homekit: {enabled: true, runtime_toggle: true}}' >> "$DIR/compile-check.yaml"
[ -n "${IDF:-}" ] && echo "esp32: {framework: {type: esp-idf, version: $IDF}}" >> "$DIR/compile-check.yaml"
cat > "$DIR/secrets.yaml" <<EOF
wifi_ssid: dummy
wifi_password: dummydummy
aquaclean_ota_password: dummy
aquaclean_api_key: "$(head -c 32 /dev/zero | tr '\0' 'A' | base64)"
EOF

# dl.espressif.com may be blocked: serve empty pip constraint files ourselves
for v in 5.5 6.0 6.1 6.2; do : > "$WORK/dl/espidf.constraints.v$v.txt"; done
python3 -m http.server 0 --bind 127.0.0.1 -d "$WORK/dl" > "$WORK/http.log" 2>&1 &
HTTP=$!; trap 'kill $HTTP 2>/dev/null' EXIT
for _ in $(seq 50); do PORT=$(sed -n 's/.*port \([0-9]*\).*/\1/p' "$WORK/http.log"); [ -n "$PORT" ] && break; sleep 0.1; done
export ESP_IDF_CONSTRAINTS_MIRRORS="http://127.0.0.1:$PORT/espidf.constraints.v{VERSION}.txt"
export NO_PROXY="127.0.0.1,localhost,${NO_PROXY:-}" no_proxy="127.0.0.1,localhost,${no_proxy:-}"
export IDF_COMPONENT_LOCAL_STORAGE_URL="file://$WORK/store/"

ELF="$DIR/.esphome/build/aquaclean-compilecheck/build/aquaclean-compilecheck.elf"
rm -f "$ELF"
cd "$DIR" && PYTHONUNBUFFERED=1 "$WORK/esphome-$VER/bin/esphome" compile compile-check.yaml > build.log 2>&1
RC=$?
# ESPHome 2026.10/2026.11 fail in the size report after linking ("No such option '--ng'"): that is not a code error
if [ $RC -eq 0 ] || { [ -s "$ELF" ] && grep -q "No such option '--ng'" build.log; }; then
  echo "GREEN  $ROUTE, ESPHome $VER${HOMEKIT:+, HomeKit}${IDF:+, ESP-IDF $IDF}: $ELF"; exit 0
fi
echo "RED    $ROUTE, ESPHome $VER${HOMEKIT:+, HomeKit}${IDF:+, ESP-IDF $IDF}: $DIR/build.log"
ERRORS=$(grep -E "error:|undefined reference|ERROR" build.log | sed -E "s#$DIR/.esphome/build/[^/]*/##" | sort -u | head -20)
if [ -n "$ERRORS" ]; then echo "$ERRORS"; else tail -20 build.log; fi   # no compiler error: the configuration failed
exit 1
