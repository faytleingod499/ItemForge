#!/bin/bash
# Renders the example rod (day and night). Needs the windowed Godot build and xvfb. Output: tools/work/rod_<bg>_<n>.png
REPO="$(cd "$(dirname "$0")/.." && pwd)"
source "$REPO/tools/env.sh"
for BG in ${BGS:-day night}; do
cd "$GAME" && BG=$BG OUT="$WORK/${PREFIX:-rod}" IF_PCK="$REPO/package/ItemForge/ItemForge.pck" LR_PCK="$REPO/package/LighthouseRod/LighthouseRod.pck" TESTS_DIR="$REPO/tests" \
  timeout 120 xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT_WINDOWED" --path . --video-driver GLES2 --resolution 1280x720 -s "$REPO/tests/shot_rod.gd" 2>&1 | grep -E "SCRIPT ERROR|Parse" | grep -v "view_distance\|instrument_vol\|LOBBY\|setRich" | head -5
done
ls "$WORK"/rod_*.png
