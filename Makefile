ARCH          := $(shell uname -m)
BINARY        = .build/$(ARCH)-apple-macosx/release/DOpus
BINARY_ARM64  = .build/arm64-apple-macosx/release/DOpus
BINARY_X86    = .build/x86_64-apple-macosx/release/DOpus
APP_BUNDLE    = DOpus.app
APP_CONTENTS  = $(APP_BUNDLE)/Contents

.PHONY: bundle release debug run clean install universal

bundle: release
	@echo "Building app bundle..."
	@rm -rf $(APP_BUNDLE)
	@mkdir -p $(APP_CONTENTS)/MacOS $(APP_CONTENTS)/Resources
	@cp $(BINARY) $(APP_CONTENTS)/MacOS/DOpus
	@cp scripts/Info.plist $(APP_CONTENTS)/Info.plist
	@codesign -s - --deep --force $(APP_BUNDLE)
	@echo "App bundle created at $(APP_BUNDLE)"
	@echo "  → Share this .app via AirDrop or zip. On first open: right-click → Open."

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
	@rm -rf $(APP_BUNDLE)
	@mkdir -p $(APP_CONTENTS)/MacOS $(APP_CONTENTS)/Resources
	lipo -create $(BINARY_ARM64) $(BINARY_X86) -output $(APP_CONTENTS)/MacOS/DOpus
	@cp scripts/Info.plist $(APP_CONTENTS)/Info.plist
	@codesign -s - --deep --force $(APP_BUNDLE)
	@echo "Universal app bundle created at $(APP_BUNDLE)"
	@echo "  → Share this .app — runs natively on Apple Silicon and Intel Macs."

release:
	swift build -c release

debug:
	swift build

run:
	./scripts/run-app.sh

clean:
	rm -rf .build $(APP_BUNDLE)
