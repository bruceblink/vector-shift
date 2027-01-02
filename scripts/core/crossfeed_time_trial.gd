extends RefCounted
## 固定的单房间计时规则和个人纪录。房间、装备或计时规则变化时更换纪录版本。
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Route = preload("res://scripts/world/laboratory_route.gd")
const Station = preload("res://scripts/world/assembly_station.gd")
const LocalJson = preload("res://scripts/core/local_json_file.gd")
const PATH := "user://crossfeed_time_trial_v1.json"
const MAX_TIME_MS := 2147483647
enum Result { UNCHANGED, IMPROVED, SAVE_FAILED }

static func create_room(driver: Driver) -> Node2D:
	var room := Route.create(1, driver, true, Station.DispatchRoute.CROSSFEED)
	if room != null:
		room.location_name = "CROSSFEED TIME TRIAL"
		var objective := room.get_node("CombatRoom")
		objective.room_number = 1
		objective.room_total = 1
		room.get_node("Interface/Footer").add_theme_color_override("font_color", Color("65DACE"))
	return room

# 0 表示尚无完整成绩，-1 表示文件不可读或内容无效。
static func best_time_ms(path: String = PATH) -> int:
	if not FileAccess.file_exists(path):
		return -1 if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)) else 0
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 128:
		return -1
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return -1
	var data: Variant = parser.data
	if not data is Dictionary or data.size() != 1:
		return -1
	var value: Variant = data.get("best_ms")
	if (value is int or value is float) and value >= 1 and value <= MAX_TIME_MS and floorf(float(value)) == float(value):
		return int(value)
	return -1

# 同成绩和更慢的成绩不写入磁盘，无法读取的旧纪录保留原样。
static func record_clear(milliseconds: int, path: String = PATH) -> Result:
	var best := best_time_ms(path)
	if best < 0 or milliseconds <= 0 or milliseconds > MAX_TIME_MS:
		return Result.SAVE_FAILED
	if best > 0 and milliseconds >= best:
		return Result.UNCHANGED
	var status := LocalJson.write_atomic({"best_ms": milliseconds}, path)
	return Result.IMPROVED if status == OK else Result.SAVE_FAILED
