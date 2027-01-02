extends RefCounted
## 固定赛程共用物理步计时。冲刺只比较同一轮个人最佳的累计用时。
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Route = preload("res://scripts/world/laboratory_route.gd")
const Station = preload("res://scripts/world/assembly_station.gd")
const LocalJson = preload("res://scripts/core/local_json_file.gd")
const PATH := "user://crossfeed_time_trial_v1.json"
const SPRINT_PATH := "user://bay_sprint_v1.json"
const INTERCEPT_PATH := "user://aerial_relay_v1.json"
const SPRINT_ROOMS := [Station.DispatchRoute.REBOUND, Station.DispatchRoute.CALIBRATION, Station.DispatchRoute.CROSSFEED]
const MAX_TIME_MS := 2147483647
enum Result { UNCHANGED, IMPROVED, SAVE_FAILED }
enum Course { CROSSFEED, SPRINT, INTERCEPT }

var course: Course
var sprint: bool:
	get: return course == Course.SPRINT
var splits: Array[int] = []
var previous: Array[int]
var _path: String

func _init(selected: Course, path: String) -> void:
	course = selected
	_path = path
	previous = _read_times(path, sprint)

# 独立赛程复用基础房间的碰撞和目标组件，在入树前设置各自的布局。
func create_room(driver: Driver, index: int) -> Node2D:
	var branch: int = SPRINT_ROOMS[index] if sprint else Station.DispatchRoute.CROSSFEED
	if course == Course.INTERCEPT:
		branch = Station.DispatchRoute.RELAY
	var room := Route.create(1, driver, true, branch)
	if room == null:
		return null
	match course:
		Course.SPRINT:
			room.location_name = "THREE-BAY SPRINT"
			if index == SPRINT_ROOMS.size() - 1:
				Station.configure_sprint_finale(room)
		Course.INTERCEPT:
			room.location_name = "AERIAL RELAY"
			Station.configure_aerial_relay(room)
		Course.CROSSFEED:
			room.location_name = "CROSSFEED TIME TRIAL"
	var objective := room.get_node("CombatRoom")
	objective.room_number = index + 1
	objective.room_total = SPRINT_ROOMS.size() if sprint else 1
	return room

# 复盘按相邻清场时刻计算单舱耗时。首轮和旧纪录损坏时，比较栏留空。
static func durations(times: Array[int]) -> Array[int]:
	var segments: Array[int] = []
	if times.size() == SPRINT_ROOMS.size():
		var start := 0
		for finish in times:
			segments.append(finish - start)
			start = finish
	return segments

# 只有确认离开最后一舱才提交整轮成绩。
func save() -> Result:
	if splits.size() != (SPRINT_ROOMS.size() if sprint else 1):
		return Result.SAVE_FAILED
	if not sprint:
		return record_clear(splits[0], _path)
	return _save_if_faster(splits.back(), _path, {"splits_ms": splits}, true)

# 0 表示首次挑战，-1 表示旧纪录无法安全读取。
static func best_time_ms(path: String = PATH, sprint_record: bool = false) -> int:
	var times := _read_times(path, sprint_record)
	return 0 if times.is_empty() else times.back()

# 单舱仍读取原来的 best_ms。冲刺文件仅保存三个严格递增的累计毫秒数。
static func _read_times(path: String, sprint_record: bool) -> Array[int]:
	if not FileAccess.file_exists(path):
		if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
			return [-1]
		return []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 128:
		return [-1]
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return [-1]
	var data: Variant = parser.data
	if not data is Dictionary or data.size() != 1:
		return [-1]
	var values: Variant = data.get("splits_ms") if sprint_record else [data.get("best_ms")]
	if not values is Array or values.size() != (SPRINT_ROOMS.size() if sprint_record else 1):
		return [-1]
	var times: Array[int] = []
	var last := 0
	for value in values:
		if not (value is int or value is float) or value <= last or value > MAX_TIME_MS or floorf(value) != value:
			return [-1]
		last = int(value)
		times.append(last)
	return times

# 单舱沿用原有的纪录格式。
static func record_clear(milliseconds: int, path: String = PATH) -> Result:
	return _save_if_faster(milliseconds, path, {"best_ms": milliseconds}, false)

# 写入前重新读取，较慢或同成绩均保留原轮次的全部分段。
static func _save_if_faster(milliseconds: int, path: String, data: Dictionary, sprint_record: bool) -> Result:
	var best := best_time_ms(path, sprint_record)
	if best < 0 or milliseconds <= 0 or milliseconds > MAX_TIME_MS:
		return Result.SAVE_FAILED
	if best > 0 and milliseconds >= best:
		return Result.UNCHANGED
	var status := LocalJson.write_atomic(data, path)
	return Result.IMPROVED if status == OK else Result.SAVE_FAILED
