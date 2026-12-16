#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d /private/tmp/FloatingTasks-release.XXXXXX)"
echo "Build directory $work"
version="$(plutil -extract CFBundleShortVersionString raw Packaging/Info.plist)"
name="任务看板-${version}-macOS"
dist="$work/$name"
app="$dist/任务看板.app"
bin="$app/Contents/MacOS/FloatingTasks"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" GPT下载
cp Packaging/Info.plist "$app/Contents/"
cp Packaging/使用说明.txt "$dist/"
cp LICENSE "$dist/"
cp Packaging/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
for arch in arm64 x86_64; do
    swiftc -O -whole-module-optimization -module-name FloatingTasks -target "$arch-apple-macos14.0" -module-cache-path /private/tmp/boardSwiftCache main.swift Board.swift Chats.swift Panel.swift -o "$work/$arch"
done
lipo -create "$work/arm64" "$work/x86_64" -output "$bin"
lipo "$bin" -verify_arch arm64 x86_64
codesign --force --options runtime -s - "$app"
codesign --verify --strict --all-architectures "$app"
ditto -c -k --norsrc --noextattr --keepParent "$dist" "$work/$name.zip"
ditto -x -k "$work/$name.zip" "$work/test"
codesign --verify --strict --all-architectures "$work/test/$name/任务看板.app"
ditto "$app" 任务看板.app
codesign --verify --strict --all-architectures 任务看板.app
cp "$work/$name.zip" GPT下载/
shasum -a 256 "GPT下载/$name.zip"
