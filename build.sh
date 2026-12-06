#!/bin/bash
# Builds the .pck of both mods (ItemForge and the LighthouseRod example) and the example's Thunderstore zip.
# The ItemForge zip also needs ItemForge.dll (the C# part): GitHub Actions builds it and makes that zip (see .github/workflows).
# Needs Godot 3.5.3 headless (GODOT_HEADLESS), python3, zip.
set -e
REPO="$(cd "$(dirname "$0")" && pwd)"
source "$REPO/tools/env.sh"

build_pck() {
  MOD="$1"
  STAGE="$WORK/stage_$MOD"; rm -rf "$STAGE"; mkdir -p "$STAGE/mods"
  cp -r "$REPO/source/mods/$MOD" "$STAGE/mods/$MOD"
  printf 'config_version=4\n[application]\nconfig/name="stage"\n' > "$STAGE/project.godot"
  python3 -I "$REPO/tools/make_imports.py" "$STAGE/mods/$MOD"
  ( cd "$STAGE" && timeout 120 "$GODOT_HEADLESS" --path . --editor --quit >/dev/null 2>&1 ) || true
  mkdir -p "$REPO/package/$MOD"
  PCK="$REPO/package/$MOD/$MOD.pck"; rm -f "$PCK"
  ( cd "$STAGE" && PCK_OUT="$PCK" PCK_SRC_DIR="$STAGE/mods/$MOD" PCK_PROJECT="$STAGE" PCK_MOD="$MOD" "$GODOT_HEADLESS" --path . -s "$REPO/pack.gd" 2>&1 | grep "PACK\|ERROR" )
  SIZE=$(stat -c %s "$PCK"); echo "$MOD pck size $SIZE"
  [ "$SIZE" -gt 2000 ] || { echo "pck too small, something is wrong"; exit 1; }
}

for MOD in ItemForge LighthouseRod; do
  build_pck "$MOD"
  VERSION=$(python3 -c "import json;print(json.load(open('$REPO/thunderstore/$MOD/manifest.json'))['version_number'])")
  python3 - <<EOP
import json
p="$REPO/package/$MOD/manifest.json"; m=json.load(open(p)); m["Metadata"]["Version"]="$VERSION"; json.dump(m,open(p,"w"),indent=2)
EOP
done

# the example's zip (pure GDScript, no dll)
MOD=LighthouseRod
VERSION=$(python3 -c "import json;print(json.load(open('$REPO/thunderstore/$MOD/manifest.json'))['version_number'])")
OUT="$REPO/out"; rm -rf "$OUT/zip_$MOD"; mkdir -p "$OUT/zip_$MOD/GDWeave/mods/$MOD"
cp "$REPO/package/$MOD/manifest.json" "$REPO/package/$MOD/$MOD.pck" "$OUT/zip_$MOD/GDWeave/mods/$MOD/"
cp "$REPO/thunderstore/$MOD/"* "$REPO/LICENSE" "$OUT/zip_$MOD/"
( cd "$OUT/zip_$MOD" && rm -f "../$MOD-$VERSION.zip" && zip -qr "../$MOD-$VERSION.zip" . )
echo "built $OUT/$MOD-$VERSION.zip"
