#!/bin/sh
# Starts (or restarts) the desktop widgets: system top left, Claude bottom left.
# Only where conky has Wayland support (Pleiades/Fedora); Ubuntu's conky is X11-only.
conky -v 2>/dev/null | grep -q "Wayland:" || exit 0
pkill -x conky
conky -d -c ~/.config/conky/system.conf
conky -d -c ~/.config/conky/claude.conf
