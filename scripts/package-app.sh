#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
dist="${DIST_DIR:-dist}"
bin="$(swift build -c release --show-bin-path)"
mkdir -p "$dist"
stage=$(mktemp -d "$dist/.app.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Axiligence.app"
res="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$res/tools"
cp "$bin/axiligence" "$app/Contents/MacOS/Axiligence"
ln -s Axiligence "$app/Contents/MacOS/seldon"
cp -R "$bin/Axiligence_AxiligenceCore.bundle" "$res/"
cp tools.example.yaml "$res/"
cp tools/*.py "$res/tools/"
xcrun actool "$PWD/Branding/AppIcon.icon" "$PWD/Branding/Assets.xcassets" \
    --compile "$(cd "$res" && pwd)" --platform macosx --target-device mac \
    --minimum-deployment-target 15.0 --app-icon AppIcon \
    --accent-color AccentColor --output-partial-info-plist "$(cd "$stage" && pwd)/icon.plist" \
    --output-format human-readable-text
cp Branding/Info.plist "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Merge $stage/icon.plist" "$app/Contents/Info.plist"
test -s "$res/AppIcon.icns" && test -s "$res/Assets.car"
xattr -cr "$app"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict --deep "$app"
if [[ -e "$dist/Axiligence.app" ]]; then
  mv "$dist/Axiligence.app" "$stage/previous.app"
fi
mv "$app" "$dist/"
ditto -c -k --keepParent "$dist/Axiligence.app" "$dist/Axiligence-macos-$(uname -m).app.zip"
mkdir -p "$dist/bin"
for command in axiligence seldon; do
  ln -sf ../Axiligence.app/Contents/MacOS/Axiligence "$dist/bin/$command"
done
echo "$dist/Axiligence.app"
