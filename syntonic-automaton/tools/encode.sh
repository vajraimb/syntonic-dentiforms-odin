#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
FFMPEG=${FFMPEG:-/opt/homebrew/bin/ffmpeg}
"$FFMPEG" -y -framerate 30 -i frames/capture%05d.tga -i data/audio/soundtrack.wav \
  -c:v libx264 -preset slow -crf 16 -pix_fmt yuv420p \
  -c:a aac -b:a 192k -shortest \
  syntonic-automaton.mp4
echo "wrote syntonic-automaton.mp4"
