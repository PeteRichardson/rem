# rem CLI. The signature puts rem in the macOS App Group, so that it can open the Mac app's store
# with no "access data from other apps" prompt.
PACKAGE  := Packages/RemCore
# The first "Apple Development" signing identity in the keychain (its SHA-1). Set IDENTITY to use another.
IDENTITY ?= $(shell security find-identity -v -p codesigning | awk '/Apple Development/ { print $$2; exit }')
BIN      := $(PACKAGE)/.build/release/rem

.PHONY: all build sign test install clean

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

install: sign
	$(BIN) install

clean:
	swift package --package-path $(PACKAGE) clean
