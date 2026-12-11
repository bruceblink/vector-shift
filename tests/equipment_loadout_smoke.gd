extends SceneTree
## P3：验证资源装配、槽位限制、参数快照和非法组合拒绝。

const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Module = preload("res://scripts/equipment/vector_module.gd")

func _init() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition

func _run() -> void:
	var standard := load("res://resources/equipment/standard_driver.tres") as Driver
	var combo := load("res://resources/equipment/laboratory_combo.tres") as Driver
	if not _check(standard != null and combo != null and standard.is_valid_loadout() and combo.is_valid_loadout(), "两种驱动器资源必须能正确加载"):
		return
	var stats := standard.snapshot()
	if not _check(stats.max_energy == 100.0 and stats.max_distance == 420.0 and stats.max_mass == 3.0 and stats.impulse_strength == 420.0 and stats.redirect_cost_scale == 0.12, "默认配置必须保留 P2 基准"):
		return
	stats = combo.snapshot()
	if not _check(combo.modules.size() == 3 and is_equal_approx(stats.max_energy, 140.0) and is_equal_approx(stats.max_distance, 504.0) and is_equal_approx(stats.max_mass, 2.55) and is_equal_approx(stats.impulse_strength, 525.0) and is_equal_approx(stats.redirect_cost_scale, 0.096), "三模块组合参数错误"):
		return
	var reordered := Driver.new()
	reordered.driver_name = combo.driver_name
	reordered.modules.assign(combo.modules)
	reordered.modules.reverse()
	if not _check(reordered.snapshot() == stats, "不同槽位的安装顺序不得改变结果"):
		return
	var invalid := Driver.new()
	var a := combo.modules[0].duplicate() as Module
	var b := combo.modules[1].duplicate() as Module
	invalid.modules.assign([a, a])
	if not _check(invalid.snapshot().is_empty(), "重复装备必须拒绝"):
		return
	var duplicate_slot := a.duplicate() as Module
	duplicate_slot.module_id = &"other_drive"
	invalid.modules.assign([a, duplicate_slot])
	if not _check(invalid.snapshot().is_empty(), "同槽不同 ID 必须拒绝"):
		return
	b.module_id = a.module_id
	invalid.modules.assign([a, b])
	if not _check(invalid.snapshot().is_empty(), "跨槽重复 ID 必须拒绝"):
		return
	invalid.modules.assign([a])
	a.impulse_scale = 0.0
	if not _check(invalid.snapshot().is_empty(), "零倍率必须拒绝"):
		return
	a.impulse_scale = INF
	if not _check(invalid.snapshot().is_empty(), "无穷倍率必须拒绝"):
		return
	a.impulse_scale = NAN
	if not _check(invalid.snapshot().is_empty(), "NaN 倍率必须拒绝"):
		return
	a.impulse_scale = 1.6
	if not _check(invalid.snapshot().is_empty(), "超界倍率必须拒绝"):
		return
	a.impulse_scale = 1.25
	a.capacity_scale = 1.2
	if not _check(invalid.snapshot().is_empty(), "驱动模块不得修改供能槽参数"):
		return
	a.capacity_scale = 1.0
	a.slot = Module.Slot.REACTION
	a.impulse_scale = 1.0
	if not _check(invalid.snapshot().is_empty(), "未实现反应槽不得伪装为有效模块"):
		return
	invalid.modules.assign([null])
	if not _check(invalid.snapshot().is_empty(), "空模块引用必须拒绝"):
		return
	print("Vector Shift P3 equipment loadout checks passed")
	quit(0)
