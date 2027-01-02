extends RefCounted
## 试玩报告仅在玩家明确点击保存时写入本地 user://，不联网，不收集身份信息。
const REPORT_DIRECTORY := "user://playtest_reports"
const STATION_REPORT_DIRECTORY := "user://station_reports"
const BUILD_IDENTITY := "res://resources/playtest_build.json"
const Progress = preload("res://scripts/core/station_progress.gd")

# 编辑器运行没有打包身份，不能冒充已验收的导出版本。
static func build_identity() -> Dictionary:
	if not FileAccess.file_exists(BUILD_IDENTITY):
		return {"source_commit": "unpackaged", "source_tree": "unpackaged"}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILD_IDENTITY))
	if data is Dictionary and data.get("schema") == 1 and data.has("source_commit") and data.has("source_tree"):
		return data.duplicate(true)
	return {"source_commit": "invalid", "source_tree": "invalid"}

static func snapshot(rows: Array[Dictionary], selection: Array[int], stats: Dictionary, elapsed: float, wall_seconds: float, paused_seconds: float, retries: int) -> Dictionary:
	return {
		"schema": 1,
		"game": "Vector Shift",
		"version": String(ProjectSettings.get_setting("application/config/version", "0.1.0")),
		"engine": Engine.get_version_info().string,
		"platform": OS.get_name(),
		"build": build_identity(),
		"selection": selection.duplicate(),
		"driver": stats.duplicate(true),
		"simulation_seconds": elapsed,
		"wall_seconds": wall_seconds,
		"paused_wall_seconds": paused_seconds,
		"retries": retries,
		"rooms": rows.duplicate(true),
	}

static func save_local(report: Dictionary, directory: String = REPORT_DIRECTORY) -> Dictionary:
	if report.is_empty() or int(report.get("schema", 0)) != 1 or report.has("kind") or report.get("rooms", []).size() != 4:
		return {"ok": false, "error": "No completed trial report"}
	return _write_local(report, directory)

# 三工段报告使用独立类型和目录，保留四房间 JSON 与既有校验器兼容性。
static func save_station_local(report: Dictionary, directory: String = STATION_REPORT_DIRECTORY) -> Dictionary:
	if not _valid_station_report(report):
		return {"ok": false, "error": "No completed station report"}
	return _write_local(report, directory)

# 保存入口只接受本机完整快照，不把不完整数据当作已完成报告。
static func _valid_station_report(report: Dictionary) -> bool:
	if report.get("kind") != "station" or report.get("schema") != 1:
		return false
	var rooms: Variant = report.get("rooms")
	var seed: Variant = report.get("seed")
	var upgrades: Variant = report.get("upgrades")
	if not rooms is Array or rooms.size() != 3 or not seed is int or seed < 0 or seed > 2147483647 or not upgrades is Array or upgrades.size() != 2:
		return false
	if upgrades[0] == upgrades[1] or upgrades.any(func(id): return id not in ["impulse", "range", "capacity", "efficiency"]):
		return false
	if report.get("dispatch_route") not in Progress.ROUTE_IDS or report.get("contract") not in ["disabled", "fulfilled", "failed"] or not report.get("progress_saved") is bool:
		return false
	var encounter: Variant = report.get("freight_encounter")
	if report.dispatch_route == "freight" and encounter not in ["standard", "brake_field", "mixed_patrol", "mixed_brake"]:
		return false
	if report.dispatch_route != "freight" and encounter != null:
		return false
	for i in range(rooms.size()):
		if not rooms[i] is Dictionary or rooms[i].get("room") != i + 1 or not rooms[i].get("name") is String:
			return false
	return report.get("driver") is Dictionary and report.get("final_driver") is Dictionary and report.get("selection") is Array and report.get("module_ids") is Array

static func _write_local(report: Dictionary, directory: String) -> Dictionary:
	# 目录参数只供隔离测试注入，UI 固定使用各自的本机报告目录。
	var relative := directory.trim_prefix("user://")
	if not directory.begins_with("user://") or relative.is_empty() or "\\" in relative or ":" in relative or ".." in relative.split("/") or "." in relative.split("/"):
		return {"ok": false, "error": "Invalid report directory"}
	var absolute := ProjectSettings.globalize_path(directory)
	var create_error := DirAccess.make_dir_recursive_absolute(absolute)
	if create_error != OK:
		return {"ok": false, "error": error_string(create_error)}
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var stem := "vector-shift-" + stamp + "-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var path := directory.path_join(stem + ".json")
	var suffix := 0
	while FileAccess.file_exists(path):
		suffix += 1
		path = directory.path_join(stem + "-" + str(suffix) + ".json")
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": error_string(FileAccess.get_open_error())}
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return {"ok": false, "error": error_string(write_error)}
	var move_error := DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))
	if move_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return {"ok": false, "error": error_string(move_error)}
	return {"ok": true, "path": ProjectSettings.globalize_path(path)}
