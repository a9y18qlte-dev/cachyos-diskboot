SHELL := /usr/bin/env bash

PREFIX     ?= /usr/local
BINDIR     ?= $(PREFIX)/bin
LIBDIR     ?= $(PREFIX)/lib/cachyos-diskboot
DATADIR    ?= $(PREFIX)/share
DOCDIR     ?= $(DATADIR)/doc/cachyos-diskboot
CONFDIR    ?= /etc
BASHCOMPDIR ?= $(DATADIR)/bash-completion/completions
ZSHCOMPDIR  ?= $(DATADIR)/zsh/site-functions
FISHCOMPDIR ?= $(DATADIR)/fish/vendor_completions.d
DESTDIR    ?=

VERSION := $(shell sed -n 's/^readonly PROJECT_VERSION="\([^"]*\)"/\1/p' lib/common.sh)

SHELL_FILES := bin/cachyos-diskboot \
	$(wildcard lib/*.sh) \
	$(wildcard lib/loaders/*.sh) \
	tests/run.sh \
	tests/integration.sh \
	install.sh \
	scripts/set-owner.sh \
	scripts/aur-publish.sh

.PHONY: all help check lint test integration install uninstall version clean

all: help

help:
	@printf '%s\n' \
		'Usage: make [target]' \
		'' \
		'Targets:' \
		'  check       Run ShellCheck and the test suite' \
		'  lint        Run ShellCheck on every script' \
		'  test        Run the hermetic test suite' \
		'  integration Read-only checks against a real ISO (see CONTRIBUTING.md)' \
		'  install     Install the tool (PREFIX=$(PREFIX))' \
		'  uninstall   Remove the installed files' \
		'  version     Print the version' \
		'  clean       Remove generated files'

check: lint test

lint:
	@command -v shellcheck >/dev/null 2>&1 || { \
		printf 'error: shellcheck is required (pacman -S shellcheck)\n' >&2; exit 1; }
	shellcheck -x $(SHELL_FILES)

test:
	bash tests/run.sh

integration:
	@test -n "$${CACHYOS_DISKBOOT_ISO:-}" || { \
		printf 'error: set CACHYOS_DISKBOOT_ISO and CACHYOS_DISKBOOT_STORE\n' >&2; exit 1; }
	sudo tests/integration.sh

install:
	@test -n "$(VERSION)" || { printf 'error: cannot read the version\n' >&2; exit 1; }
	install -d "$(DESTDIR)$(BINDIR)" "$(DESTDIR)$(LIBDIR)/loaders"
	install -m 755 bin/cachyos-diskboot "$(DESTDIR)$(BINDIR)/cachyos-diskboot"
	install -m 644 lib/*.sh "$(DESTDIR)$(LIBDIR)/"
	install -m 644 lib/loaders/*.sh "$(DESTDIR)$(LIBDIR)/loaders/"
	install -d "$(DESTDIR)$(CONFDIR)"
	install -m 644 config/cachyos-diskboot.conf.example \
		"$(DESTDIR)$(CONFDIR)/cachyos-diskboot.conf.example"
	install -d "$(DESTDIR)$(BASHCOMPDIR)" "$(DESTDIR)$(ZSHCOMPDIR)" "$(DESTDIR)$(FISHCOMPDIR)"
	install -m 644 completions/cachyos-diskboot.bash \
		"$(DESTDIR)$(BASHCOMPDIR)/cachyos-diskboot"
	install -m 644 completions/_cachyos-diskboot \
		"$(DESTDIR)$(ZSHCOMPDIR)/_cachyos-diskboot"
	install -m 644 completions/cachyos-diskboot.fish \
		"$(DESTDIR)$(FISHCOMPDIR)/cachyos-diskboot.fish"
	install -d "$(DESTDIR)$(DOCDIR)"
	install -m 644 README.md README.es.md CHANGELOG.md LICENSE \
		"$(DESTDIR)$(DOCDIR)/"
	install -m 644 docs/*.md "$(DESTDIR)$(DOCDIR)/"
	@printf 'Installed cachyos-diskboot %s\n' "$(VERSION)"

uninstall:
	rm -f "$(DESTDIR)$(BINDIR)/cachyos-diskboot"
	rm -rf "$(DESTDIR)$(LIBDIR)"
	rm -f "$(DESTDIR)$(BASHCOMPDIR)/cachyos-diskboot"
	rm -f "$(DESTDIR)$(ZSHCOMPDIR)/_cachyos-diskboot"
	rm -f "$(DESTDIR)$(FISHCOMPDIR)/cachyos-diskboot.fish"
	rm -rf "$(DESTDIR)$(DOCDIR)"
	@printf 'Removed cachyos-diskboot. The config in %s and the ISO files were kept.\n' "$(CONFDIR)"

version:
	@printf '%s\n' "$(VERSION)"

clean:
	rm -rf build dist
