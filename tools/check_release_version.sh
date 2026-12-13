#!/usr/bin/env bash
# 验证版本元数据；只读，不创建 Tag 或发布。
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { printf 'VERSION CHECK FAILED: %s\n' "$*" >&2; exit 1; }
[[ $# -le 1 && ( $# -eq 0 || ${1:-} == --release ) ]] || fail "Usage: $0 [--release]"
version=$(sed -n 's/^config\/version="\([^"]*\)"$/\1/p' project.godot)
[[ $version =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || fail "Invalid project version"
one() {
  local count
  count=$(grep -Fxc -- "$2" "$1" || true)
  [[ $count == 1 ]] || fail "$1: expected one exact line: $2"
}
one export_presets.cfg "application/file_version=\"$version.0\""
one export_presets.cfg "application/product_version=\"$version.0\""
one export_presets.cfg "application/short_version=\"$version\""
one tools/build_playtest.py "VERSION = \"$version\""
one tools/build_playtest.py "PLAYTEST = \"\"\"Vector Shift - Motion Laboratory $version"
[[ $(grep -Fc -- "当前工程版本：\`$version\`" README.md || true) == 1 ]] || fail "README version mismatch"
if [[ ${1:-} == --release ]]; then
  ! grep -Eq '^## (\[Unreleased\]|Unreleased)([[:space:]]|$)' CHANGELOG.md || fail "Unreleased section must be frozen"
  first=$(grep -m1 '^## ' CHANGELOG.md || true)
  [[ $first =~ ^"## [$version] - "[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || fail "First changelog section must be the frozen release version and date"
fi
printf 'VERSION CHECK PASS: %s%s\n' "$version" "${1:+ (frozen release)}"
