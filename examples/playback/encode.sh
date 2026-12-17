#!/usr/bin/env bash
# The renderer writes RGB24 to stdout. Only the MP4 encoding needs FFmpeg.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
name=$1
frames=$2
filename=$3
shift 3
if [[ $# -ne 0 && $# -ne 3 ]]; then
    echo "Usage: examples/$name/build.sh [START END OUTPUT.mp4]" >&2
    exit 2
fi
start=${1:-0}
end=${2:-$frames}
output=${3:-"$root/examples/$name/$filename"}
export PW=${PW:-1920} PH=${PH:-1080}
if ! [[ "$PW" =~ ^[0-9]+$ && "$PH" =~ ^[0-9]+$ ]] || (( 10#$PW % 2 || 10#$PH % 2 )); then
    echo "MP4 dimensions must be even integers" >&2
    exit 2
fi
make -C "$root" "$name"
"$root/build/$name" raw "$start" "$end" |
    ffmpeg -y -v error -stats -f rawvideo -pixel_format rgb24 -video_size "${PW}x${PH}" \
        -framerate 30 -i - -an -c:v libx264 -preset fast -crf 18 -maxrate 20M -bufsize 30M -pix_fmt yuv420p \
        -movflags +faststart "$output"
