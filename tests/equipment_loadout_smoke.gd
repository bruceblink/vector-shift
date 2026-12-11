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
	if not _check(stats.reaction_refund_ratio == 0.0 and stats.reserve_energy == 0.0 and stats.reserve_rate == 0.0, "默认驱动器不应自动恢复能量"):
		return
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
	if not _check(invalid.snapshot().is_empty(), "空效果反应模块不得伪装为有效模块"):
		return
	invalid.modules.assign([null])
	if not _check(invalid.snapshot().is_empty(), "空模块引用必须拒绝"):
		return
	if not _check_recovery_config():
		return
	print("Vector Shift P3 equipment loadout checks passed")
	quit(0)

func _check_recovery_config() -> bool:
	var combo := load("res://resources/equipment/recovery_combo.tres") as Driver
	if not _check(combo != null and combo.is_valid_loadout() and combo.modules.size() == 4, "四槽恢复组合必须有效"):
		return false
	var stats := combo.snapshot()
	if not _check(stats.max_energy == 100.0 and is_equal_approx(stats.impulse_strength, 525.0) and is_equal_approx(stats.reaction_refund_ratio, 0.25) and stats.reserve_energy == 30.0 and stats.reserve_rate == 10.0, "恢复组合参数错误"):
		return false
	var reordered := Driver.new()
	reordered.driver_name = combo.driver_name
	reordered.modules.assign(combo.modules)
	reordered.modules.reverse()
	if not _check(reordered.snapshot() == stats, "四槽组合顺序不得影响参数"):
		return false
	var reaction := combo.modules[2].duplicate() as Module
	var power := combo.modules[3].duplicate() as Module
	var drive := combo.modules[0].duplicate() as Module
	for invalid_ratio in [-0.1, 0.0, 0.51, INF, NAN]:
		reaction.reaction_refund_ratio = invalid_ratio
		if not _check(not reaction.is_valid_module(), "非法或空反应比例必须拒绝"):
			return false
	reaction.reaction_refund_ratio = 0.25
	reaction.capacity_scale = 1.2
	if not _check(not reaction.is_valid_module(), "反应槽不得修改供能容量"):
		return false
	drive.reaction_refund_ratio = 0.25
	if not _check(not drive.is_valid_module(), "驱动槽不得修改反应比例"):
		return false
	drive.reaction_refund_ratio = 0.0
	drive.reserve_energy = 30.0
	drive.reserve_rate = 10.0
	if not _check(not drive.is_valid_module(), "驱动槽不得提供储备"):
		return false
	for invalid_energy in [-1.0, 61.0, INF, NAN]:
		power.reserve_energy = invalid_energy
		if not _check(not power.is_valid_module(), "非法储备量必须拒绝"):
			return false
	power.reserve_energy = 30.0
	for invalid_rate in [-1.0, 0.0, 21.0, INF, NAN]:
		power.reserve_rate = invalid_rate
		if not _check(not power.is_valid_module(), "非法储备速率必须拒绝"):
			return false
	power.reserve_rate = 10.0
	power.reserve_energy = 0.0
	if not _check(not power.is_valid_module(), "未配置储备时不得单独配置恢复速率"):
		return false
	power.reserve_energy = 30.0
	var expanded := load("res://resources/equipment/modules/expanded_cell.tres") as Module
	var invalid := Driver.new()
	invalid.modules.assign([power, expanded])
	return _check(invalid.snapshot().is_empty(), "两个供能模块不能同时装备")
