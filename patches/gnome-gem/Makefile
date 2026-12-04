CC ?= cc
CFLAGS ?= -O2
BUILD ?= build
PREFIX ?= /usr/local
BINDIR ?= $(PREFIX)/bin
DATADIR ?= $(PREFIX)/share
AUTOSTARTDIR ?= /etc/xdg/autostart
PKG_CONFIG ?= pkg-config
SDK ?= ../../../libquartz

.PHONY: all install
all: $(BUILD)/quartz-gnome-gem-registry

$(BUILD):
	mkdir -p "$@"

$(BUILD)/quartz-gnome-gem-registry: registry-gnome.c files-icon.c files-icon.h $(SDK)/quartz.h $(SDK)/build/libquartz.so | $(BUILD)
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c17 -Wall -Wextra -Wpedantic \
		-I"$(SDK)" `$(PKG_CONFIG) --cflags gio-2.0` $(LDFLAGS) -o "$@" registry-gnome.c files-icon.c \
		-L"$(SDK)/build" -lquartz `$(PKG_CONFIG) --libs gio-2.0` $(LDLIBS)

install: all
	install -Dm0755 "$(BUILD)/quartz-gnome-gem-registry" "$(DESTDIR)$(BINDIR)/quartz-gnome-gem-registry"
	install -Dm0755 quartz-gnome-gem-open "$(DESTDIR)$(BINDIR)/quartz-gnome-gem-open"
	install -Dm0755 quartz-gnome-gem-prompt "$(DESTDIR)$(BINDIR)/quartz-gnome-gem-prompt"
	install -Dm0755 quartz-gnome-gem-session "$(DESTDIR)$(BINDIR)/quartz-gnome-gem-session"
	install -Dm0644 quartz-gem.desktop "$(DESTDIR)$(DATADIR)/applications/quartz-gem.desktop"
	install -Dm0644 quartz-gem.xml "$(DESTDIR)$(DATADIR)/mime/packages/quartz-gem.xml"
	install -Dm0644 quartz-gem-watch.desktop "$(DESTDIR)$(AUTOSTARTDIR)/quartz-gem-watch.desktop"
