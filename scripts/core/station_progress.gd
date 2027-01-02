extends RefCounted
## 装配站本地通关记录。只保存完成后的统计，不恢复战斗状态或修改装备。
const PATH := "user://station_progress.json"
const SCHEMA := 3
const VERSION_TWO_ROUTE_IDS := ["freight", "relay", "rebound", "calibration"]
const ROUTE_IDS := VERSION_TWO_ROUTE_IDS + ["crossfeed"]
const LIMIT := 2147483647
const MAX_BYTES := 4096

static func _empty_record() -> Dictionary:
	return {"schema": SCHEMA, "completed_runs": 0, "best_simulation_ms": 0,
		"last_simulation_ms": 0, "last_retries": 0, "routes": _empty_routes()}

static func _empty_routes() -> Dictionary:
	var routes := {}
	for route_id in ROUTE_IDS:
		routes[route_id] = {"completed_runs": 0, "best_simulation_ms": 0}
	return routes

# JSON 数值可能被解析为浮点数，只接受安全范围内的整数。
static func _valid_integer(value: Variant, minimum: int = 0) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and float(value) >= float(minimum) and float(value) <= float(LIMIT) \
		and floorf(float(value)) == float(value)

static func _valid_record(value: Variant) -> bool:
	if not value is Dictionary or not _valid_integer(value.get("schema"), 1):
		return false
	var schema := int(value.schema)
	if schema not in [1, 2, SCHEMA] or value.size() != (5 if schema == 1 else 6):
		return false
	if not _valid_integer(value.get("completed_runs"), 1):
		return false
	if not _valid_integer(value.get("best_simulation_ms"), 1) or not _valid_integer(value.get("last_simulation_ms"), 1):
		return false
	if not _valid_integer(value.get("last_retries")):
		return false
	if value.best_simulation_ms > value.last_simulation_ms:
		return false
	return schema == 1 or _valid_routes(value, VERSION_TWO_ROUTE_IDS if schema == 2 else ROUTE_IDS)

# 旧版没有路线信息，已知路线次数之和可以小于总次数。已知最佳用时不能优于全局最佳。
static func _valid_routes(record: Dictionary, route_ids: Array) -> bool:
	var routes: Variant = record.get("routes")
	if not routes is Dictionary or routes.size() != route_ids.size():
		return false
	var known_runs := 0
	for route_id in route_ids:
		var route: Variant = routes.get(route_id)
		if not route is Dictionary or route.size() != 2:
			return false
		if not _valid_integer(route.get("completed_runs")) or not _valid_integer(route.get("best_simulation_ms")):
			return false
		if route.completed_runs == 0:
			if route.best_simulation_ms != 0:
				return false
		elif route.best_simulation_ms < record.best_simulation_ms:
			return false
		known_runs += int(route.completed_runs)
	return known_runs <= int(record.completed_runs)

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
	# 旧版本只在内存中补齐路线，保留已知统计，实际结算后才写入新版。
	if int(record.schema) < SCHEMA:
		var routes := _empty_routes()
		routes.merge(record.get("routes", {}), true)
		record.routes = routes
		record.schema = SCHEMA
	for key in record:
		if key != "routes":
			record[key] = int(record[key])
	for route_id in ROUTE_IDS:
		var route: Dictionary = record.routes[route_id]
		route.completed_runs = int(route.completed_runs)
		route.best_simulation_ms = int(route.best_simulation_ms)
	return {"ok": true, "record": record}

# 在同目录完成临时文件写入后再替换；失败保留原记录，不伪造已保存状态。
static func record_completion(simulation_ms: int, retries: int, route_id: String, path: String = PATH) -> Dictionary:
	if route_id not in ROUTE_IDS or not _valid_integer(simulation_ms, 1) or not _valid_integer(retries):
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
	var route: Dictionary = record.routes[route_id]
	route.completed_runs += 1
	route.best_simulation_ms = simulation_ms if route.best_simulation_ms == 0 else mini(route.best_simulation_ms, simulation_ms)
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
