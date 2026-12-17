#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source script/env.sh
mode="${1:-run}"
config="${CONFIGURATION:-debug}"
app="${DIST_DIR:-$PWD/dist}/MiraBar.app"
if [[ "$mode" != --build && "$mode" != --smoke ]]; then
  /usr/bin/pkill -x MiraBar 2>/dev/null || true
fi
args=(-c "$config")
if [[ "$config" == release ]]; then args+=(-debug-info-format none); fi
if [[ "${LOCAL_BUILD:-}" == 1 ]]; then args+=(--disable-sandbox); fi
swift build "${args[@]}" --product MiraBar
bin="$(swift build "${args[@]}" --show-bin-path)/MiraBar"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/MiraBar"
cp Resources/Info.plist "$app/Contents/"
cp -R Resources/*.lproj "$app/Contents/Resources/"
cp Resources/MiraBar.icns "$app/Contents/Resources/"
cp LICENSE "$app/Contents/Resources/"
codesign --force --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
case "$mode" in
 --build) echo "$app" ;;
 --smoke) /usr/bin/open -n -W "$app" --args --smoke-test "$PWD/dist/test.png"; test -s dist/test.png ;;
 --verify) /usr/bin/open -n "$app"; sleep 2; pgrep -x MiraBar ;;
 --debug) lldb "$app/Contents/MacOS/MiraBar" ;;
 --logs) /usr/bin/open -n "$app"; /usr/bin/log stream --info --predicate 'process == "MiraBar"' ;;
 --telemetry) /usr/bin/open -n "$app"; /usr/bin/log stream --info --predicate 'subsystem == "org.mirabar.desktop"' ;;
 run) /usr/bin/open -n "$app" ;;
 *) echo "Usage: $0 [--build|--smoke|--verify|--logs|--telemetry|--debug]"; exit 2 ;;
esac
