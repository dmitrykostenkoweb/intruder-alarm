#!/bin/bash
# Builds build/Intruder Alarm.app (universal when the SDK still has an Intel slice).
#   ./build.sh           build
#   ./build.sh install   build and copy to ~/Applications
#   ./build.sh release   build and zip to build/IntruderAlarm.zip
#   ./build.sh test      run the detector tests
set -euo pipefail
cd "$(dirname "$0")"

if [ "${1:-}" = test ]; then
    mkdir -p build
    swiftc Sources/Detector.swift Tests/main.swift -o build/detector-tests
    exec build/detector-tests
fi

APP="build/Intruder Alarm.app"
BIN="$APP/Contents/MacOS/Intruder Alarm"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -target arm64-apple-macos14.0 Sources/*.swift -o build/IntruderAlarm-arm64
if swiftc -O -target x86_64-apple-macos14.0 Sources/*.swift -o build/IntruderAlarm-x86_64 2>/dev/null; then
    lipo -create build/IntruderAlarm-arm64 build/IntruderAlarm-x86_64 -output "$BIN"
else
    echo "no Intel slice in this SDK: building for Apple silicon only"
    cp build/IntruderAlarm-arm64 "$BIN"
fi
rm -f build/IntruderAlarm-arm64 build/IntruderAlarm-x86_64

cp Info.plist "$APP/Contents/Info.plist"
cp -R Resources/*.lproj "$APP/Contents/Resources/"

if [ ! -f build/AppIcon.icns ]; then
    swift icon.swift build/AppIcon.iconset
    iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign - "$APP"
echo "built $APP ($(lipo -archs "$BIN"))"

case "${1:-}" in
install)
    mkdir -p ~/Applications
    rm -rf ~/Applications/"Intruder Alarm.app"
    cp -R "$APP" ~/Applications/"Intruder Alarm.app"
    echo "installed ~/Applications/Intruder Alarm.app"
    ;;
release)
    rm -f build/IntruderAlarm.zip
    ditto -c -k --keepParent "$APP" build/IntruderAlarm.zip
    echo "packed build/IntruderAlarm.zip"
    ;;
esac
