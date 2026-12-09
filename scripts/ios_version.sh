#!/bin/sh
# Ghi phiên bản iOS từ file .env ở gốc dự án vào Info.plist của app đã build.
# Được gọi ở cuối bước build trong Xcode (phase "Thin Binary").
ENV_FILE="$SRCROOT/../.env"
PLIST="$TARGET_BUILD_DIR/$INFOPLIST_PATH"
[ -f "$ENV_FILE" ] || exit 0
[ -f "$PLIST" ] || exit 0

read_env() {
  grep -E "^$1=" "$ENV_FILE" | tail -1 | cut -d= -f2- | tr -d ' \r"'
}

NAME=$(read_env VERSION_NAME_IOS)
CODE=$(read_env VERSION_CODE_IOS)
[ -n "$NAME" ] && /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $NAME" "$PLIST"
[ -n "$CODE" ] && /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $CODE" "$PLIST"
echo "TripMeter iOS version: ${NAME:-?} (${CODE:-?})"
