BINARY        = .build/arm64-apple-macosx/release/DOpus
APP_BUNDLE    = DOpus.app
APP_CONTENTS  = $(APP_BUNDLE)/Contents

.PHONY: bundle release debug run clean

bundle: release
	@echo "Building app bundle..."
	@rm -rf $(APP_BUNDLE)
	@mkdir -p $(APP_CONTENTS)/MacOS
	@cp $(BINARY) $(APP_CONTENTS)/MacOS/DOpus
	@cp scripts/Info.plist $(APP_CONTENTS)/Info.plist
	@echo "App bundle created at $(APP_BUNDLE)"

release:
	swift build -c release

debug:
	swift build

run:
	./scripts/run-app.sh

clean:
	rm -rf .build $(APP_BUNDLE)
