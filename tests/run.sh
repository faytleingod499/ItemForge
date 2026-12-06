#!/bin/bash
# Core tests inside the decompiled game. Build first (./build.sh).
REPO="$(cd "$(dirname "$0")/.." && pwd)"
source "$REPO/tools/env.sh"
cd "$GAME" && IF_PCK="$REPO/package/ItemForge/ItemForge.pck" LR_PCK="$REPO/package/LighthouseRod/LighthouseRod.pck" TESTS_DIR="$REPO/tests" timeout 150 "$GODOT_HEADLESS" --path . -s "$REPO/tests/e_core.gd" 2>&1 | grep -E "^ok|^FAIL|RESULT|SCRIPT ERROR|Parse|ItemForge\]|LighthouseRod\]" | grep -v LOBBY_TYPE
