#!/bin/sh
# Xcode build phase: writes the build stamp into the built Info.plist, so that each copy of
# Rem.app and its widget shows which build it is. Many copies on one Mac have the same bundle
# ID; without the stamp, the system log and Settings cannot tell them apart.
#   RemBuildStamp   "<commit>[-dirty] <yyyy-MM-dd HH:mm:ss>"
#   CFBundleVersion "<yyyyMMdd>.<HHmmss>", so that a newer build has a higher version.
# The phase runs before Xcode signs the bundle. The widget builds first; the app then copies
# the stamp of its embedded widget, because an app and its extension must have the same
# CFBundleVersion.
set -eu
plist="$TARGET_BUILD_DIR/$INFOPLIST_PATH"
buddy=/usr/libexec/PlistBuddy
widget="$TARGET_BUILD_DIR/${PLUGINS_FOLDER_PATH:-none}/RemWidget.appex/Contents/Info.plist"

if [ "$WRAPPER_EXTENSION" = app ] && [ -f "$widget" ] \
    && stamp=$("$buddy" -c "Print :RemBuildStamp" "$widget" 2>/dev/null); then
    version=$("$buddy" -c "Print :CFBundleVersion" "$widget")
else
    commit=$(git -C "$SRCROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)
    if [ "$commit" != unknown ] && [ -n "$(git -C "$SRCROOT" status --porcelain 2>/dev/null)" ]; then
        commit="$commit-dirty"
    fi
    stamp="$commit $(date '+%Y-%m-%d %H:%M:%S')"
    version=$(date '+%Y%m%d.%H%M%S')
fi

"$buddy" -c "Delete :RemBuildStamp" "$plist" 2>/dev/null || true
"$buddy" -c "Add :RemBuildStamp string $stamp" "$plist"
"$buddy" -c "Set :CFBundleVersion $version" "$plist"
echo "Build stamp: $stamp ($version)"
