extends RefCounted
## 装配站本地通关记录。只保存完成后的统计，不恢复战斗状态或修改装备。
const PATH := "user://station_progress.json"
const SCHEMA := 1
const LIMIT := 2147483647
const MAX_BYTES := 4096

static func _empty_record() -> Dictionary:
	return {"schema": SCHEMA, "completed_runs": 0, "best_simulation_ms": 0,
		"last_simulation_ms": 0, "last_retries": 0}

# JSON 数值可能被解析为浮点数，只接受安全范围内的整数。
static func _valid_integer(value: Variant, minimum: int = 0) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and float(value) >= float(minimum) and float(value) <= float(LIMIT) \
		and floorf(float(value)) == float(value)

static func _valid_record(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 5 or value.get("schema") != SCHEMA:
		return false
	if not _valid_integer(value.get("schema"), 1) or not _valid_integer(value.get("completed_runs"), 1):
		return false
	if not _valid_integer(value.get("best_simulation_ms"), 1) or not _valid_integer(value.get("last_simulation_ms"), 1):
		return false
	if not _valid_integer(value.get("last_retries")):
		return false
	return value.best_simulation_ms <= value.last_simulation_ms

# 缺失文件是首次游玩；无效文件与读取失败必须区分，不自动清空旧数据。
static func load_record(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
			return {"ok": false, "reason": "invalid"}
		return {"ok": true, "record": _empty_record()}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "reason": "read"}
	if file.get_length() > MAX_BYTES:
		file.close()
		return {"ok": false, "reason": "invalid"}
	var contents := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(contents) != OK or not _valid_record(parser.data):
		return {"ok": false, "reason": "invalid"}
	var record: Dictionary = parser.data
	for key in record:
		record[key] = int(record[key])
	return {"ok": true, "record": record}

# 在同目录完成临时文件写入后再替换；失败保留原记录，不伪造已保存状态。
static func record_completion(simulation_ms: int, retries: int, path: String = PATH) -> Dictionary:
	if not _valid_integer(simulation_ms, 1) or not _valid_integer(retries):
		return {"ok": false, "reason": "invalid_completion"}
	var loaded := load_record(path)
	if not loaded.ok:
		return loaded
	var record: Dictionary = loaded.record
	if record.completed_runs >= LIMIT:
		return {"ok": false, "reason": "limit"}
	record.completed_runs += 1
	record.best_simulation_ms = simulation_ms if record.best_simulation_ms == 0 else mini(record.best_simulation_ms, simulation_ms)
	record.last_simulation_ms = simulation_ms
	record.last_retries = retries
	var temporary := path + "." + Crypto.new().generate_random_bytes(8).hex_encode() + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "reason": "write"}
	file.store_string(JSON.stringify(record, "\t") + "\n")
	file.flush()
	var write_error := file.get_error()
	file.close()
	var temporary_absolute := ProjectSettings.globalize_path(temporary)
	if write_error != OK:
		DirAccess.remove_absolute(temporary_absolute)
		return {"ok": false, "reason": "write"}
	if DirAccess.rename_absolute(temporary_absolute, ProjectSettings.globalize_path(path)) != OK:
		DirAccess.remove_absolute(temporary_absolute)
		return {"ok": false, "reason": "write"}
	return {"ok": true, "record": record}
