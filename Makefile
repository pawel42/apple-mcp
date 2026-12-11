# Builds, tests and installs the MCP servers. Each server is one self-contained binary.

SERVERS := reminders-mcp
PREFIX ?= $(HOME)/.local
BINDIR := $(PREFIX)/bin
UNIVERSAL := --arch arm64 --arch x86_64
SWIFT_FORMAT_PATHS := Sources Tests Package.swift

# The bundle identifier a server is signed with, e.g. reminders-mcp -> io.github.pawel42.apple-mcp.reminders.
identifier = io.github.pawel42.apple-mcp.$(patsubst %-mcp,%,$(1))

.PHONY: all build test lint format release install uninstall clean $(SERVERS)

all: build

build:
	swift build

test:
	swift test

lint:
	swift format lint --strict --recursive $(SWIFT_FORMAT_PATHS)

format:
	swift format format --in-place --recursive $(SWIFT_FORMAT_PATHS)

# Universal, signed release binaries in dist/.
release: $(SERVERS)

$(SERVERS):
	swift build -c release $(UNIVERSAL) --product $@
	@mkdir -p dist
	cp "$$(swift build -c release $(UNIVERSAL) --product $@ --show-bin-path)/$@" dist/$@
	codesign --force --sign - --identifier $(call identifier,$@) dist/$@
	@echo "Built dist/$@"

# Installs every server, or just one: make install SERVERS=reminders-mcp
install: release
	@mkdir -p "$(BINDIR)"
	@for server in $(SERVERS); do \
		install -m 755 "dist/$$server" "$(BINDIR)/$$server" && echo "Installed $(BINDIR)/$$server"; \
	done

uninstall:
	@for server in $(SERVERS); do \
		rm -f "$(BINDIR)/$$server" && echo "Removed $(BINDIR)/$$server"; \
	done

clean:
	swift package clean
	rm -rf dist
