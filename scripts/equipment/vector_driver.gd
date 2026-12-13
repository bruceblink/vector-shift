extends Resource
## 矢量驱动器配置。组合四个独立槽位，每槽最多一个模块；默认参数与 P2 一致。
const Module = preload("res://scripts/equipment/vector_module.gd")

enum Upgrade { NONE, IMPULSE, RANGE, CAPACITY }

const BASE_ENERGY := 100.0
const BASE_RANGE := 420.0
const BASE_MASS := 3.0
const BASE_IMPULSE := 420.0
const MIN_REDIRECT_SPEED := 24.0
const BASE_REDIRECT_COST := 0.12

@export var driver_name: String = "Standard Vector Driver"
@export var modules: Array[Module] = []

func is_valid_loadout() -> bool:
	var slots: Dictionary[int, bool] = {}
	var ids: Dictionary[StringName, bool] = {}
	if modules.size() > 4 or driver_name.strip_edges().is_empty():
		return false
	for item in modules:
		if item == null or not item.is_valid_module() or slots.has(item.slot) or ids.has(item.module_id):
			return false
		slots[item.slot] = true
		ids[item.module_id] = true
	return true

func snapshot(upgrade: Upgrade = Upgrade.NONE) -> Dictionary:
	# 原子验证后一次性计算参数。Vector System 持有数值快照而非可变资源引用。
	if not is_valid_loadout():
		return {}
	var stats := {
		"driver_name": driver_name,
		"max_energy": BASE_ENERGY,
		"max_distance": BASE_RANGE,
		"max_mass": BASE_MASS,
		"impulse_strength": BASE_IMPULSE,
		"redirect_cost_scale": BASE_REDIRECT_COST,
		"reaction_refund_ratio": 0.0,
		"reserve_energy": 0.0,
		"reserve_rate": 0.0,
	}
	for item in modules:
		stats.max_energy *= item.capacity_scale
		stats.max_distance *= item.range_scale
		stats.max_mass *= item.mass_scale
		stats.impulse_strength *= item.impulse_scale
		stats.redirect_cost_scale *= item.redirect_cost_scale
		stats.reaction_refund_ratio += item.reaction_refund_ratio
		stats.reserve_energy += item.reserve_energy
		stats.reserve_rate += item.reserve_rate
	# 强化在模块结算后单独应用，每次快照只生效一个强化。
	match upgrade:
		Upgrade.IMPULSE:
			stats.impulse_strength *= 1.25
		Upgrade.RANGE:
			stats.max_distance += 100.0
		Upgrade.CAPACITY:
			stats.max_energy += 40.0
	return stats
