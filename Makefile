APP = ClaudeStrip
BUNDLE = build/$(APP).app
BINARY = build/$(APP)
SOURCES = $(wildcard Sources/ClaudeStrip/*.swift)
LOGO = build/ClaudeLogo.svg
LOGO_URL = https://commons.wikimedia.org/wiki/Special:FilePath/Claude_AI_symbol.svg

.PHONY: all build bundle install clean

all: bundle

# Plain swiftc keeps the build working even on minimal Command Line Tools
# installs (some are missing SwiftPM's manifest module). `swift build`
# works too if your toolchain is happy — see Package.swift.
build: $(SOURCES)
	mkdir -p build
	swiftc -O $(SOURCES) -o $(BINARY)

# Wrap the binary in a minimal .app bundle. macOS ties the Accessibility
# permission to the bundle, so this beats a bare binary.
# The Claude symbol is fetched once, not kept in the repo. Its hsl() fill
# is one NSImage can't read, so it becomes the same terracotta in hex.
# Offline, the app builds without it and shows no logo.
$(LOGO):
	mkdir -p build
	curl -sfL -o $@.download $(LOGO_URL) \
		&& sed -E 's/fill="hsl\([^"]*\)"/fill="#D97757"/' $@.download > $@ \
		|| echo "warning: could not fetch the Claude logo, building without it"
	rm -f $@.download

bundle: build $(LOGO)
	rm -rf $(BUNDLE)
	mkdir -p $(BUNDLE)/Contents/MacOS
	mkdir -p $(BUNDLE)/Contents/Resources
	cp packaging/Info.plist $(BUNDLE)/Contents/
	[ ! -f $(LOGO) ] || cp $(LOGO) $(BUNDLE)/Contents/Resources/
	cp $(BINARY) $(BUNDLE)/Contents/MacOS/
	codesign --force --sign - $(BUNDLE) 2>/dev/null || true
	@echo "Built $(BUNDLE)"

install: bundle
	./install.sh

clean:
	rm -rf .build build
