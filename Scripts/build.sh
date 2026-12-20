#!/bin/bash
# Rebuild both architectures without any installed copy of Skydive ID.
set -euo pipefail
cd "$(dirname "$0")/.."
export COPYFILE_DISABLE=1
shasum -a 256 -c Vendor/SHA256SUMS
for plist in Resources/Info.plist Driver/Info.plist Resources/SkydiveID.entitlements; do plutil -lint "$plist"; done
app=".build/Skydive ID.app"
driver=".build/SkydiveMic.driver"
mkdir -p .build/cache
rm -rf "$app" "$driver"
mkdir -p "$app/Contents/"{MacOS,Frameworks,Resources/licenses} "$driver/Contents/MacOS"
cp Resources/Info.plist "$app/Contents/"
cp Driver/Info.plist "$driver/Contents/"
cp Resources/Voice.icns Vendor/Models/*.onnx "$app/Contents/Resources/"
cp Vendor/Frameworks/*.dylib "$app/Contents/Frameworks/"
cp Vendor/Licenses/* THIRD_PARTY.md "$app/Contents/Resources/licenses/"
build_arch() {
    local arch="$1"
    xcrun clang -target "$arch-apple-macos14" -O2 -Wall -Werror -std=c11 -bundle \
        Driver/SkydiveMic.c -framework CoreAudio -framework CoreFoundation -o ".build/mic-$arch"
    xcrun swiftc -target "$arch-apple-macosx14.0" -swift-version 5 -O \
        -module-cache-path .build/cache -import-objc-header Vendor/Include/api.h \
        -LVendor/Frameworks -lsherpa-onnx-c-api -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
        Sources/*.swift -o ".build/app-$arch"
}
build_arch arm64 & arm=$!
build_arch x86_64 & intel=$!
status=0
wait "$arm" || status=1
wait "$intel" || status=1
test "$status" = 0
lipo -create .build/app-{arm64,x86_64} -output "$app/Contents/MacOS/Skydive ID"
lipo -create .build/mic-{arm64,x86_64} -output "$driver/Contents/MacOS/SkydiveMic"
sign=(--force --sign -)
if [[ -n "${APP_SIGN_ID:-}" ]]; then sign=(--force --sign "$APP_SIGN_ID" --options runtime --timestamp); fi
for part in "$app"/Contents/Frameworks/*.dylib "$driver"; do
    codesign "${sign[@]}" "$part"
done
codesign "${sign[@]}" --entitlements Resources/SkydiveID.entitlements "$app"
for part in "$app" "$driver"; do codesign --verify --strict --deep "$part"; done
"$app/Contents/MacOS/Skydive ID" --self-test
