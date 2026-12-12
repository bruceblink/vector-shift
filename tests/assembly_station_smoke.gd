extends "res://tests/loadout_menu_smoke.gd"
## 从装配菜单以真实输入通电、重试、清场，并检查回到实验室时的路线隔离。
func _run() -> void:
	var game := MAIN.instantiate()
	root.add_child(game)
	await _ui_frames(4)
	if not await _choose(game.menu, 1, 2):
		return
	var stats: Dictionary = game.menu.preview_stats.duplicate()
	_click(game.menu.station_button.get_global_rect().get_center())
	await _frames(4)
	var receiving: Node = game.active_room
	if not _check(receiving.get_node("VectorSystem").get_driver_stats() == stats, "收料区应使用菜单所选的重载装配"):
		return
	if not _check(receiving != null and receiving.has_node("MomentumSwitch") and game.return_button == null, "开关离线时不能离开收料区"):
		return
	_click(receiving.get_node("MassA").position)
	await _frames(100)
	if not _check(receiving.get_node("MomentumSwitch").is_activated and game.return_button != null, "配重必须经真实物理接触恢复供电"):
		return
	_click(game.return_button.get_global_rect().get_center())
	await _frames(4)
	var dispatch: Node = game.active_room
	if not _check(dispatch.get_node("CombatRoom").room_total == 2 and game.return_button == null, "装运区守卫阻止提前完成"):
		return
	for i in range(2):
		_click(game.retry_button.get_global_rect().get_center())
		await _frames(4)
	if not _check(not is_instance_valid(dispatch) and game.retry_count == 1 and game.completed_rooms == 1, "重试只重建装运区"):
		return
	if not _check(game.active_room.get_node("VectorSystem").get_driver_stats() == stats, "装运区重试后应保留同一装配"):
		return
	var freight := game.active_room.get_node("MassA") as RigidBody2D
	_click(freight.position)
	await _frames(3)
	_click(freight.position)
	await _frames(90)
	if not _check(game.return_button != null and game.completed_rooms == 2, "装运区必须由碰撞清场"):
		return
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(game.menu != null and game.menu._run_note.text.contains("STATION ONLINE") and game.menu.get_playtest_report().is_empty(), "完成区域应返回装配菜单"):
		return
	if not _check(game.menu.preview_stats == stats and not game.menu.report_button.visible, "装配菜单应保留之前的选择并隐藏实验室报告入口"):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(game.active_room.get_node("CombatRoom").require_training and game.active_room.get_node("CombatRoom").room_total == 4, "实验室仍从四房间教学开始"):
		return
	game.queue_free()
	await _ui_frames()
	print("Assembly station power, dispatch, retry and return passed")
	quit(0)
