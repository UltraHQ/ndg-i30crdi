#!/bin/sh
# MENU-HIDE: 1   (Audio Stats hub page)
# MENU-TITLE: Audio Stats: stop live analyzer
# MENU-DESC: Stops the ALSA capture and bin/ndg_audiometer cleanly.
exec sh "$(dirname "$0")/meter.sh" stop
