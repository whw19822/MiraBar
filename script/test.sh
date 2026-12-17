#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source script/env.sh
args=(--disable-xctest)
if [[ "${LOCAL_BUILD:-}" == 1 ]]; then args+=(--disable-sandbox); fi
dev="$(xcode-select -p)"
if [[ -f "$dev/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib" ]]; then
    args+=(-Xlinker -rpath -Xlinker "$dev/Library/Developer/usr/lib" -Xlinker -rpath -Xlinker "$dev/Library/Developer/Frameworks" -Xswiftc -plugin-path -Xswiftc "$dev/usr/lib/swift/host/plugins/testing")
    export DYLD_FRAMEWORK_PATH="$dev/Library/Developer/Frameworks${DYLD_FRAMEWORK_PATH:+:$DYLD_FRAMEWORK_PATH}"
fi
swift test "${args[@]}"
