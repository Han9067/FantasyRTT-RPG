#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export XDG_DATA_HOME="${XDG_DATA_HOME:-/workspace/.godot-runtime/data}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-/workspace/.godot-runtime/config}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-/workspace/.godot-runtime/cache}"
mkdir -p builds
touch builds/.gdignore
python tools/build_medieval_atlas.py
python tools/build_trade_icons.py
python tools/build_world_map.py
python tests/world_plan_check.py
godot --headless --editor --import --quit
for check in smoke presets_smoke battle_smoke march_smoke combat_smoke ranks_smoke ranged_smoke world_navigation_smoke world_smoke encounter_smoke campaign_save_smoke formation_drag_smoke city_smoke economy_smoke battle_ui_smoke battle_performance_smoke; do
  log="builds/${check}.log"
  godot --headless --script "res://tests/${check}.gd" --quit-after 3600 > "$log" 2>&1
  cat "$log"
  # Godot can exit successfully after a script assertion; never publish that build.
  if rg -q 'SCRIPT ERROR:|^ERROR:' "$log" || ! rg -q '^PASS:' "$log"; then
    exit 1
  fi
done
release_version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
[[ "$release_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
# Each export gets new URLs even when a version number is reused or reset.
build_id="${release_version}-$(date -u +%Y%m%d%H%M%S)"
test_url="https://han9067.github.io/FantasyRTT-RPG/?v=${build_id}"
# Generated output only. Unique asset names prevent stale browser PCK/WASM caches.
rm -rf builds/web
mkdir -p builds/web
godot --headless --export-release Web "builds/web/game-${build_id}.html"
mv "builds/web/game-${build_id}.html" builds/web/index.html
# The loading/error shell uses the same uploaded font as the game UI.
cp assets/fonts/PFStardust3-Bold.ttf "builds/web/ui-font-${build_id}.ttf"
python - "$build_id" <<'PYFONT'
from pathlib import Path
import sys
page = Path("builds/web/index.html")
css = """@font-face { font-family: 'PF Stardust'; src: url('ui-font-%s.ttf') format('truetype'); font-style: normal; font-weight: 400; font-display: swap; }
body, #status-notice { font-family: 'PF Stardust', sans-serif; }
""" % sys.argv[1]
html = page.read_text()
assert "</style>" in html
page.write_text(html.replace("</style>", css + "</style>", 1))
PYFONT
touch builds/web/.nojekyll
printf '{"version":"%s","build_id":"%s","test_url":"%s"}\n' \
  "$release_version" "$build_id" "$test_url" > builds/web/build-info.json

# Versioned review documents are directly downloadable alongside the game.
cp docs/weapons/weapon-name-proposals-ko.txt "builds/web/weapon-names-${release_version}.txt"
cp docs/weapons/weapon-name-proposals-ko.csv "builds/web/weapon-names-${release_version}.csv"

# Visual review of the user-authored world layout and numbered cities.
cp docs/world/numbered-world-plan.png "builds/web/world-plan-${release_version}.png"
printf 'Test URL: %s\n' "$test_url"
