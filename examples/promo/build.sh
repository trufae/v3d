#!/usr/bin/env bash
exec bash "$(dirname "$0")/../playback/encode.sh" promo 900 radare2_cinematic_promo_30s.mp4 "$@"
