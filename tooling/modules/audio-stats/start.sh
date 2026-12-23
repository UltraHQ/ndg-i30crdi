#!/bin/sh
# MENU-HIDE: 1   (Audio Stats hub page)
# MENU-TITLE: Audio Stats: start live spectrum & dB analyzer
# MENU-DESC: Captures shared ALSA dsnoop mic_16k_stereo into bin/ndg_audiometer (~15 Hz dB, clipping, 8-band spectrum).
exec sh "$(dirname "$0")/meter.sh" start
