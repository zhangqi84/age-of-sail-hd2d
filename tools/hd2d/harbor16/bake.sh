set -eu
cd "$(dirname "$0")/../../.."
out="${BAKE16_DIR:-build/bake16}"
mkdir -p "$out"/{work,source,models}
: >"$out/.gdignore"
BAKE16_DIR="$out" python3 tools/hd2d/harbor16/build.py
BAKE16_DIR="$out" "${BLENDER:-blender}" -b -t 6 --python-exit-code 1 -P tools/hd2d/harbor16/finish.py >"$out/bake.log" 2>&1
