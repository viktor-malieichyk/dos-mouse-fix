#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p out
exec 2>>out/build.log
trap 'echo "$(date) Build failed" >&2' EXIT
tmp=$(mktemp -d out/work.XXXXXX)
app="DOS Mouse Fix.app"
bundle="$tmp/$app/Contents"
mkdir -p "$bundle/MacOS" "$bundle/Resources" "$tmp/MouseFix.iconset"
cp Info.plist "$bundle/"
swift Icon.swift "$tmp/MouseFix.iconset"
iconutil -c icns "$tmp/MouseFix.iconset" -o "$bundle/Resources/MouseFix.icns"
# Compile each architecture separately, then combine them into one executable.
for arch in arm64 x86_64; do
    swiftc -O -target "$arch-apple-macos13.0" Patcher.swift App.swift -o "$tmp/$arch"
done
lipo -create "$tmp/arm64" "$tmp/x86_64" -output "$bundle/MacOS/MouseFix"
# Package only the fresh app and README. Local backups stay outside the ZIP.
cp README.md "$tmp/"
(cd "$tmp" && zip -qr "DOS-Mouse-Fix.zip" "$app" README.md)
mv "$tmp/DOS-Mouse-Fix.zip" out/
if [ -d "out/$app" ]; then mv "out/$app" "$tmp/previous.app"; fi
mv "$tmp/$app" out/
python3 -c 'import shutil, sys; shutil.rmtree(sys.argv[1])' "$tmp"
trap - EXIT
echo "Built out/DOS-Mouse-Fix.zip"
