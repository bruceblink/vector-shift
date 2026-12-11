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

func is_valid_module() -> bool:
	if module_id == &"" or display_name.strip_edges().is_empty():
		return false
	if slot < Slot.DRIVE or slot > Slot.POWER:
		return false
	for factor in [impulse_scale, range_scale, mass_scale, redirect_cost_scale, capacity_scale]:
		if not is_finite(factor) or factor < 0.5 or factor > 1.5:
			return false
	# 第一阶段只允许已明确归属的参数变化，禁止跨槽隐式叠加。
	match slot:
		Slot.DRIVE:
			return range_scale == 1.0 and mass_scale == 1.0 and redirect_cost_scale == 1.0 and capacity_scale == 1.0
		Slot.VECTOR:
			return impulse_scale == 1.0 and capacity_scale == 1.0
		Slot.REACTION:
			# 反应槽留待碰撞与能量循环设计验收；暂不允许安装空效果模块。
			return false
		Slot.POWER:
			return impulse_scale == 1.0 and range_scale == 1.0 and mass_scale == 1.0 and redirect_cost_scale == 1.0
	return false
