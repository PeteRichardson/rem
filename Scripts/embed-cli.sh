#!/bin/sh
# Xcode build phase: builds the rem CLI with SwiftPM and puts it, signed, at
# Rem.app/Contents/Helpers/rem. The signature puts rem in the App Group, as `make sign` does.
set -eu
package="$SRCROOT/Packages/RemCore"

# A clean environment, so that Xcode's build settings do not change the SwiftPM build.
env -i HOME="$HOME" PATH="/usr/bin:/bin:/usr/sbin:/sbin" DEVELOPER_DIR="$DEVELOPER_DIR" \
    swift build -c release --package-path "$package" --product rem

helpers="$TARGET_BUILD_DIR/$CONTENTS_FOLDER_PATH/Helpers"
mkdir -p "$helpers"
cp -f "$package/.build/release/rem" "$helpers/rem"
if [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ] && [ "$EXPANDED_CODE_SIGN_IDENTITY" != "-" ]; then
    codesign --force --options runtime --timestamp=none \
        --entitlements "$package/Support/rem.entitlements" \
        --sign "$EXPANDED_CODE_SIGN_IDENTITY" "$helpers/rem"
fi
