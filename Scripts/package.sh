#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

version="${1:-0.3.5}"
build_number="${BUILD_NUMBER:-11}"
output="${DIST_DIR:-$root/dist}"
identity="${SIGN_IDENTITY:--}"
notary_profile="${NOTARY_PROFILE:-}"

if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || ! "$build_number" =~ ^[0-9]+$ ]]; then
    echo "Expected a numeric MAJOR.MINOR.PATCH version and numeric BUILD_NUMBER." >&2
    exit 2
fi
if [[ -n "$notary_profile" && "$identity" == "-" ]]; then
    echo "Notarization requires a Developer ID Application signing identity." >&2
    exit 2
fi

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
app="$scratch/Rozkladka.app"
executable="$app/Contents/MacOS/Rozkladka"
plist="$app/Contents/Info.plist"
mkdir -p "$(dirname "$executable")" "$app/Contents/Resources" "$output"
cp Resources/Info.plist "$plist"
cp Resources/Rozkladka.icns "$app/Contents/Resources/"
for localization in Resources/*.lproj; do
    cp -R "$localization" "$app/Contents/Resources/"
    plutil -lint "$localization"/*.strings
done
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $build_number" "$plist"

for arch in arm64 x86_64; do
    swift build --configuration release --arch "$arch" --product Rozkladka >&2
    bin_path="$(swift build --configuration release --arch "$arch" --show-bin-path)"
    cp "$bin_path/Rozkladka" "$scratch/Rozkladka-$arch"
done
lipo -create "$scratch/Rozkladka-arm64" "$scratch/Rozkladka-x86_64" -output "$executable"
chmod 755 "$executable"
lipo "$executable" -verify_arch arm64 x86_64
plutil -lint "$plist"

if [[ "$identity" == "-" ]]; then
    codesign --force --sign - --timestamp=none "$app"
else
    codesign --force --sign "$identity" --options runtime --timestamp "$app"
fi
codesign --verify --strict --verbose=2 "$app"

archive="Rozkladka-$version.zip"
ditto -c -k --keepParent "$app" "$scratch/$archive"
if [[ -n "$notary_profile" ]]; then
    xcrun notarytool submit "$scratch/$archive" --keychain-profile "$notary_profile" --wait
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    rm "$scratch/$archive"
    ditto -c -k --keepParent "$app" "$scratch/$archive"
fi

mv -f "$scratch/$archive" "$output/$archive"
(cd "$output" && shasum -a 256 "$archive" > "$archive.sha256")
echo "Built $output/$archive"
