#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -m) == arm64 ]] || { echo "Build the Apple Silicon package on an arm64 Mac." >&2; exit 1; }

# Pin the portable runtime independently of the developer's Node installation.
version=v24.24.0
runtime="node-$version-darwin-arm64"
archive="$runtime.tar.gz"
checksum=a729e07b7a04780eaf657544ab0a6d6c25a64a06f835cbc4caf50d9fe4126e14
mkdir -p dist/runtime
(
  cd dist/runtime
  if [[ ! -f "$archive" ]]; then
    curl -fSL --retry 2 "https://nodejs.org/dist/$version/$archive" -o "$archive.part"
    mv "$archive.part" "$archive"
  fi
  echo "$checksum  $archive" | shasum -a 256 -c -
  tar -xzf "$archive" "$runtime/bin/node" "$runtime/LICENSE"
  codesign --verify --strict "$runtime/bin/node"
)
app="dist/Resume Grader.app"
contents="$app/Contents"
licenses="$contents/Resources/Licenses"
mkdir -p "$licenses"
cp "dist/runtime/$runtime/bin/node" "$contents/MacOS/node"
cp "dist/runtime/$runtime/LICENSE" "$licenses/Node.txt"
cp node_modules/dotenv/LICENSE "$licenses/dotenv.txt"
cp node_modules/zod/LICENSE "$licenses/zod.txt"
cp LICENSE "$licenses/Resume-Grader.txt"
cp NOTICE "$licenses/NOTICE.txt"
plutil -remove NodeExecutable "$contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
zipName=Resume-Grader-macOS-arm64.zip
ditto -c -k --norsrc --keepParent "$app" "dist/$zipName"
mv "dist/$zipName" "$zipName"
shasum -a 256 "$zipName"
