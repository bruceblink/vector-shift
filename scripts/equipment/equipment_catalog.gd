extends RefCounted
## 原型装备目录。固定槽位与选择顺序；每次装配返回独立资源。
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Module = preload("res://scripts/equipment/vector_module.gd")
const MODULES = [
	preload("res://resources/equipment/modules/drive_amplifier.tres"),
	preload("res://resources/equipment/modules/precision_lens.tres"),
	preload("res://resources/equipment/modules/mass_coupler.tres"),
	preload("res://resources/equipment/modules/kinetic_reclaimer.tres"),
	preload("res://resources/equipment/modules/expanded_cell.tres"),
	preload("res://resources/equipment/modules/reserve_cell.tres"),
]
const SLOT_NAMES = ["DRIVE", "VECTOR", "REACTION", "POWER"]

static func options_for(slot: int) -> Array[Module]:
	var options: Array[Module] = []
	for module in MODULES:
		if module.slot == slot:
			options.append(module.duplicate() as Module)
	return options

static func build(indices: Array[int]) -> Driver:
	# 索引 0 表示空槽；拒绝未知槽或索引，不回退到默认装备。
	if indices.size() != SLOT_NAMES.size():
		return null
	var driver := Driver.new()
	for slot in range(SLOT_NAMES.size()):
		var options := options_for(slot)
		var selected := indices[slot]
		if selected < 0 or selected > options.size():
			return null
		if selected > 0:
			driver.modules.append(options[selected - 1])
	if not driver.is_valid_loadout():
		return null
	if not driver.modules.is_empty():
		driver.driver_name = "Field Loadout"
	return driver

static func describe(module: Module) -> String:
	# 由实际 Resource 字段生成说明，防止目录文案与装备参数脱节。
	var effects: PackedStringArray = []
	match module.slot:
		Module.Slot.DRIVE:
			effects.append(TranslationServer.translate("Impulse x%.2f") % module.impulse_scale)
		Module.Slot.VECTOR:
			effects.append(TranslationServer.translate("Range x%.2f  |  Mass x%.2f  |  Redirect cost x%.2f") % [module.range_scale, module.mass_scale, module.redirect_cost_scale])
		Module.Slot.REACTION:
			effects.append(TranslationServer.translate("%d%% refund on first eligible impact") % roundi(module.reaction_refund_ratio * 100.0))
		Module.Slot.POWER:
			effects.append(TranslationServer.translate("Capacity x%.2f") % module.capacity_scale)
			if module.reserve_energy > 0.0:
				effects.append(TranslationServer.translate("%.0f reserve, %.0f/sec") % [module.reserve_energy, module.reserve_rate])
	return "  |  ".join(effects)
