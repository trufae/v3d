#!/usr/bin/env bash
exec bash "$(dirname "$0")/../playback/encode.sh" r2ai 240 r2ai.mp4 "$@"
