extends SceneTree
## 枚举六模块的 36 种合法装配，验证资源独立性与实际房间参数初始化。

const Catalog = preload("res://scripts/equipment/equipment_catalog.gd")
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Module = preload("res://scripts/equipment/vector_module.gd")
const ROOM = preload("res://scenes/laboratory/motion_laboratory.tscn")

func _init() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition

func _run() -> void:
	var expected_ids := [
		[&"drive_amplifier"],
		[&"precision_lens", &"mass_coupler"],
		[&"kinetic_reclaimer"],
		[&"expanded_cell", &"reserve_cell"],
	]
	for slot in range(4):
		var choices := Catalog.options_for(slot)
		if not _check(choices.size() == expected_ids[slot].size(), "槽位目录数量不正确"):
			return
		for i in range(choices.size()):
			if not _check(choices[i].slot == slot and choices[i].module_id == expected_ids[slot][i] and choices[i].is_valid_module() and not Catalog.describe(choices[i]).is_empty(), "目录模块、槽位或说明错误"):
				return
	var count := 0
	for drive in range(2):
		for vector in range(3):
			for reaction in range(2):
				for power in range(3):
					var indices: Array[int] = [drive, vector, reaction, power]
					if not await _verify_combination(indices):
						return
					count += 1
	if not _check(count == 36, "必须完整枚举 36 种装配"):
		return
	var invalid: Array[Array] = [[], [0, 0, 0], [0, 0, 0, 0, 0], [-1, 0, 0, 0], [2, 0, 0, 0], [0, 3, 0, 0], [0, 0, 2, 0], [0, 0, 0, 3]]
	for raw in invalid:
		var selection: Array[int] = []
		selection.assign(raw)
		if not _check(Catalog.build(selection) == null, "非法目录索引必须拒绝"):
			return
	if not _check(_check_independence(), "目录资源与装配结果不得共享可变模块"):
		return
	print("Vector Shift catalog checks passed; 36 loadouts, 144 single and 432 ordered double station upgrades")
	quit(0)

func _verify_combination(indices: Array[int]) -> bool:
	var config := Catalog.build(indices)
	if not _check(config != null and config.is_valid_loadout(), "合法装配被拒绝: " + str(indices)):
		return false
	var stats := config.snapshot()
	# 独立期望值固定为已设计的模块参数，不从被测资源反推。
	var expected := {
		"impulse_strength": [420.0, 525.0][indices[0]],
		"max_distance": [420.0, 504.0, 336.0][indices[1]],
		"max_mass": [3.0, 2.55, 4.2][indices[1]],
		"redirect_cost_scale": [0.12, 0.096, 0.138][indices[1]],
		"reaction_refund_ratio": [0.0, 0.25][indices[2]],
		"max_energy": [100.0, 140.0, 100.0][indices[3]],
		"reserve_energy": [0.0, 0.0, 30.0][indices[3]],
		"reserve_rate": [0.0, 0.0, 10.0][indices[3]],
	}
	for key in expected:
		if not _check(is_equal_approx(float(stats[key]), float(expected[key])), "装配数值错误: %s %s" % [indices, key]):
			return false
	if not _check_upgrades(config, indices, stats):
		return false
	var lab := ROOM.instantiate()
	var vector := lab.get_node("VectorSystem")
	vector.driver_config = config
	root.add_child(lab)
	if not _check(vector.get_driver_stats() == stats and is_equal_approx(vector.control_energy, stats.max_energy) and is_equal_approx(vector.reserve_remaining, stats.reserve_energy), "房间初始化值与装备预览不一致"):
		return false
	root.remove_child(lab)
	lab.queue_free()
	await process_frame
	return true

# 每次都从同一装配计算，核对强化只改变对应参数，且不会累积到下次选择。
func _check_upgrades(config: Driver, indices: Array[int], base: Dictionary) -> bool:
	var impulse := base.duplicate()
	impulse.impulse_strength = [525.0, 656.25][indices[0]]
	var reach := base.duplicate()
	reach.max_distance = [520.0, 604.0, 436.0][indices[1]]
	var capacity := base.duplicate()
	capacity.max_energy = [140.0, 180.0, 140.0][indices[3]]
	var efficiency := base.duplicate()
	efficiency.redirect_cost_scale *= 0.8
	if not (_check(config.snapshot(Driver.Upgrade.IMPULSE) == impulse, "冲击强化错误 " + str(indices))
		and _check(config.snapshot(Driver.Upgrade.RANGE) == reach, "距离强化错误 " + str(indices))
		and _check(config.snapshot(Driver.Upgrade.CAPACITY) == capacity, "容量强化错误 " + str(indices))
		and _check(config.snapshot(Driver.Upgrade.EFFICIENCY) == efficiency, "折轨效率强化错误 " + str(indices))):
		return false
	# 对全部 36 套装配独立计算十二种有序奖励，核对效果仅出现一次且与顺序无关。
	var choices := [Driver.Upgrade.IMPULSE, Driver.Upgrade.RANGE, Driver.Upgrade.CAPACITY, Driver.Upgrade.EFFICIENCY]
	var keys := ["impulse_strength", "max_distance", "max_energy", "redirect_cost_scale"]
	var singles := [impulse, reach, capacity, efficiency]
	for i in range(choices.size()):
		if not _check(config.snapshot(choices[i], choices[i]).is_empty() and config.snapshot(Driver.Upgrade.NONE, choices[i]).is_empty(), "禁止重复或跳过第一项强化"):
			return false
		for j in range(choices.size()):
			if i == j:
				continue
			var expected := base.duplicate()
			expected[keys[i]] = singles[i][keys[i]]
			expected[keys[j]] = singles[j][keys[j]]
			if not _check(config.snapshot(choices[i], choices[j]) == expected, "双强化数值错误 %s %s %s" % [indices, choices[i], choices[j]]):
				return false
	return _check(config.snapshot() == base, "强化污染原装配 " + str(indices))

func _check_independence() -> bool:
	var first := Catalog.build([1, 2, 1, 2])
	var second := Catalog.build([1, 2, 1, 2])
	var original := second.snapshot()
	first.modules[0].impulse_scale = 0.5
	var vector_options := Catalog.options_for(Module.Slot.VECTOR)
	vector_options[1].mass_scale = 0.5
	return second.snapshot() == original and Catalog.build([1, 2, 1, 2]).snapshot() == original
