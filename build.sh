#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
if [[ ${1:-} == test ]]; then
  swiftc Sources/{Text,Dictionary,Services,Result}.swift Tests/main.swift -o .build/tests
  shift
  exec .build/tests "$@"
fi
app=.build/LiteTranslate.app
mkdir -p "$app/Contents/"{MacOS,Resources}
cp Info.plist "$app/Contents/"
cp Resources/* "$app/Contents/Resources/"
binary="$app/Contents/MacOS/LiteTranslate"
swiftc -target arm64-apple-macos15.0 -Osize -whole-module-optimization Sources/*.swift -o "$binary"
codesign --force --sign "${LITETRANSLATE_SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
./check-update.sh /Applications/LiteTranslate.app "$app"
mkdir -p dist
ditto -c -k --keepParent "$app" .build/LiteTranslate.zip
mv .build/LiteTranslate.zip dist/
if [[ -e dist/LiteTranslate.app ]]; then
  old=$(mktemp -d .build/previous.XXXXXX)
  mv dist/LiteTranslate.app "$old/"
fi
mv "$app" dist/
app=dist/LiteTranslate.app
du -sh "$app" dist/LiteTranslate.zip
