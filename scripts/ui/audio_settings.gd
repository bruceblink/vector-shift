extends RefCounted
## 读取并保存单独的音效音量偏好，实时作用于 SFX bus。
const PATH := "user://audio_settings.cfg"
const BUS_NAME := "SFX"
const DEFAULT_VOLUME := 0.8
const MINIMUM_VOLUME_DB := -80.0

static var _unsaved_volume := -1.0

# 音量是 0 到 1 之间的线性值；损坏或缺失的偏好使用默认值。
static func load_volume(path: String = PATH) -> float:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return DEFAULT_VOLUME
	var value: Variant = config.get_value("audio", "sfx_volume", null)
	if not (value is int or value is float) or not is_finite(float(value)):
		return DEFAULT_VOLUME
	if float(value) < 0.0 or float(value) > 1.0:
		return DEFAULT_VOLUME
	return float(value)

# 保存失败时保留当前进程使用的音量，直到后续保存成功或游戏退出。
static func effective_volume(path: String = PATH) -> float:
	return _unsaved_volume if _unsaved_volume >= 0.0 else load_volume(path)

# 写入前清空配置对象，保证此文件只保存这一项音量偏好。
static func save_volume(volume: float, path: String = PATH) -> bool:
	if not is_finite(volume):
		return false
	var normalized := clampf(volume, 0.0, 1.0)
	if not apply_volume(normalized):
		return false
	var config := ConfigFile.new()
	config.set_value("audio", "sfx_volume", normalized)
	if config.save(path) != OK:
		_unsaved_volume = normalized
		return false
	_unsaved_volume = -1.0
	return true

# 菜单启动时应用已保存设置，滑块调整时也即时更新。
static func apply_saved_volume(path: String = PATH) -> bool:
	return apply_volume(effective_volume(path))

static func apply_volume(volume: float) -> bool:
	var bus_index := _ensure_sfx_bus()
	var linear := clampf(volume, 0.0, 1.0)
	AudioServer.set_bus_volume_db(bus_index, MINIMUM_VOLUME_DB if linear == 0.0 else linear_to_db(linear))
	AudioServer.set_bus_mute(bus_index, linear == 0.0)
	return true

# 独立启动测试未加载项目总线布局时，补建 SFX 总线并连接到 Master。
static func _ensure_sfx_bus() -> int:
	var bus_index := AudioServer.get_bus_index(BUS_NAME)
	if bus_index >= 0:
		return bus_index
	bus_index = AudioServer.bus_count
	AudioServer.add_bus(bus_index)
	AudioServer.set_bus_name(bus_index, BUS_NAME)
	AudioServer.set_bus_send(bus_index, "Master")
	return bus_index
