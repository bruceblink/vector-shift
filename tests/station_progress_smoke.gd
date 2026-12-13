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
	if not _check(not Progress.record_completion(0, 0, _path).ok and not Progress.record_completion(1234, -1, _path).ok and not FileAccess.file_exists(_path), "无效结算不可写入"):
		return
	if not _check(Progress.record_completion(12345, 2, _path).ok, "首次完成应保存"):
		return
	var first := Progress.load_record(_path)
	if not _check(first.ok and first.record.completed_runs == 1 and first.record.best_simulation_ms == 12345 and first.record.last_retries == 2, "首次记录需可重新读取"):
		return
	if not _check(Progress.record_completion(20000, 0, _path).ok and Progress.record_completion(10000, 1, _path).ok, "连续保存应成功"):
		return
	var third := Progress.load_record(_path)
	if not _check(third.ok and third.record == {"schema": 1, "completed_runs": 3, "best_simulation_ms": 10000, "last_simulation_ms": 10000, "last_retries": 1}, "计数和最佳时间应正确更新"):
		return
	var bad_records := [
		"{invalid", "{}", "[]", JSON.stringify({"schema": 2, "completed_runs": 1, "best_simulation_ms": 10, "last_simulation_ms": 10, "last_retries": 0}),
		JSON.stringify({"schema": 1, "completed_runs": 1.5, "best_simulation_ms": 10, "last_simulation_ms": 10, "last_retries": 0}),
		JSON.stringify({"schema": 1, "completed_runs": 1, "best_simulation_ms": 20, "last_simulation_ms": 10, "last_retries": 0}),
		JSON.stringify({"schema": 1, "completed_runs": true, "best_simulation_ms": 10, "last_simulation_ms": 10, "last_retries": 0}),
		"x".repeat(4097),
	]
	for contents in bad_records:
		if not _reject_and_preserve(contents):
			return
	var limit := JSON.stringify({"schema": 1, "completed_runs": Progress.LIMIT, "best_simulation_ms": 10, "last_simulation_ms": 10, "last_retries": 0})
	var file := FileAccess.open(_path, FileAccess.WRITE)
	if not _check(file != null, "上限测试文件应可写入"):
		return
	file.store_string(limit)
	file.close()
	if not _check(Progress.load_record(_path).ok and not Progress.record_completion(1234, 0, _path).ok and FileAccess.get_file_as_string(_path) == limit, "计数溢出应拒绝且保留原记录"):
		return
	var missing_parent := _path + "/record.json"
	if not _check(not Progress.record_completion(1234, 0, missing_parent).ok and FileAccess.get_file_as_string(_path) == limit, "写入失败不得报告已保存"):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	print("Station progress storage, best time, corruption preservation, limits and failed writes passed")
	quit(0)

func _reject_and_preserve(contents: String) -> bool:
	var file := FileAccess.open(_path, FileAccess.WRITE)
	if not _check(file != null, "损坏记录测试文件应可写入"):
		return false
	file.store_string(contents)
	file.close()
	return _check(not Progress.load_record(_path).ok and not Progress.record_completion(1234, 0, _path).ok and FileAccess.get_file_as_string(_path) == contents, "损坏或未知版本记录必须原样保留")
