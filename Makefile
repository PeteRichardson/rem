# rem CLI. The signature puts rem in the macOS App Group, so that it can open the Mac app's store
# with no "access data from other apps" prompt.
PACKAGE  := Packages/RemCore
# The first "Apple Development" signing identity in the keychain (its SHA-1). Set IDENTITY to use another.
IDENTITY ?= $(shell security find-identity -v -p codesigning | awk '/Apple Development/ { print $$2; exit }')
BIN      := $(PACKAGE)/.build/release/rem

APP      := build/DerivedData/Build/Products/Release/Rem.app

.PHONY: all build sign test test-app install clean project app install-app unregister-builds phone phone-device test-phone

LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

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
	@$(MAKE) --no-print-directory unregister-builds

install: sign
	$(BIN) install

project:
	xcodegen generate

# The build stamp: "<commit>[-dirty] <time>", and a CFBundleVersion that increases with each
# build. Xcode writes them into the Info.plist of the app and of the widget, so the two match.
STAMP_COMMIT := $(shell git rev-parse --short HEAD 2>/dev/null || echo unknown)$(shell test -n "$$(git status --porcelain 2>/dev/null)" && echo -dirty)
STAMP_TIME   := $(shell date '+%Y-%m-%d %H:%M:%S')
STAMP_VERSION := $(shell date -j -f '%Y-%m-%d %H:%M:%S' '$(STAMP_TIME)' '+%Y%m%d.%H%M%S')

# The Mac app, with the CLI at Rem.app/Contents/Helpers/rem. After the build, the copy in
# build/ is unregistered (see unregister-builds).
app: project
	@echo "Build stamp: $(STAMP_COMMIT) $(STAMP_TIME) ($(STAMP_VERSION))"
	xcodebuild -project Rem.xcodeproj -scheme Rem -configuration Release \
		-derivedDataPath build/DerivedData -allowProvisioningUpdates build \
		REM_BUILD_STAMP="$(STAMP_COMMIT) $(STAMP_TIME)" CURRENT_PROJECT_VERSION=$(STAMP_VERSION)
	@$(MAKE) --no-print-directory unregister-builds

# xcodebuild registers each Rem.app that it builds. The copies in build/ have the same bundle
# IDs as /Applications/Rem.app; when they stay registered, the system can use their widget.
# This unregisters them, and registers /Applications/Rem.app again (when it is there), so that
# the installed widget stays in use. A build in the Xcode app registers its copy too: run this
# after it. To see which widget copy the system uses:
#   pluginkit -mAvvv -i com.peterichardson.rem.widget
unregister-builds:
	@for app in build/DerivedData/Build/Products/*/Rem.app; do \
		[ -d "$$app" ] || continue; \
		echo "Unregister $$app"; \
		pluginkit -r "$$app/Contents/PlugIns/RemWidget.appex" 2>/dev/null || true; \
		$(LSREGISTER) -u "$$app" 2>/dev/null || true; \
	done
	@if [ -d /Applications/Rem.app ]; then \
		$(LSREGISTER) -f -R /Applications/Rem.app; \
		pluginkit -a /Applications/Rem.app/Contents/PlugIns/RemWidget.appex; \
	fi

# Installs Rem.app in /Applications and makes it the only registered copy (`app` unregisters
# the copy in build/). It restarts chronod, the widget daemon, so that the widget loads the
# new build.
install-app: app
	osascript -e 'tell application id "com.peterichardson.rem" to quit' 2>/dev/null || true
	rm -rf /Applications/Rem.app
	cp -R $(APP) /Applications/
	@$(MAKE) --no-print-directory unregister-builds
	killall chronod 2>/dev/null || true
	open /Applications/Rem.app


# The iPhone app. SIMULATOR names the simulator for the UI tests.
SIMULATOR ?= iPhone 18 Pro

phone: project
	xcodebuild -project Rem.xcodeproj -scheme RemPhone -configuration Debug \
		-destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData \
		-allowProvisioningUpdates build

phone-device: project
	xcodebuild -project Rem.xcodeproj -scheme RemPhone -configuration Debug \
		-destination 'generic/platform=iOS' -derivedDataPath build/DerivedData \
		-allowProvisioningUpdates build

# The UI tests set REM_STORE, so the app uses a new test store with no iCloud.
test-phone: project
	xcodebuild test -project Rem.xcodeproj -scheme RemPhone -destination 'platform=iOS Simulator,name=$(SIMULATOR)' \
		-derivedDataPath build/DerivedData -allowProvisioningUpdates

clean:
	swift package --package-path $(PACKAGE) clean
	rm -rf build
