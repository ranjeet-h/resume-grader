#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app="$PWD/dist/Resume Grader.app"
contents="$app/Contents"
# Build a fresh bundle so portable dependencies never leak into a local build.
if [[ -d "$contents" ]]; then
  rm -f "$contents/MacOS/node"
fi
mkdir -p "$contents/MacOS" "$contents/Resources"
cat > "$contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIconFile</key><string>Grader.icns</string>
<key>CFBundleName</key><string>Resume Grader</string>
<key>CFBundleIdentifier</key><string>dev.resumegrader.desktop</string>
<key>CFBundleExecutable</key><string>ResumeGrader</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
pnpm exec esbuild src/desktop.ts --bundle --platform=node --target=node22 --format=cjs --outfile="$contents/Resources/desktop.cjs"
plutil -insert NodeExecutable -string "$(command -v node)" "$contents/Info.plist"
mkdir -p dist/Grader.iconset
swift mac/Icon.swift dist/Grader.iconset
iconutil -c icns dist/Grader.iconset -o "$contents/Resources/Grader.icns"
swiftc -target "$(uname -m)-apple-macos14.0" -parse-as-library mac/Grader.swift mac/Reading.swift mac/Keys.swift mac/Review.swift mac/Details.swift mac/Sheets.swift -o "$contents/MacOS/ResumeGrader"
codesign --force --sign - "$app"
echo "$app"
