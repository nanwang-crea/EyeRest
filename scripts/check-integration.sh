#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
echo 'GUI smoke: briefly displays real fullscreen overlays; isolated process and defaults suite.'
BUILD="$PWD/.build/integration-smoke"
mkdir -p "$BUILD/module-cache"
export CLANG_MODULE_CACHE_PATH="$BUILD/module-cache"
swiftc -parse-as-library -emit-module -emit-object -module-name EyeCore Sources/EyeCore/Core.swift -emit-module-path "$BUILD/EyeCore.swiftmodule" -o "$BUILD/EyeCore.o"
# Exclude only the SwiftUI @main; compile the unmodified production delegate/UI chain.
set --
for source in Sources/EyeRest/*.swift; do
    case "$source" in */EyeRestApp.swift) ;; *) set -- "$@" "$source" ;; esac
done
swiftc -parse-as-library -I "$BUILD" "$@" scripts/AppIntegrationSmoke.swift "$BUILD/EyeCore.o" -o "$BUILD/check"
"$BUILD/check"
