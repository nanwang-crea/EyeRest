#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/model-smoke
swiftc -parse-as-library -emit-module -emit-object -module-name EyeCore Sources/EyeCore/Core.swift -emit-module-path .build/model-smoke/EyeCore.swiftmodule -o .build/model-smoke/EyeCore.o
swiftc -parse-as-library -D APP_MODEL_SMOKE -I .build/model-smoke Sources/EyeRest/AppModel.swift scripts/AppModelSmoke.swift .build/model-smoke/EyeCore.o -o .build/model-smoke/check
.build/model-smoke/check
