extends RefCounted
## 保存已离场工段的奖励检查点。文件仅承载局内数据，不授予通关或解锁。
const Catalog = preload("res://scripts/equipment/equipment_catalog.gd")
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Rewards = preload("res://scripts/equipment/station_rewards.gd")
const Station = preload("res://scripts/world/assembly_station.gd")
const PATH := "user://station_suspension.json"
const SCHEMA := 1
const MAX_BYTES := 8192

# 缺失文件表示无暂存。目录、未知版本和无效数据保留原样，交给菜单提示。
static func load_checkpoint(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
			return {"ok": false, "reason": "invalid"}
		return {"ok": true, "checkpoint": {}}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "reason": "read"}
	if file.get_length() > MAX_BYTES:
		return {"ok": false, "reason": "invalid"}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return {"ok": false, "reason": "invalid"}
	var checkpoint := _decode(parser.data)
	if checkpoint.is_empty():
		return {"ok": false, "reason": "invalid"}
	return {"ok": true, "checkpoint": checkpoint}

# 在同目录写完再替换。未成功写入时由调用方保留当前奖励界面。
static func save_checkpoint(checkpoint: Dictionary, path: String = PATH) -> Error:
	var temporary := path + "." + Crypto.new().generate_random_bytes(8).hex_encode() + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(checkpoint, "\t") + "\n")
	file.flush()
	var result := file.get_error()
	file.close()
	var absolute := ProjectSettings.globalize_path(temporary)
	if result == OK:
		result = DirAccess.rename_absolute(absolute, ProjectSettings.globalize_path(path))
	if result != OK:
		DirAccess.remove_absolute(absolute)
	return result

# 调用方只有在成功移除后才可继续，防止同一暂存被反复恢复。
static func consume_checkpoint(path: String = PATH) -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

static func _whole_number(value: Variant, lower: int = 0, upper: int = Rewards.MAX_SEED) -> bool:
	return (value is int or value is float) and value >= lower and value <= upper and floorf(float(value)) == float(value)

# 从固定模块 ID 重建选择索引。拒绝未知模块或同槽重复，避免目录排序变化时错配。
static func _selection_for(ids: Variant) -> Array[int]:
	if not ids is Array or ids.size() > Catalog.SLOT_NAMES.size():
		return []
	var selection: Array[int] = []
	var matched := 0
	for slot in range(Catalog.SLOT_NAMES.size()):
		var options := Catalog.options_for(slot)
		var choice := 0
		for index in range(options.size()):
			if String(options[index].module_id) in ids:
				if choice != 0:
					return []
				choice = index + 1
				matched += 1
		selection.append(choice)
	return selection if matched == ids.size() else []

# 所有外部字段在读取时核验一次。返回值使用运行时枚举和目录索引。
static func _decode(data: Variant) -> Dictionary:
	if not data is Dictionary or not _whole_number(data.get("schema"), SCHEMA, SCHEMA):
		return {}
	if not _whole_number(data.get("seed")) or not _whole_number(data.get("trial_ticks"), 1) or not _whole_number(data.get("wall_ms")) or not _whole_number(data.get("paused_ms"), 0, int(data.wall_ms)):
		return {}
	if not data.get("route") is String or not data.get("first_upgrade") is String or not data.get("contract_selected") is bool or not data.get("contract_earned") is bool:
		return {}
	var route: int = Station.DispatchRoute.get(data.route.to_upper(), -1)
	var upgrade: int = Driver.Upgrade.get(data.first_upgrade.to_upper(), -1)
	var selection := _selection_for(data.get("module_ids"))
	var rooms: Variant = data.get("rooms")
	if selection.is_empty() or not rooms is Array or rooms.size() not in [1, 2]:
		return {}
	var seed_value := int(data.seed)
	if rooms.size() == 1:
		if route != Station.DispatchRoute.FREIGHT or upgrade != Driver.Upgrade.NONE or data.contract_selected or data.contract_earned:
			return {}
	elif not Station.is_valid_dispatch_route(route) or not Rewards.draw(seed_value).has(upgrade) or (data.contract_earned and not data.contract_selected):
		return {}
	var total_seconds := 0.0
	var total_retries := 0
	for index in range(rooms.size()):
		var row: Variant = rooms[index]
		if not _valid_room(row, index + 1):
			return {}
		total_seconds += float(row.seconds)
		total_retries += int(row.retries)
		row.room = int(row.room)
		row.chain = int(row.chain)
		row.retries = int(row.retries)
	if not is_equal_approx(total_seconds, float(data.trial_ticks) / Engine.physics_ticks_per_second) or total_retries > Rewards.MAX_SEED:
		return {}
	return {
		"selection": selection, "seed": seed_value, "route": route, "first_upgrade": upgrade,
		"contract_selected": data.contract_selected, "contract_earned": data.contract_earned,
		"trial_ticks": int(data.trial_ticks), "wall_ms": int(data.wall_ms), "paused_ms": int(data.paused_ms),
		"retry_count": total_retries, "rooms": rooms,
	}

static func _valid_room(row: Variant, index: int) -> bool:
	if not row is Dictionary or not _whole_number(row.get("room"), index, index) or not row.get("name") is String or row.name.is_empty():
		return false
	if not _whole_number(row.get("retries")) or not _whole_number(row.get("chain")):
		return false
	for key in ["seconds", "hull", "energy", "capacity", "reserve"]:
		var value: Variant = row.get(key)
		if not (value is int or value is float) or not is_finite(float(value)) or value < 0:
			return false
	return row.seconds > 0 and row.hull > 0 and row.capacity > 0 and row.energy <= row.capacity
