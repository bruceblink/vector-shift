extends RefCounted
## 装配站跨轮次解锁规则。仅由有效通关记录派生，不修改装备属性或实验室目录。
const Catalog = preload("res://scripts/equipment/equipment_catalog.gd")
# 使用稳定模块标识，不把选择索引或界面翻译作为持久化身份。
const REQUIRED_CLEARS := {
	&"drive_amplifier": 0,
	&"mass_coupler": 0,
	&"expanded_cell": 0,
	&"precision_lens": 1,
	&"kinetic_reclaimer": 2,
	&"reserve_cell": 3,
}

static func completed_runs(progress: Dictionary) -> int:
	# 只接受 StationProgress 返回的已校验结果，失败时仅保留基础模块。
	if not progress.get("ok", false):
		return 0
	return int(progress.record.completed_runs)

static func required_clears(module_id: StringName) -> int:
	return REQUIRED_CLEARS.get(module_id, -1)

static func required_for_selection(indices: Array[int]) -> int:
	var driver := Catalog.build(indices)
	if driver == null:
		return -1
	var required := 0
	for module in driver.modules:
		var threshold := required_clears(module.module_id)
		if threshold < 0:
			return -1
		required = maxi(required, threshold)
	return required

static func allows(indices: Array[int], progress: Dictionary) -> bool:
	var required := required_for_selection(indices)
	return required >= 0 and completed_runs(progress) >= required

# 根据目录中的真实模块名称返回下一里程碑，未知模块默认不可进入装配站。
static func next_unlock(progress: Dictionary) -> Dictionary:
	var clears := completed_runs(progress)
	var next := {}
	for module in Catalog.MODULES:
		var threshold := required_clears(module.module_id)
		if threshold > clears and (next.is_empty() or threshold < int(next.required)):
			next = {"name": module.display_name, "required": threshold}
	return next
