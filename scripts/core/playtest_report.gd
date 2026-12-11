extends RefCounted
## 试玩报告仅在玩家明确点击保存时写入本地 user://，不联网，不收集身份信息。
const REPORT_DIRECTORY := "user://playtest_reports"
const BUILD_IDENTITY := "res://resources/playtest_build.json"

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
	if report.is_empty() or int(report.get("schema", 0)) != 1 or report.get("rooms", []).size() != 4:
		return {"ok": false, "error": "No completed trial report"}
	# 目录参数只供隔离测试注入，UI 固定使用 REPORT_DIRECTORY。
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
