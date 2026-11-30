# rem CLI. The signature puts rem in the macOS App Group, so that it can open the Mac app's store
# with no "access data from other apps" prompt.
PACKAGE  := Packages/RemCore
# The first "Apple Development" signing identity in the keychain (its SHA-1). Set IDENTITY to use another.
IDENTITY ?= $(shell security find-identity -v -p codesigning | awk '/Apple Development/ { print $$2; exit }')
BIN      := $(PACKAGE)/.build/release/rem

APP      := build/DerivedData/Build/Products/Release/Rem.app

.PHONY: all build sign test test-app install clean project app install-app

all: sign

build:
	swift build -c release --package-path $(PACKAGE) --product rem

sign: build
	@test -n "$(IDENTITY)" || { echo "No Apple Development identity found. Set IDENTITY." >&2; exit 1; }
	codesign --force --options runtime --timestamp=none \
		--entitlements $(PACKAGE)/Support/rem.entitlements \
		--sign "$(IDENTITY)" $(BIN)

test:
	swift test --package-path $(PACKAGE)

# The Mac app's tests (Apps/RemTests). The host app uses a test store, not the shared one.
test-app: project
	xcodebuild test -project Rem.xcodeproj -scheme Rem -derivedDataPath build/DerivedData \
		-allowProvisioningUpdates

install: sign
	$(BIN) install

project:
	xcodegen generate

# The Mac app, with the CLI at Rem.app/Contents/Helpers/rem.
app: project
	xcodebuild -project Rem.xcodeproj -scheme Rem -configuration Release \
		-derivedDataPath build/DerivedData -allowProvisioningUpdates build

LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# Installs Rem.app in /Applications and makes it the only registered copy. The copies in
# build/ have the same bundle IDs; when they stay registered, the system can use their widget.
# To see which widget copy the system uses: pluginkit -mAvvv -i com.peterichardson.rem.widget
install-app: app
	osascript -e 'tell application id "com.peterichardson.rem" to quit' 2>/dev/null || true
	rm -rf /Applications/Rem.app
	cp -R $(APP) /Applications/
	for app in build/DerivedData/Build/Products/*/Rem.app; do \
		pluginkit -r "$$app/Contents/PlugIns/RemWidget.appex" 2>/dev/null || true; \
		$(LSREGISTER) -u "$$app" 2>/dev/null || true; \
	done
	$(LSREGISTER) -f -R /Applications/Rem.app
	pluginkit -a /Applications/Rem.app/Contents/PlugIns/RemWidget.appex
	killall chronod 2>/dev/null || true
	open /Applications/Rem.app

clean:
	swift package --package-path $(PACKAGE) clean
	rm -rf build
