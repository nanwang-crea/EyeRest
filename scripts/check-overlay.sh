#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/overlay-smoke
swiftc -parse-as-library -emit-module -emit-object -module-name EyeCore Sources/EyeCore/Core.swift -emit-module-path .build/overlay-smoke/EyeCore.swiftmodule -o .build/overlay-smoke/EyeCore.o
swiftc -parse-as-library -D OVERLAY_SMOKE -I .build/overlay-smoke Sources/EyeRest/AppModel.swift Sources/EyeRest/OverlayController.swift Sources/EyeRest/Views.swift scripts/OverlaySmoke.swift .build/overlay-smoke/EyeCore.o -o .build/overlay-smoke/check
.build/overlay-smoke/check
