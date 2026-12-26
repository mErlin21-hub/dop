ARCH          := $(shell uname -m)
BUILD_DIR     ?= $(HOME)/Library/Caches/DOpus/build
BINARY        = $(shell swift build --scratch-path $(BUILD_DIR) -c release --show-bin-path)/DOpus
CLI_BINARY    = $(shell swift build --scratch-path $(BUILD_DIR) -c release --show-bin-path)/dopus-cli
BINARY_ARM64     = $(shell swift build --scratch-path $(BUILD_DIR) -c release --arch arm64 --show-bin-path)/DOpus
BINARY_X86       = $(shell swift build --scratch-path $(BUILD_DIR)-x86_64 -c release --arch x86_64 --show-bin-path)/DOpus
CLI_BINARY_ARM64 = $(shell swift build --scratch-path $(BUILD_DIR) -c release --arch arm64 --show-bin-path)/dopus-cli
CLI_BINARY_X86   = $(shell swift build --scratch-path $(BUILD_DIR)-x86_64 -c release --arch x86_64 --show-bin-path)/dopus-cli
DIST_DIR         ?= $(HOME)/Library/Caches/DOpus/Distribution
APP_BUNDLE       = $(DIST_DIR)/DOpus.app
APP_CONTENTS     = $(APP_BUNDLE)/Contents
VERSION         := $(shell /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" scripts/Info.plist)
DMG_PATH         = $(DIST_DIR)/DOpus-$(VERSION).dmg
INSTALL_PATH    ?= /Applications/DOpus.app
CLI_INSTALL_DIR ?= /usr/local/bin
SIGN_IDENTITY   ?=
NOTARY_PROFILE  ?= DOpus-notary
NOTARY_ARCHIVE   = $(DIST_DIR)/DOpus-notarization.zip

.PHONY: bundle dmg release debug test e2e ui-test sandbox sandbox-audit run clean clean-distribution install install-cli universal sign notarize verify-signature verify-gatekeeper

bundle: release
	@echo "Building app bundle..."
	@test ! -e "$(APP_BUNDLE)" || (echo "$(APP_BUNDLE) already exists; run 'make clean-distribution' first" && exit 1)
	@mkdir -p $(APP_CONTENTS)/MacOS $(APP_CONTENTS)/Helpers $(APP_CONTENTS)/Resources
	@cp $(BINARY) $(APP_CONTENTS)/MacOS/DOpus
	@cp $(CLI_BINARY) $(APP_CONTENTS)/Helpers/dopus
	@cp scripts/Info.plist $(APP_CONTENTS)/Info.plist
	@cp Resources/AppIcon.icns $(APP_CONTENTS)/Resources/AppIcon.icns
	@cp Resources/DOpus.sdef $(APP_CONTENTS)/Resources/DOpus.sdef
	@xcrun xcstringstool compile Resources/Localizable.xcstrings --output-directory $(APP_CONTENTS)/Resources
	@mkdir -p $(APP_CONTENTS)/Resources/en.lproj
	@BIN_DIR="$$(swift build --scratch-path $(BUILD_DIR) -c release --show-bin-path)"; \
	  for b in "$$BIN_DIR"/*.bundle; do [ -d "$$b" ] && cp -R "$$b" $(APP_CONTENTS)/Resources/; done; true
	@xattr -cr $(APP_BUNDLE)
	@codesign --force --options runtime --sign - $(APP_CONTENTS)/Helpers/dopus
	@codesign --force --options runtime --sign - $(APP_BUNDLE)
	@echo "App bundle created at $(APP_BUNDLE)"
	@echo "  Local ad-hoc build only; run 'make sign SIGN_IDENTITY=\"Developer ID Application: ...\"' for distribution."

install-cli:
	@test -x "$(INSTALL_PATH)/Contents/Helpers/dopus" || (echo "Install DOpus.app first with 'make install'" && exit 1)
	@mkdir -p "$(CLI_INSTALL_DIR)"
	@ln -sf "$(INSTALL_PATH)/Contents/Helpers/dopus" "$(CLI_INSTALL_DIR)/dopus"
	@echo "Linked $(CLI_INSTALL_DIR)/dopus -> $(INSTALL_PATH)/Contents/Helpers/dopus"

sign:
	@test -n "$(SIGN_IDENTITY)" || (echo "SIGN_IDENTITY is required" && exit 1)
	@test -d "$(APP_BUNDLE)" || (echo "$(APP_BUNDLE) not found; run 'make bundle' first" && exit 1)
	@if [ -f "$(APP_CONTENTS)/Helpers/dopus" ]; then \
		codesign --force --options runtime --timestamp --sign "$(SIGN_IDENTITY)" "$(APP_CONTENTS)/Helpers/dopus"; \
	fi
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
	@test ! -e "$(INSTALL_PATH)" || (echo "$(INSTALL_PATH) already exists; remove it explicitly before installing" && exit 1)
	@cp -R $(APP_BUNDLE) "$(INSTALL_PATH)"
	@echo "Installed at $(INSTALL_PATH)"

dmg:
	@if [ ! -d "$(APP_BUNDLE)" ]; then $(MAKE) bundle; fi
	@echo "Creating DMG at $(DMG_PATH)..."
	@rm -rf "$(DIST_DIR)/dmg-stage" "$(DMG_PATH)"
	@mkdir -p "$(DIST_DIR)/dmg-stage"
	@cp -R "$(APP_BUNDLE)" "$(DIST_DIR)/dmg-stage/"
	@ln -s /Applications "$(DIST_DIR)/dmg-stage/Applications"
	@hdiutil create -volname "DOpus $(VERSION)" -srcfolder "$(DIST_DIR)/dmg-stage" -ov -format UDZO "$(DMG_PATH)"
	@rm -rf "$(DIST_DIR)/dmg-stage"
	@echo "DMG created at $(DMG_PATH)"

# Universal binary — works on both Apple Silicon and Intel Macs.
universal:
	@echo "Building universal binary (arm64 + x86_64)..."
	swift build --scratch-path $(BUILD_DIR) -c release --arch arm64
	swift build --scratch-path $(BUILD_DIR)-x86_64 -c release --arch x86_64
	@test ! -e "$(APP_BUNDLE)" || (echo "$(APP_BUNDLE) already exists; run 'make clean-distribution' first" && exit 1)
	@mkdir -p $(APP_CONTENTS)/MacOS $(APP_CONTENTS)/Helpers $(APP_CONTENTS)/Resources
	lipo -create $(BINARY_ARM64) $(BINARY_X86) -output $(APP_CONTENTS)/MacOS/DOpus
	lipo -create $(CLI_BINARY_ARM64) $(CLI_BINARY_X86) -output $(APP_CONTENTS)/Helpers/dopus
	@cp scripts/Info.plist $(APP_CONTENTS)/Info.plist
	@cp Resources/AppIcon.icns $(APP_CONTENTS)/Resources/AppIcon.icns
	@cp Resources/DOpus.sdef $(APP_CONTENTS)/Resources/DOpus.sdef
	@xcrun xcstringstool compile Resources/Localizable.xcstrings --output-directory $(APP_CONTENTS)/Resources
	@mkdir -p $(APP_CONTENTS)/Resources/en.lproj
	@BIN_DIR="$$(swift build --scratch-path $(BUILD_DIR) -c release --arch arm64 --show-bin-path)"; \
	  for b in "$$BIN_DIR"/*.bundle; do [ -d "$$b" ] && cp -R "$$b" $(APP_CONTENTS)/Resources/; done; true
	@xattr -cr $(APP_BUNDLE)
	@codesign --force --options runtime --sign - $(APP_CONTENTS)/Helpers/dopus
	@codesign --force --options runtime --sign - $(APP_BUNDLE)
	@echo "Universal app bundle created at $(APP_BUNDLE)"
	@echo "  Local ad-hoc build only; run 'make sign SIGN_IDENTITY=\"Developer ID Application: ...\"' for distribution."

release:
	swift build --scratch-path $(BUILD_DIR) -c release

debug:
	swift build --scratch-path $(BUILD_DIR)

test:
	swift test --scratch-path $(BUILD_DIR)

e2e:
	./scripts/e2e-sandbox-test.sh

ui-test:
	./scripts/ui-test.sh

sandbox:
	./scripts/sandbox-launch.sh

sandbox-audit:
	./scripts/sandbox-audit.sh

run:
	./scripts/run-app.sh

clean:
	rm -rf .build $(BUILD_DIR) $(BUILD_DIR)-x86_64 $(APP_BUNDLE) ./DOpus.app $(HOME)/Library/Caches/DOpus/UITestsDerivedData

clean-distribution:
	rm -rf $(DIST_DIR)
