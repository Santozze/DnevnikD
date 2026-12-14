#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
output_dir="${1:-$project_root/dist}"
mkdir -p "$output_dir"
output_dir="$(cd "$output_dir" && pwd)"

if [[ "$(uname -s)" != Darwin ]] || ! command -v xcodebuild >/dev/null; then
    echo "This script requires macOS and Xcode. Use the Build unsigned IPA GitHub Actions workflow." >&2
    exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
xcodebuild     -project "$project_root/Dnevnik.xcodeproj"     -scheme Dnevnik -configuration Release     -sdk iphoneos -destination 'generic/platform=iOS'     -derivedDataPath "$work/Build"     CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=     build

mkdir -p "$work/staging/Payload"
app="$work/staging/Payload/Dnevnik.app"
ditto "$work/Build/Build/Products/Release-iphoneos/Dnevnik.app" "$app"
if codesign -d "$app" >/dev/null 2>&1; then
    codesign --remove-signature "$app"
fi
rm -rf "$app/_CodeSignature"
rm -f "$app/embedded.mobileprovision"

test -x "$app/Dnevnik"
extension="$app/PlugIns/NextLesson.appex"
test -d "$extension"
test -f "$extension/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleShortVersionString 1.0' "$app/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleShortVersionString 1.0' "$extension/Info.plist"
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Info.plist")" = 1.0
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$extension/Info.plist")" = 1.0
extension_executable="$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$extension/Info.plist")"
test -x "$extension/$extension_executable"

xcrun lipo "$app/Dnevnik" -verify_arch arm64
xcrun vtool -show-build "$app/Dnevnik" > "$work/platform"
grep -Eq 'platform[[:space:]]+IOS([[:space:]]|$)' "$work/platform"
if codesign -d "$app" >/dev/null 2>&1; then
    echo "The application is still signed." >&2
    exit 1
fi
/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist"
test "$(/usr/libexec/PlistBuddy -c 'Print MinimumOSVersion' "$app/Info.plist")" = 16.0
ditto -c -k --norsrc --keepParent "$work/staging/Payload" "$work/Dnevnik-unsigned.ipa"
zipinfo -1 "$work/Dnevnik-unsigned.ipa" > "$work/entries"
grep -Fxq 'Payload/Dnevnik.app/Info.plist' "$work/entries"
grep -Fxq 'Payload/Dnevnik.app/Dnevnik' "$work/entries"
grep -Fxq 'Payload/Dnevnik.app/PlugIns/NextLesson.appex/Info.plist' "$work/entries"
unzip -tq "$work/Dnevnik-unsigned.ipa"
mv "$work/Dnevnik-unsigned.ipa" "$output_dir/Dnevnik-unsigned.ipa"
