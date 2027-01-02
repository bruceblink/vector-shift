extends "res://tests/loadout_menu_smoke.gd"
## 验证跨轮次解锁、全部组合边界、界面提示及入口二次校验。
const Unlocks = preload("res://scripts/equipment/station_unlocks.gd")
var _progress_path := "user://station-unlocks-test-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"

func _run() -> void:
	if not _check_matrix():
		return
	var game := MAIN.instantiate()
	game.station_progress_path = _progress_path
	root.add_child(game)
	await _ui_frames(4)
	if not _check(not game.menu.station_button.disabled and game.menu._station_progress_label.text.contains("Precision Lens"), "首次装配应允许基础模块并显示下次解锁"):
		return
	if not await _check_unlock_dialog(game.menu, 3):
		return
	if not await _choose(game.menu, 1, 1):
		return
	if not _check(game.menu.station_button.disabled and not game.menu.start_button.disabled and game.menu._instruction_note.text.contains("requires 1 clears") and game.menu.slot_selectors[1].tooltip_text.contains("Station unlock: 1"), "锁定精密透镜不得阻止实验室入口"):
		return
	# 同时选择三个锁定模块时，按钮必须完全位于逻辑视口中。
	if not await _choose(game.menu, 2, 1):
		return
	if not await _choose(game.menu, 3, 2):
		return
	var locked: Array[int] = [0, 1, 1, 2]
	await _ui_frames(4)
	if not _check(game.menu._instruction_note.text.contains("requires 3 clears") and _menu_fits(game.menu), "多模块锁定不得挤出实验室入口"):
		return
	var initial_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	game.menu.set_station_progress(ProgressStore.load_record(_progress_path))
	await _ui_frames(4)
	if not _check(game.menu._instruction_note.text.contains("通关 3 次") and _menu_fits(game.menu), "中文锁定提示和入口必须完整显示"):
		return
	if not await _check_unlock_dialog(game.menu, 3):
		return
	TranslationServer.set_locale(initial_locale)
	game.menu.set_station_progress(ProgressStore.load_record(_progress_path))
	await _ui_frames(4)
	# 信号即使被直接发出也必须由主场景拒绝。
	game.menu.station_requested.emit(Catalog.build(locked), locked)
	await _ui_frames(4)
	if not _check(game.active_room == null and game.menu != null and game.menu.station_button.disabled, "主场景不能绕过解锁"):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(_room_matches(game, 0, Catalog.build(locked).snapshot()), "实验室必须允许未解锁模块"):
		return
	for i in range(2):
		_click(game.abort_button.get_global_rect().get_center())
		await _ui_frames(4)
	if not _check(game.menu != null and game.menu.station_button.disabled and not FileAccess.file_exists(_progress_path), "实验室放弃不得授予解锁"):
		return
	game.queue_free()
	await _ui_frames(4)
	# 使用已校验的存档夹具检查重新启动及过期菜单状态。
	if not _check(ProgressStore.record_completion(12000, 0, "freight", _progress_path).ok, "一轮通关测试数据应保存"):
		return
	var restarted := MAIN.instantiate()
	restarted.station_progress_path = _progress_path
	root.add_child(restarted)
	await _ui_frames(4)
	if not await _choose(restarted.menu, 1, 1):
		return
	if not _check(not restarted.menu.station_button.disabled and restarted.menu._station_progress_label.text.contains("Kinetic Reclaimer"), "重新启动应按已保存通关解锁精密透镜"):
		return
	if not await _check_unlock_dialog(restarted.menu, 4, 1):
		return
	var previous_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	restarted.menu.set_station_progress(ProgressStore.load_record(_progress_path))
	if not _check(restarted.menu._station_progress_label.text.contains("下次解锁"), "解锁进度应有中文提示"):
		return
	TranslationServer.set_locale(previous_locale)
	restarted.menu.set_station_progress(ProgressStore.load_record(_progress_path))
	# 历史版本只有总通关数，面板应明确显示未记录路线的次数。
	var legacy_file := FileAccess.open(_progress_path, FileAccess.WRITE)
	legacy_file.store_string(JSON.stringify({"schema": 1, "completed_runs": 1, "best_simulation_ms": 12000, "last_simulation_ms": 12000, "last_retries": 0}))
	legacy_file.close()
	restarted.menu.set_station_progress(ProgressStore.load_record(_progress_path))
	if not await _check_unlock_dialog(restarted.menu, 4, 0, 1):
		return
	# 模拟进入前记录被破坏；不能信任菜单缓存，也不能覆盖该文件。
	var file := FileAccess.open(_progress_path, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	_click(restarted.menu.station_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(restarted.active_room == null and restarted.menu != null and restarted.menu.station_button.disabled and not restarted.menu.start_button.disabled and FileAccess.get_file_as_string(_progress_path) == "{broken", "入口复核失败应拒绝进入、恢复菜单并保护损坏文件"):
		return
	if not await _check_unlock_dialog(restarted.menu, 3):
		return
	restarted.menu.reset_button.pressed.emit()
	if not _check(not restarted.menu.station_button.disabled, "损坏记录仍可使用基础模块"):
		return
	restarted.queue_free()
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_progress_path))
	print("Station unlock matrix 8/12/24/36, persisted milestones, stale UI and lab isolation passed")
	quit(0)

func _check_matrix() -> bool:
	var expected := [8, 12, 24, 36]
	for clears in range(expected.size()):
		var progress := {"ok": true, "record": {"completed_runs": clears}}
		var allowed := 0
		for drive in range(2):
			for vector in range(3):
				for reaction in range(2):
					for power in range(3):
						var selection: Array[int] = [drive, vector, reaction, power]
						if not _check(Catalog.build(selection) != null, "实验室目录始终保持全部 36 种合法装配"):
							return false
						if Unlocks.allows(selection, progress):
							allowed += 1
		if not _check(allowed == expected[clears], "解锁里程碑组合数量错误"):
			return false
	var invalid: Array[int] = [0, 99, 0, 0]
	var restricted: Array[int] = [0, 1, 1, 2]
	return _check(not Unlocks.allows(invalid, {"ok": true, "record": {"completed_runs": 99}}) and not Unlocks.allows(restricted, {"ok": false}) and Unlocks.required_clears(&"unknown") < 0, "无效选择、损坏记录和未知模块应拒绝")


# 同时验证菜单内两个入口、进度、解锁说明和四个下拉控件均未越界。
func _menu_fits(menu: Control) -> bool:
	var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	for control in [menu.start_button, menu.station_button, menu._station_progress_label, menu.unlocks_button, menu._instruction_note, menu.reset_button] + menu.slot_selectors + menu.slot_descriptions:
		if not bounds.encloses(control.get_global_rect()):
			return false
	return true

# 通过实际菜单按钮打开只读成长面板，检查翻译、属性、权限和文件保持不变。
func _check_unlock_dialog(menu: Control, available: int, recorded_routes: int = 0, legacy_clears: int = 0) -> bool:
	var existed := FileAccess.file_exists(_progress_path)
	var before := FileAccess.get_file_as_string(_progress_path) if existed else ""
	_click(menu.unlocks_button.get_global_rect().get_center())
	await _ui_frames(4)
	var dialog = menu._unlocks_dialog
	var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	if not _check(dialog.visible and bounds.encloses(Rect2(Vector2(dialog.position), Vector2(dialog.size))) and _menu_fits(menu), "成长面板和装配入口必须在视口内"):
		return false
	var body: String = dialog.dialog_text
	if not _check(body.count(tr("Available in station")) == available and not body.contains(tr("Just unlocked: %s").get_slice("%", 0)), "面板准确显示已解锁模块，首次启动和重启不显示本轮解锁"):
		return false
	for module in Catalog.MODULES:
		if not _check(body.contains(tr(module.display_name)) and body.contains(Catalog.describe(module)), "面板显示目录中的全部模块与实际属性"):
			return false
	var switch_point: Vector2 = dialog._switch_button.get_global_rect().get_center()
	if dialog.is_embedded():
		_click(Vector2(dialog.position) + switch_point)
	else:
		dialog._switch_button.pressed.emit()
	await _ui_frames(4)
	var route_text: String = dialog.dialog_text
	if menu._station_progress.ok:
		var route_count := ProgressStore.ROUTE_IDS.size()
		if not _check(route_text.contains(tr("Routes completed: %d / %d") % [recorded_routes, route_count]) and route_text.count(tr("No recorded clear")) == route_count - recorded_routes and route_text.contains(tr("Earlier clears without route records: %d") % legacy_clears) == (legacy_clears > 0), "路线面板必须区分实际记录和未知历史路线"):
			return false
		if recorded_routes == 1 and not _check(route_text.contains(tr("Recorded clears %d  |  Best %.1f s") % [1, 12.0]), "已知货运路线应显示准确次数和最佳用时"):
			return false
	elif not _check(route_text == tr("Station record unavailable or not saved."), "无效记录不能展示虚构路线数据"):
		return false
	if not _check(bounds.encloses(Rect2(Vector2(dialog.position), Vector2(dialog.size))), "路线面板必须位于视口内"):
		return false
	# 测试切回模块视图，两个视图应共享同一打开窗口。
	switch_point = dialog._switch_button.get_global_rect().get_center()
	if dialog.is_embedded():
		_click(Vector2(dialog.position) + switch_point)
	else:
		dialog._switch_button.pressed.emit()
	await _ui_frames(4)
	if not _check(dialog.dialog_text == body, "切换回来后模块状态应保持一致"):
		return false
	var point: Vector2 = dialog.get_ok_button().get_global_rect().get_center()
	if dialog.is_embedded():
		_click(Vector2(dialog.position) + point)
	else:
		dialog.get_ok_button().pressed.emit()
	await _ui_frames(4)
	return _check(not dialog.visible and FileAccess.file_exists(_progress_path) == existed and (not existed or FileAccess.get_file_as_string(_progress_path) == before), "关闭成长面板且不修改通关记录")
