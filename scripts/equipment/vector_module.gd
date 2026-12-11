extends Resource
## 单个装备模块。只保存配置，不保存运行中的能量或对象引用。
enum Slot { DRIVE, VECTOR, REACTION, POWER }

@export var module_id: StringName = &""
@export var display_name: String = ""
@export var slot: Slot = Slot.DRIVE
@export var impulse_scale: float = 1.0
@export var range_scale: float = 1.0
@export var mass_scale: float = 1.0
@export var redirect_cost_scale: float = 1.0
@export var capacity_scale: float = 1.0
@export var reaction_refund_ratio: float = 0.0
@export var reserve_energy: float = 0.0
@export var reserve_rate: float = 0.0

func is_valid_module() -> bool:
	if module_id == &"" or display_name.strip_edges().is_empty():
		return false
	if slot < Slot.DRIVE or slot > Slot.POWER:
		return false
	for factor in [impulse_scale, range_scale, mass_scale, redirect_cost_scale, capacity_scale]:
		if not is_finite(factor) or factor < 0.5 or factor > 1.5:
			return false
	if not is_finite(reaction_refund_ratio) or reaction_refund_ratio < 0.0 or reaction_refund_ratio > 0.5:
		return false
	if not is_finite(reserve_energy) or reserve_energy < 0.0 or reserve_energy > 60.0:
		return false
	if not is_finite(reserve_rate) or reserve_rate < 0.0 or reserve_rate > 20.0:
		return false
	# 储备与恢复速率必须同时启用，其他槽位不能提供能量恢复。
	if (reserve_energy > 0.0) != (reserve_rate > 0.0):
		return false
	if slot != Slot.REACTION and reaction_refund_ratio != 0.0:
		return false
	if slot != Slot.POWER and (reserve_energy != 0.0 or reserve_rate != 0.0):
		return false
	match slot:
		Slot.DRIVE:
			return range_scale == 1.0 and mass_scale == 1.0 and redirect_cost_scale == 1.0 and capacity_scale == 1.0
		Slot.VECTOR:
			return impulse_scale == 1.0 and capacity_scale == 1.0
		Slot.REACTION:
			return impulse_scale == 1.0 and range_scale == 1.0 and mass_scale == 1.0 and redirect_cost_scale == 1.0 and capacity_scale == 1.0 and reaction_refund_ratio > 0.0
		Slot.POWER:
			return impulse_scale == 1.0 and range_scale == 1.0 and mass_scale == 1.0 and redirect_cost_scale == 1.0
	return false
