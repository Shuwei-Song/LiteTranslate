#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
if [[ ${1:-} == test ]]; then
  swiftc Sources/{Text,Dictionary,Services,Result}.swift Tests/main.swift -o .build/tests
  shift
  exec .build/tests "$@"
fi
app=dist/LiteTranslate.app
mkdir -p "$app/Contents/"{MacOS,Resources}
cp Info.plist "$app/Contents/"
cp Resources/* "$app/Contents/Resources/"
binary="$app/Contents/MacOS/LiteTranslate"
for arch in arm64 x86_64; do
  swiftc -target "$arch-apple-macos15.0" -Osize -whole-module-optimization Sources/*.swift -o ".build/$arch"
done
lipo -create .build/{arm64,x86_64} -output "$binary"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" dist/LiteTranslate.zip
du -sh "$app" dist/LiteTranslate.zip
