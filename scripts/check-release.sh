#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=dist/Axiligence.app
plist="$app/Contents/Info.plist"
resources="$app/Contents/Resources"
codesign --verify --deep --strict "$app"
for key in CFBundleName CFBundleDisplayName CFBundleExecutable; do
    test "$(plutil -extract "$key" raw "$plist")" = Axiligence
done
test "$(plutil -extract CFBundleIdentifier raw "$plist")" = studio.qssed.axiligence
test "$(plutil -extract CFBundleIconName raw "$plist")" = AppIcon
test -s "$resources/AppIcon.icns"
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
xcrun assetutil --info "$resources/Assets.car" > "$temp/assets"
grep -q 'IconImageStack' "$temp/assets"
grep -q 'AppIcon1024x1024' "$temp/assets"
for command in axiligence seldon; do
    "dist/bin/$command" --help > "$temp/$command"
    printf 'exit\n' | "dist/bin/$command" --cli --tools tools.example.yaml --system "Test" --temperature 0.3
    code=0
    "dist/bin/$command" --temperature 4 --prompt test 2>/dev/null || code=$?
    test "$code" = 2
done
cmp "$temp/axiligence" "$temp/seldon"
ditto -xk "dist/Axiligence-macos-$(uname -m).app.zip" "$temp"
codesign --verify --strict --deep "$temp/Axiligence.app"
for bundle in "$app" "$temp/Axiligence.app"; do
    help="$bundle/Contents/Resources/Axiligence_AxiligenceCore.bundle/Contents/Resources/Help"
    test -s "$help/catalog.json"
    for locale in en zh-Hans; do
        test "$(find "$help/$locale" -name '*.md' -type f | wc -l)" -eq 20
        diff -r "Sources/seldon/Resources/Help/$locale" "$help/$locale"
    done
done
echo "Release checks passed."
