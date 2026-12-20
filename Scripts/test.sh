#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="Skydive ID.app"
driver="SkydiveMic.driver"
work="$PWD/.build/tests"
rm -rf "$work"
mkdir -p "$work"
cp Vendor/Models/*.onnx "$work/"
xcrun clang -std=c11 -Wall -Werror Tests/DriverTests.c -framework CoreAudio -framework CoreFoundation -o "$work/DriverTests"
"$work/DriverTests" "$PWD/.build/$driver/Contents/MacOS/SkydiveMic"
(cd "$work" && python3 ../../Tests/synthetic.py)
common=(-target "$(uname -m)-apple-macosx14.0" -swift-version 5 -module-cache-path .build/cache)
audio=(-import-objc-header Vendor/Include/api.h -LVendor/Frameworks -lsherpa-onnx-c-api
       -Xlinker -rpath -Xlinker "@executable_path/../$app/Contents/Frameworks")
sources=()
for path in Sources/*.swift; do
    if [[ "$path" != Sources/SkydiveID.swift ]]; then sources+=("$path"); fi
done
run() {
    local name=$1
    shift
    xcrun swiftc "${common[@]}" "$@" -o "$work/$name"
    (cd "$work" && "./$name")
}
run Icons Sources/Fingerprint.swift Tests/iconTest.swift
run Prompt "${audio[@]}" -D PROMPT_TESTS "${sources[@]}" Tests/promptTest.swift
run Routing "${audio[@]}" -D ROUTE_TESTS "${sources[@]}" Tests/{menuTest,routeTest}.swift
run Stream "${audio[@]}" Sources/{Gate,TouchStream}.swift Tests/touchTest.swift
