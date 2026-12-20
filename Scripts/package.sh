#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export COPYFILE_DISABLE=1
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
out="$PWD/.build/release"
mkdir -p "$out"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/components" "$work/content"
cp Installer/*.html "$work/content/"
component() {
    local bundle="$1" path="$2" id="$3" name="$4"
    local root="$work/$name" plist="$work/$name.plist"
    codesign --verify --strict --deep ".build/$bundle"
    test "$(plutil -extract CFBundleShortVersionString raw ".build/$bundle/Contents/Info.plist")" = "$version"
    mkdir "$root"
    cp -R ".build/$bundle" "$root/"
    pkgbuild --analyze --root "$root" "$plist"
    plutil -replace 0.BundleIsRelocatable -bool false "$plist"
    plutil -replace 0.BundleOverwriteAction -string upgrade "$plist"
    pkgbuild --root "$root" --component-plist "$plist" --identifier "$id" --version "$version" \
        --ownership recommended --install-location "$path" "$work/components/$name.pkg"
}
component "Skydive ID.app" /Applications local.voicefilter.mac.app App
component SkydiveMic.driver /Library/Audio/Plug-Ins/HAL local.voicefilter.SkydiveMic.pkg Mic
args=()
if [[ -n "${INSTALLER_SIGN_ID:-}" || -n "${APP_SIGN_ID:-}" ]]; then
    : "${INSTALLER_SIGN_ID:?Set both signing identities}" "${APP_SIGN_ID:?Set both signing identities}"
    args=(--sign "$INSTALLER_SIGN_ID" --timestamp)
fi
pkg="Skydive-ID-$version.pkg"
productbuild --distribution Installer/Distribution.xml --resources "$work/content" \
    --package-path "$work/components" ${args[@]+"${args[@]}"} "$work/$pkg"
pkgutil --expand-full "$work/$pkg" "$work/check"
for entry in "App:Skydive ID.app" "Mic:SkydiveMic.driver"; do
    componentDir="$work/check/${entry%%:*}.pkg"
    test ! -e "$componentDir/Scripts"
    payload="$componentDir/Payload/${entry#*:}"
    codesign --verify --deep --strict "$payload"
    cmp "$payload/Contents/Info.plist" ".build/${entry#*:}/Contents/Info.plist"
    for bin in "$payload"/Contents/MacOS/*; do for arch in arm64 x86_64; do lipo -archs "$bin" | grep -qw "$arch"; done; done
done
codesign -d --entitlements - --xml "$work/check/App.pkg/Payload/Skydive ID.app" > "$work/app.plist"
test "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.device.audio-input' "$work/app.plist")" = true
for model in Vendor/Models/*.onnx; do
    cmp "$model" "$work/check/App.pkg/Payload/Skydive ID.app/Contents/Resources/$(basename "$model")"
done
mv -f "$work/$pkg" "$out/$pkg"
(cd "$out" && shasum -a 256 "$pkg" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
