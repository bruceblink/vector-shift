extends SceneTree
## 检查存档格式、首次读取、连续结算、损坏数据保护和写入失败。
const Progress = preload("res://scripts/core/station_progress.gd")
var _path := "user://station-progress-test-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"

func _init() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
		quit(1)
	return condition

func _run() -> void:
	var fresh := Progress.load_record(_path)
	if not _check(fresh.ok and fresh.record.completed_runs == 0 and not FileAccess.file_exists(_path), "首次启动应为空且不创建存档"):
		return
	if not _check(not Progress.record_completion(0, 0, "freight", _path).ok and not Progress.record_completion(1234, -1, "freight", _path).ok and not Progress.record_completion(1234, 0, "unknown", _path).ok and not FileAccess.file_exists(_path), "无效结算或路线不可写入"):
		return
	if not _check(Progress.record_completion(12345, 2, "freight", _path).ok, "首次完成应保存"):
		return
	var first := Progress.load_record(_path)
	if not _check(first.ok and first.record.completed_runs == 1 and first.record.best_simulation_ms == 12345 and first.record.last_retries == 2 and first.record.routes.freight == {"completed_runs": 1, "best_simulation_ms": 12345}, "首次记录及路线需可重新读取"):
		return
	if not _check(Progress.record_completion(20000, 0, "relay", _path).ok and Progress.record_completion(10000, 1, "freight", _path).ok, "连续保存应成功"):
		return
	var third := Progress.load_record(_path)
	if not _check(third.ok and third.record.schema == Progress.SCHEMA and third.record.completed_runs == 3 and third.record.best_simulation_ms == 10000 and third.record.last_simulation_ms == 10000 and third.record.last_retries == 1 and third.record.routes.freight == {"completed_runs": 2, "best_simulation_ms": 10000} and third.record.routes.relay == {"completed_runs": 1, "best_simulation_ms": 20000} and third.record.routes.rebound.completed_runs == 0, "总次数和各路线最佳用时应独立更新"):
		return
	if not _check_legacy_migration() or not _check_version_two_migration(third.record):
		return
	var bad_records := [
		"{invalid", "{}", "[]", JSON.stringify({"schema": 2, "completed_runs": 1, "best_simulation_ms": 10, "last_simulation_ms": 10, "last_retries": 0}),
		JSON.stringify({"schema": 1, "completed_runs": 1.5, "best_simulation_ms": 10, "last_simulation_ms": 10, "last_retries": 0}),
		JSON.stringify({"schema": 1, "completed_runs": 1, "best_simulation_ms": 20, "last_simulation_ms": 10, "last_retries": 0}),
		JSON.stringify({"schema": 1, "completed_runs": true, "best_simulation_ms": 10, "last_simulation_ms": 10, "last_retries": 0}),
		"x".repeat(4097),
	]
	var inconsistent: Dictionary = third.record.duplicate(true)
	inconsistent.routes.freight.completed_runs = 4
	bad_records.append(JSON.stringify(inconsistent))
	inconsistent = third.record.duplicate(true)
	inconsistent.routes.relay.best_simulation_ms = 1
	bad_records.append(JSON.stringify(inconsistent))
	inconsistent = third.record.duplicate(true)
	inconsistent.routes.erase("calibration")
	bad_records.append(JSON.stringify(inconsistent))
	for contents in bad_records:
		if not _reject_and_preserve(contents):
			return
	var limit := JSON.stringify({"schema": 1, "completed_runs": Progress.LIMIT, "best_simulation_ms": 10, "last_simulation_ms": 10, "last_retries": 0})
	var file := FileAccess.open(_path, FileAccess.WRITE)
	if not _check(file != null, "上限测试文件应可写入"):
		return
	file.store_string(limit)
	file.close()
	if not _check(Progress.load_record(_path).ok and not Progress.record_completion(1234, 0, "freight", _path).ok and FileAccess.get_file_as_string(_path) == limit, "计数溢出应拒绝且保留原记录"):
		return
	var missing_parent := _path + "/record.json"
	if not _check(not Progress.record_completion(1234, 0, "freight", missing_parent).ok and FileAccess.get_file_as_string(_path) == limit, "写入失败不得报告已保存"):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	print("Station progress storage, route records, legacy migration, best time, corruption preservation, limits and failed writes passed")
	quit(0)

# 旧版本读取时不重写文件，下次结算才加入准确的新路线记录。
func _check_legacy_migration() -> bool:
	var legacy := JSON.stringify({"schema": 1, "completed_runs": 3, "best_simulation_ms": 5000, "last_simulation_ms": 8000, "last_retries": 2})
	var file := FileAccess.open(_path, FileAccess.WRITE)
	file.store_string(legacy)
	file.close()
	var loaded := Progress.load_record(_path)
	if not _check(loaded.ok and loaded.record.completed_runs == 3 and loaded.record.routes.freight.completed_runs == 0 and loaded.record.routes.relay.completed_runs == 0 and FileAccess.get_file_as_string(_path) == legacy, "旧总进度应可读且不猜测历史路线"):
		return false
	if not _check(Progress.record_completion(9000, 0, "calibration", _path).ok, "旧记录应可在实际结算时升级"):
		return false
	var migrated := Progress.load_record(_path)
	return _check(migrated.ok and migrated.record.schema == Progress.SCHEMA and migrated.record.completed_runs == 4 and migrated.record.best_simulation_ms == 5000 and migrated.record.routes.calibration == {"completed_runs": 1, "best_simulation_ms": 9000} and migrated.record.routes.freight.completed_runs == 0, "升级保留旧统计，只记录新增通关的实际路线")

func _check_version_two_migration(record: Dictionary) -> bool:
	var old := record.duplicate(true)
	old.schema = 2
	old.routes.erase("crossfeed")
	var contents := JSON.stringify(old)
	var file := FileAccess.open(_path, FileAccess.WRITE)
	file.store_string(contents)
	file.close()
	var loaded := Progress.load_record(_path)
	if not _check(loaded.ok and loaded.record == record and FileAccess.get_file_as_string(_path) == contents, "版本 2 读取应保留四条路线和原文件"):
		return false
	var completed := Progress.record_completion(12000, 1, "crossfeed", _path)
	var expected := record.duplicate(true)
	expected.completed_runs += 1
	expected.last_simulation_ms = 12000
	expected.routes.crossfeed = {"completed_runs": 1, "best_simulation_ms": 12000}
	return _check(completed.ok and Progress.load_record(_path).record == expected and FileAccess.get_file_as_string(_path) != contents, "新路线结算才写入版本 3，旧路线记录保持原值")

func _reject_and_preserve(contents: String) -> bool:
	var file := FileAccess.open(_path, FileAccess.WRITE)
	if not _check(file != null, "损坏记录测试文件应可写入"):
		return false
	file.store_string(contents)
	file.close()
	return _check(not Progress.load_record(_path).ok and not Progress.record_completion(1234, 0, "freight", _path).ok and FileAccess.get_file_as_string(_path) == contents, "损坏或未知版本记录必须原样保留")
