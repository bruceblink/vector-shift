#!/usr/bin/env bash
# 唯一远端游戏回归清单。quick 加速确定性物理步；full 保留原实时检查和双语言完整报告。
set -euo pipefail
cd "$(dirname "$0")/.."
profile="${1:-quick}"
if [[ "$profile" != quick && "$profile" != full ]]; then
  echo "usage: bash tools/run_ci.sh [quick|full]" >&2
  exit 2
fi
godot_bin="${GODOT_BIN:-godot}"
engine="$("$godot_bin" --version)"
case "$engine" in
  4.7.2.stable.official.*) ;;
  *) echo "Unsupported Godot: $engine" >&2; exit 1 ;;
esac
# 每个用例使用独立数据目录，禁止读取其他用例或玩家历史存档。
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export XDG_DATA_HOME="$work/startup/data" XDG_CONFIG_HOME="$work/startup/config" XDG_CACHE_HOME="$work/startup/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
run_checked() {
  local label="$1" rc=0
  shift
  local log="$work/test.log"
  local started="$SECONDS"
  "$@" >"$log" 2>&1 || rc=$?
  # CI 容器的既有无头诊断仅说明系统字体不可用，不代表脚本解析失败。
  # 不安装额外系统包；只允许这一条精确诊断，其他错误及非零退出仍失败。
  local font_diagnostic='ERROR: Unable to load fontconfig, system font support is disabled.'
  if [[ "$rc" != 0 ]] || grep -E '^(SCRIPT ERROR|ERROR:|Parse Error)' "$log" | grep -vFx "$font_diagnostic" >/dev/null; then
    cat "$log"
    echo "FAIL $label (exit $rc)" >&2
    return 1
  fi
  if grep -Fxq "$font_diagnostic" "$log"; then
    echo "HEADLESS DIAGNOSTIC $label: $font_diagnostic"
  fi
  # 成功日志保留最后三行，以便回读矩阵计数和实际测试结论。
  if [[ "$label" != import && "$label" != startup ]]; then tail -n 3 "$log"; fi
  printf 'PASS %s (%ss)\n' "$label" "$((SECONDS - started))"
}
run_checked import timeout 120s "$godot_bin" --headless --path . --editor --quit
run_checked startup timeout 10s "$godot_bin" --headless --path . --quit-after 3
# name|timeout_seconds|full_timing|language|profile
cases=(
  "project_smoke.gd|30|real|en|both"
  "vector_system_smoke.gd|30|real|en|both"
  "combat_system_smoke.gd|30|real|en|both"
  "chain_collision_smoke.gd|30|real|en|both"
  "player_health_smoke.gd|30|real|en|both"
  "hazard_zone_smoke.gd|30|real|en|both"
  "projectile_smoke.gd|30|real|en|both"
  "combat_room_smoke.gd|30|real|en|both"
  "impact_physics_smoke.gd|30|real|en|both"
  "combat_room_input_smoke.gd|30|real|en|both"
  "equipment_loadout_smoke.gd|30|real|en|both"
  "equipment_input_smoke.gd|30|real|en|both"
  "energy_recovery_smoke.gd|60|real|en|both"
  "equipment_catalog_smoke.gd|30|real|en|both"
  "mass_coupler_smoke.gd|30|real|en|both"
  "loadout_menu_smoke.gd|60|real|en|both"
  "vector_feedback_smoke.gd|45|real|en|both"
  "representative_trial_smoke.gd|90|real|en|both"
  "physical_interactions_smoke.gd|60|real|en|both"
  "active_enemy_smoke.gd|90|real|en|both"
  "physics_stability_smoke.gd|80|real|en|both"
  "full_loadout_matrix_smoke.gd|180|fixed|en|both"
  "playtest_session_smoke.gd|100|real|en|full-only"
  "station_progress_smoke.gd|30|real|en|both"
  "station_suspension_smoke.gd|90|fixed|en|both"
  "station_unlocks_smoke.gd|30|fixed|en|both"
  "assembly_station_smoke.gd|45|fixed|en|both"
  "station_branch_smoke.gd|90|fixed|en|both"
  "station_reward_pool_smoke.gd|90|fixed|en|both"
  "station_encounter_smoke.gd|90|fixed|en|both"
  "station_patrol_smoke.gd|120|fixed|en|both"
  "station_layout_smoke.gd|120|fixed|en|both"
  "station_risk_smoke.gd|90|fixed|en|both"
  "station_rebound_smoke.gd|90|fixed|en|both"
  "station_seed_input_smoke.gd|45|fixed|en|both"
  "station_report_smoke.gd|90|fixed|en|both"
  "station_calibration_smoke.gd|90|fixed|en|both"
  "station_crossfeed_smoke.gd|90|fixed|en|both"
  "crossfeed_time_trial_smoke.gd|60|fixed|en|both"
  "bay_sprint_smoke.gd|60|fixed|en|both"
  "aerial_relay_smoke.gd|60|fixed|en|both"
  "warden_reaim_smoke.gd|90|fixed|en|both"
  "audio_runtime_smoke.gd|45|fixed|en|both"
  "audio_settings_smoke.gd|45|fixed|en|both"
  "playtest_session_smoke.gd|100|real|zh_CN|both"
)
passed=0
skipped=0
suite_start="$SECONDS"
for case_spec in "${cases[@]}"; do
  IFS='|' read -r name limit full_timing language scope <<< "$case_spec"
  if [[ "$profile" == quick && "$scope" == full-only ]]; then
    skipped=$((skipped + 1))
    continue
  fi
  export XDG_DATA_HOME="$work/$passed/data" XDG_CONFIG_HOME="$work/$passed/config" XDG_CACHE_HOME="$work/$passed/cache"
  mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  flags=(--headless --language "$language")
  if [[ "$profile" == quick || "$full_timing" == fixed ]]; then
    flags+=(--fixed-fps 60)
  fi
  run_checked "$name [$language]" timeout "${limit}s" "$godot_bin" "${flags[@]}" --path . --script "res://tests/$name"
  passed=$((passed + 1))
done
printf 'CI SUITE profile=%s passed=%d full_only_skipped=%d seconds=%d\n' "$profile" "$passed" "$skipped" "$((SECONDS - suite_start))"
