#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
BUILD=$(mktemp -d)
trap 'rm -rf "$BUILD"' EXIT

APP="$BUILD/payload/Applications/日夜电源.app"
mkdir -p "$APP/Contents/MacOS" "$BUILD/scripts" dist
cp app/Info.plist "$APP/Contents/Info.plist"
ditto app/Resources "$APP/Contents/Resources"
for directory in app/Resources/*.lproj; do
  locale_dir="$BUILD/installer-resources/${directory##*/}"
  mkdir -p "$locale_dir"
  sed -n '/^"DayNight" = /p' "$directory/Localizable.strings" > "$locale_dir/Localizable.strings"
done
SDK=$(xcrun --sdk macosx --show-sdk-path)
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' app/Info.plist)
for arch in arm64 x86_64; do
  xcrun swiftc -parse-as-library -O -sdk "$SDK" -target "$arch-apple-macosx13.0" \
    app/DayNight.swift -o "$BUILD/DayNight-$arch"
done
xcrun lipo -create "$BUILD/DayNight-arm64" "$BUILD/DayNight-x86_64" -output "$APP/Contents/MacOS/DayNight"
codesign --force --sign - "$APP"

cp daynight-power install.sh local.daynight.plist "$BUILD/scripts/"
cat > "$BUILD/scripts/postinstall" <<'SCRIPT'
#!/bin/bash
set -e
if [[ "$3" != / ]]; then
  echo "Install DayNight on the current startup volume." >&2
  exit 1
fi
exec /bin/bash "$(dirname "$0")/install.sh"
SCRIPT
chmod 755 "$BUILD/scripts/postinstall"

pkgbuild --analyze --root "$BUILD/payload" "$BUILD/components.plist"
/usr/libexec/PlistBuddy -c 'Set :0:BundleIsRelocatable false' "$BUILD/components.plist"
pkgbuild --root "$BUILD/payload" --component-plist "$BUILD/components.plist" \
  --scripts "$BUILD/scripts" --install-location / \
  --identifier local.daynight.package --version "$VERSION" "$BUILD/component.pkg"
cat > "$BUILD/distribution.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>DayNight</title>
  <domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>
  <allowed-os-versions><os-version min="13.0"/></allowed-os-versions>
  <options hostArchitectures="arm64,x86_64"/>
  <choices-outline><line choice="default"/></choices-outline>
  <choice id="default" visible="false"><pkg-ref id="local.daynight.package"/></choice>
  <pkg-ref id="local.daynight.package" version="$VERSION">component.pkg</pkg-ref>
</installer-gui-script>
XML
productbuild --distribution "$BUILD/distribution.xml" --package-path "$BUILD" \
  --resources "$BUILD/installer-resources" dist/DayNight.pkg
if [[ $# == 1 ]]; then
  ditto "$APP" "$1"
fi
