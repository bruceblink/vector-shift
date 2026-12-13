extends "res://tests/loadout_menu_smoke.gd"
## 用正常输入检查工段间强化、重试、放弃、完成和实验室隔离。
const Driver = preload("res://scripts/equipment/vector_driver.gd")

func _run() -> void:
	var game := MAIN.instantiate()
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	# 增幅器、重载耦合器和扩容电芯都改变基准值，可检测模块和强化的结算顺序。
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base: Dictionary = game.menu.preview_stats.duplicate()
	if not await _open_upgrade_menu(game, base):
		return
	if not await _abandon_upgrade_menu(game, selection):
		return
	for choice in [Driver.Upgrade.IMPULSE, Driver.Upgrade.RANGE, Driver.Upgrade.CAPACITY]:
		if not await _open_upgrade_menu(game, base):
			return
		if not await _check_dispatch(game, choice, base):
			return
		if choice == Driver.Upgrade.RANGE:
			if not await _abandon_dispatch(game, selection):
				return
		elif not await _finish_dispatch(game, base):
			return
	if not _check(completion_count == 2, "只有两轮通关应发出完成信号"):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(_room_matches(game, 0, base) and game.active_room.get_node("CombatRoom").require_training, "实验室应以原装配进入四房间教学"):
		return
	game.queue_free()
	await _ui_frames()
	print("Assembly station upgrades, retry, abandon, completion and lab isolation passed")
	quit(0)

# 每轮从装配菜单恢复供电，核对前一轮强化已清除且开关无法绕过。
func _open_upgrade_menu(game: Node, base: Dictionary) -> bool:
	_click(game.menu.station_button.get_global_rect().get_center())
	await _frames(4)
	var receiving: Node = game.active_room
	if not _check(_room_matches_station(game, 0, base), "收料区必须使用未强化的原装配"):
		return false
	_click(receiving.get_node("MassA").position)
	await _frames(100)
	if not _check(receiving.get_node("MomentumSwitch").is_activated and game.return_button != null, "配重必须经真实物理接触恢复供电"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(not is_instance_valid(receiving) and game.active_room == null and game.upgrade_menu != null, "强化选择期间应释放收料区"):
		return false
	return _check(game.upgrade_menu.buttons.size() == 3 and game.completed_rooms == 1, "通电后应提供三个强化选项")

# 装配站有两个工段，每次进入和重试都应从当前容量满能量开始。
func _room_matches_station(game: Node, index: int, expected: Dictionary) -> bool:
	if not is_instance_valid(game.active_room) or game.room_index != index or game.return_button != null:
		return false
	var vector: Node = game.active_room.get_node("VectorSystem")
	return game.active_room.get_node("CombatRoom").room_total == 2 and vector.get_driver_stats() == expected and is_equal_approx(vector.control_energy, expected.max_energy)

# 选择时不计入物理耗时，连续两次点击才放弃本轮。
func _abandon_upgrade_menu(game: Node, selection: Array[int]) -> bool:
	var upgrade_menu: Node = game.upgrade_menu
	var elapsed: float = game.elapsed_trial_seconds()
	await _frames(90)
	if not _check(is_equal_approx(game.elapsed_trial_seconds(), elapsed), "等待强化选择时应暂停计时"):
		return false
	_click(upgrade_menu.abandon_button.get_global_rect().get_center())
	await _ui_frames()
	if not _check(game.upgrade_menu == upgrade_menu and game.menu == null, "第一次点击放弃应等待确认"):
		return false
	_click(upgrade_menu.abandon_button.get_global_rect().get_center())
	await _ui_frames(4)
	return _check(game.upgrade_menu == null and game.menu != null and game.menu.selected_indices() == selection and game.completed_rooms == 0, "放弃应清除进度并保留装配")

# 用所选模块对应的已知数值检查每种强化，重试后仍只应用一次。
func _check_dispatch(game: Node, choice: Driver.Upgrade, base: Dictionary) -> bool:
	var expected := base.duplicate()
	match choice:
		Driver.Upgrade.IMPULSE:
			expected.impulse_strength = 656.25
		Driver.Upgrade.RANGE:
			expected.max_distance = 436.0
		Driver.Upgrade.CAPACITY:
			expected.max_energy = 180.0
	var button: Button = game.upgrade_menu.buttons[choice]
	_click(button.get_global_rect().get_center())
	await _frames(4)
	if not _check(game.upgrade_menu == null and _room_matches_station(game, 1, expected), "装运区只能应用所选强化"):
		return false
	var dispatch: Node = game.active_room
	for i in range(2):
		_click(game.retry_button.get_global_rect().get_center())
		await _frames(4)
	if not _check(not is_instance_valid(dispatch) and game.retry_count == 1 and game.completed_rooms == 1, "重试只重建装运区"):
		return false
	return _check(_room_matches_station(game, 1, expected), "重试应保留强化且不得叠加")

# 从强化后的装运区放弃，下一轮重新检查收料区参数。
func _abandon_dispatch(game: Node, selection: Array[int]) -> bool:
	for i in range(2):
		_click(game.abort_button.get_global_rect().get_center())
		await _ui_frames(4)
	if not _check(game.active_room == null and game.menu != null and game.menu.selected_indices() == selection, "放弃应回到原装配"):
		return false
	return _check(game.completed_rooms == 0 and game.retry_count == 0, "放弃应清除工段进度和重试次数")

# 通过货物碰撞清场，确认装配站不会生成实验室报告。
func _finish_dispatch(game: Node, base: Dictionary) -> bool:
	var freight := game.active_room.get_node("MassA") as RigidBody2D
	_click(freight.position)
	await _frames(3)
	_click(freight.position)
	await _frames(90)
	if not _check(game.return_button != null and game.completed_rooms == 2, "装运区必须由碰撞清场"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(game.menu != null and game.menu._run_note.text.contains("STATION ONLINE"), "通关后应返回装配菜单"):
		return false
	return _check(game.menu.preview_stats == base and game.menu.get_playtest_report().is_empty() and not game.menu.report_button.visible, "通关应恢复原装配并隐藏实验室报告")
