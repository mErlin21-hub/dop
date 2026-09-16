ARCH          := $(shell uname -m)
BINARY        = .build/$(ARCH)-apple-macosx/release/DOpus
BINARY_ARM64  = .build/arm64-apple-macosx/release/DOpus
BINARY_X86    = .build/x86_64-apple-macosx/release/DOpus
DIST_DIR      ?= $(HOME)/Library/Caches/DOpus/Distribution
APP_BUNDLE    = $(DIST_DIR)/DOpus.app
APP_CONTENTS  = $(APP_BUNDLE)/Contents
SIGN_IDENTITY ?=
NOTARY_PROFILE ?= DOpus-notary
NOTARY_ARCHIVE = $(DIST_DIR)/DOpus-notarization.zip

.PHONY: bundle release debug run clean clean-distribution install universal sign notarize verify-signature verify-gatekeeper

bundle: release
	@echo "Building app bundle..."
	@test ! -e "$(APP_BUNDLE)" || (echo "$(APP_BUNDLE) already exists; run 'make clean-distribution' first" && exit 1)
	@mkdir -p $(APP_CONTENTS)/MacOS $(APP_CONTENTS)/Resources
	@cp $(BINARY) $(APP_CONTENTS)/MacOS/DOpus
	@cp scripts/Info.plist $(APP_CONTENTS)/Info.plist
	@xcrun xcstringstool compile Resources/Localizable.xcstrings --output-directory $(APP_CONTENTS)/Resources
	@xattr -cr $(APP_BUNDLE)
	@codesign --force --options runtime --sign - $(APP_BUNDLE)
	@echo "App bundle created at $(APP_BUNDLE)"
	@echo "  Local ad-hoc build only; run 'make sign SIGN_IDENTITY=\"Developer ID Application: ...\"' for distribution."

sign:
	@test -n "$(SIGN_IDENTITY)" || (echo "SIGN_IDENTITY is required" && exit 1)
	@test -d "$(APP_BUNDLE)" || (echo "$(APP_BUNDLE) not found; run 'make bundle' first" && exit 1)
	codesign --force --options runtime --timestamp --sign "$(SIGN_IDENTITY)" $(APP_BUNDLE)
	$(MAKE) verify-signature

verify-signature:
	codesign --verify --deep --strict --verbose=2 $(APP_BUNDLE)

verify-gatekeeper:
	spctl --assess --type execute --verbose=2 $(APP_BUNDLE)

notarize: sign
	@rm -f $(NOTARY_ARCHIVE)
	ditto -c -k --keepParent $(APP_BUNDLE) $(NOTARY_ARCHIVE)
	xcrun notarytool submit $(NOTARY_ARCHIVE) --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple $(APP_BUNDLE)
	xcrun stapler validate $(APP_BUNDLE)
	$(MAKE) verify-gatekeeper

install: bundle
	@echo "Installing to /Applications..."
	@rm -rf /Applications/$(APP_BUNDLE)
	@cp -R $(APP_BUNDLE) /Applications/
	@echo "Installed at /Applications/$(APP_BUNDLE)"

# Universal binary — works on both Apple Silicon and Intel Macs.
universal:
	@echo "Building universal binary (arm64 + x86_64)..."
	swift build -c release --arch arm64
	swift build -c release --arch x86_64
	@test ! -e "$(APP_BUNDLE)" || (echo "$(APP_BUNDLE) already exists; run 'make clean-distribution' first" && exit 1)
	@mkdir -p $(APP_CONTENTS)/MacOS $(APP_CONTENTS)/Resources
	lipo -create $(BINARY_ARM64) $(BINARY_X86) -output $(APP_CONTENTS)/MacOS/DOpus
	@cp scripts/Info.plist $(APP_CONTENTS)/Info.plist
	@xcrun xcstringstool compile Resources/Localizable.xcstrings --output-directory $(APP_CONTENTS)/Resources
	@xattr -cr $(APP_BUNDLE)
	@codesign --force --options runtime --sign - $(APP_BUNDLE)
	@echo "Universal app bundle created at $(APP_BUNDLE)"
	@echo "  Local ad-hoc build only; run 'make sign SIGN_IDENTITY=\"Developer ID Application: ...\"' for distribution."

release:
	swift build -c release

debug:
	swift build

run:
	./scripts/run-app.sh

clean:
	rm -rf .build $(APP_BUNDLE)

clean-distribution:
	rm -rf $(DIST_DIR)
