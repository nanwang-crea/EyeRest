#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
BUILD="$PWD/.build/runtime-smoke"
mkdir -p "$BUILD/module-cache"
export CLANG_MODULE_CACHE_PATH="$BUILD/module-cache"
swiftc -parse-as-library -emit-module -emit-object -module-name EyeCore Sources/EyeCore/Core.swift -emit-module-path "$BUILD/EyeCore.swiftmodule" -o "$BUILD/EyeCore.o"
swiftc -parse-as-library -I "$BUILD" Sources/EyeRest/AppModel.swift Sources/EyeRest/RuntimeDriver.swift scripts/RuntimeSmoke.swift "$BUILD/EyeCore.o" -o "$BUILD/check"
"$BUILD/check"
