extends "res://tests/station_suspension_smoke.gd"
## 双路供电舱经物理输入通关。第二奖励暂存后重建游戏，再完成首领和记录。
const CrossfeedReport = preload("res://scripts/core/playtest_report.gd")
const CrossfeedAudio = preload("res://scripts/audio/audio_release.gd")

func _run() -> void:
	var rendered := DisplayServer.get_name() != "headless"
	if not rendered and (not await _check_wrong_cargo() or not await _check_crossfeed_matrix()):
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_directory))
	var game := _create_game()
	game.station_seed_override = 0
	await _ui_frames(4)
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base := Catalog.build(selection).snapshot()
	if not await _open_upgrade_menu(game, base) or not await _select_crossfeed(game.upgrade_menu):
		return
	var first := Driver.Upgrade.IMPULSE
	_click(game.upgrade_menu.buttons[first].get_global_rect().get_center())
	await _frames(4)
	if not await _check_retry(game):
		return
	var room: Node = game.active_room
	var expected: Dictionary = room.get_node("VectorSystem").get_driver_stats()
	if not await _clear_crossfeed(room, true) or not _check(game.return_button != null and game.completed_rooms == 2, "两个开关和清场完成后才能离场"):
		return
	var crossfeed_audio := _room_audio_refs(room)
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not await _check_audio_release(crossfeed_audio):
		return
	game = await _suspend_and_continue(game, 2, 0, selection)
	if game == null or not _check(game._dispatch_route == Station.DispatchRoute.CROSSFEED and game._upgrade == first and game.retry_count == 1, "暂存恢复应保留路线、首项强化与重试次数"):
		return
	if not await _choose_second_reward(game, first, Driver.Upgrade.CAPACITY, expected) or not await _defeat_warden(game):
		return
	var audio_refs := _room_audio_refs(game.active_room)
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not await _check_audio_release(audio_refs) or not _check_crossfeed_report(game):
		return
	game.queue_free()
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_progress_file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_directory))
	print("CROSSFEED dual switch, retry, resume, boss and report passed")
	quit(0)

func _select_crossfeed(menu: Control) -> bool:
	var tabs: TabBar = menu.route_selector
	var original_locale := TranslationServer.get_locale()
	for locale in ["en", "zh_CN"]:
		TranslationServer.set_locale(locale)
		await _ui_frames()
		var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		if not _check(tabs.tab_count == 5 and bounds.encloses(tabs.get_global_rect()) and tabs.get_tab_rect(4).end.x <= tabs.size.x, "中英文的五条路线均应显示在可点击区域内"):
			return false
		var title := "双路供电舱" if locale == "zh_CN" else "Crossfeed bay"
		if not _check(menu.tr(tabs.get_tab_title(4)) == title, "双路供电舱名称应支持中英文"):
			return false
	TranslationServer.set_locale(original_locale)
	tabs.grab_focus()
	for _step in range(4):
		_key(KEY_RIGHT)
		await _ui_frames()
	return _check(menu.selected_dispatch_route() == Station.DispatchRoute.CROSSFEED and menu.route_thumbnail.texture == Station.dispatch_wall_texture(Station.DispatchRoute.CROSSFEED) and menu.route_instruction.text == Station.dispatch_instruction(Station.DispatchRoute.CROSSFEED, Station.FreightEncounter.STANDARD), "可通过键盘选中双路供电舱并预览房间与操作提示")

# B 路单独通电并击败守卫仍不能离场。重试应重建两个开关与守卫。
func _check_retry(game: Node) -> bool:
	var room: Node = game.active_room
	var floor_switch: Area2D = room.get_node("GroundMomentumSwitch")
	var objective: Node = room.get_node("CombatRoom")
	var refs := _room_audio_refs(room)
	_click(room.get_node("MassB").position)
	await _frames(85)
	if not _check(floor_switch.is_activated and objective.active_enemy_count == 0 and not objective.switch_activated and not objective.room_is_cleared and game.return_button == null, "只有地面开关接通且击败守卫时仍不能离场"):
		return false
	_click(game.retry_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(game.active_room == room and game.retry_count == 0, "首次点击只请求重试确认"):
		return false
	_click(game.retry_button.get_global_rect().get_center())
	await _frames(4)
	if not await _check_audio_release(refs):
		return false
	var fresh: Node = game.active_room
	var state: Node = fresh.get_node("CombatRoom")
	return _check(not is_instance_valid(room) and game.retry_count == 1 and state.room_name == Station.CROSSFEED_BAY and state.active_enemy_count == 1 and not fresh.get_node("MomentumSwitch").is_activated and not fresh.get_node("GroundMomentumSwitch").is_activated, "重试清除两路状态并恢复守卫")

# 经过开关的刚体必须是对应配重。负向场景仅交换初始位置，仍由真实冲量与折轨驱动。
func _check_wrong_cargo() -> bool:
	var room := Route.create(1, Driver.new(), true, Station.DispatchRoute.CROSSFEED)
	var a: RigidBody2D = room.get_node("MassA")
	var b: RigidBody2D = room.get_node("MassB")
	var start := a.position
	a.position = b.position
	b.position = start
	var high: Area2D = room.get_node("MomentumSwitch")
	var ground: Area2D = room.get_node("GroundMomentumSwitch")
	var entered: Array[RigidBody2D] = []
	high.body_entered.connect(func(body): entered.append(body))
	ground.body_entered.connect(func(body): entered.append(body))
	root.add_child(room)
	await _frames(4)
	_click(a.position)
	if not await _redirect_to_high(room, b):
		return false
	await _frames(85)
	if not _check(a in entered and b in entered and not high.is_activated and not ground.is_activated and not room.get_node("CombatRoom").room_is_cleared, "两个错误配重均实际进入感应区，但开关保持断电"):
		return false
	room.queue_free()
	await _ui_frames()
	room = Route.create(1, Driver.new(), true, Station.DispatchRoute.CROSSFEED)
	root.add_child(room)
	await _frames(4)
	var cargo: RigidBody2D = room.get_node("MassA")
	_click(cargo.position)
	await _frames(30)
	if not _check(cargo.position.x < 256.0 and not room.get_node("MomentumSwitch").is_activated, "A 路配重水平通过高处开关下方时不能接通"):
		return false
	room.queue_free()
	await _ui_frames()
	return true

func _check_crossfeed_matrix() -> bool:
	var count := 0
	for drive in range(2):
		for vector_slot in range(3):
			for reaction in range(2):
				for power in range(3):
					var indices: Array[int] = [drive, vector_slot, reaction, power]
					var room := Route.create(1, Catalog.build(indices), true, Station.DispatchRoute.CROSSFEED)
					room.get_node("VectorSystem").upgrade = Rewards.POOL[count % Rewards.POOL.size()]
					root.add_child(room)
					await _frames(4)
					if not await _clear_crossfeed(room, count % 2 == 0):
						print("CROSSFEED MATRIX FAILED ", indices)
						return false
					room.queue_free()
					await _ui_frames()
					count += 1
	print("CROSSFEED MATRIX ", count, "/36 across both switch orders")
	return count == 36

func _clear_crossfeed(room: Node, high_first: bool) -> bool:
	var high: Area2D = room.get_node("MomentumSwitch")
	var ground: Area2D = room.get_node("GroundMomentumSwitch")
	var objective: Node = room.get_node("CombatRoom")
	var a: RigidBody2D = room.get_node("MassA")
	var b: RigidBody2D = room.get_node("MassB")
	if high_first:
		if not await _redirect_to_high(room, a):
			return false
	else:
		_click(b.position)
	await _frames(68)
	if not _check(high.is_activated == high_first and ground.is_activated != high_first and not objective.switch_activated and not objective.room_is_cleared, "只接通一路时房间仍未完成"):
		return false
	if high_first:
		_click(b.position)
	elif not await _redirect_to_high(room, a):
		return false
	await _frames(78)
	var gantry := room.get_child(0) as AssemblyStation
	return _check(high.activation_count == 1 and ground.activation_count == 1 and objective.active_enemy_count == 0 and objective.switch_activated and objective.room_is_cleared and not room.get_node("Player").is_disabled and gantry._route_stage_state == Vector4i(1, 1, 1, 0), "两路各接通一次并击败守卫，阶段面板应与实际状态一致")

func _redirect_to_high(room: Node, cargo: RigidBody2D) -> bool:
	var vector: Node = room.get_node("VectorSystem")
	_click(cargo.position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_RIGHT, true, cargo.position)
	await _frames(2)
	if not _check(vector.lock_active and vector.locked_target == cargo, "移动中的配重应可由右键锁定"):
		return false
	var energy: float = vector.control_energy
	_mouse(MOUSE_BUTTON_RIGHT, false, room.get_node("MomentumSwitch").position)
	await _frames(2)
	return _check(not vector.lock_active and vector.control_energy < energy and cargo.linear_velocity.y < 0.0, "折轨应实际扣除能量并将配重向高处送出")

func _check_crossfeed_report(game: Node) -> bool:
	var progress := ProgressStore.load_record(_progress_file)
	var report: Dictionary = game.menu.get_station_report()
	if not _check(completion_count == 1 and progress.ok and progress.record.completed_runs == 1 and progress.record.routes.crossfeed.completed_runs == 1 and progress.record.last_retries == 1 and not FileAccess.file_exists(_suspension_file), "完整通关只结算一次并更新双路供电舱记录"):
		return false
	if not _check(report.dispatch_route == "crossfeed" and report.freight_encounter == null and report.seed == 0 and report.rooms[1].name == Station.CROSSFEED_BAY and report.progress_saved and progress.record.routes.crossfeed.best_simulation_ms == roundi(float(report.simulation_seconds) * 1000.0), "报告与实际房间和独立计时记录一致"):
		return false
	var saved := CrossfeedReport.save_station_local(report, _directory)
	if not _check(saved.ok and JSON.parse_string(FileAccess.get_file_as_string(saved.path)).dispatch_route == "crossfeed", "主动保存的 JSON 应包含新路线"):
		return false
	DirAccess.remove_absolute(saved.path)
	return true

func _room_audio_refs(room: Node) -> Array[WeakRef]:
	var audio := room.get_node_or_null("RoomSfx")
	var references: Array[WeakRef] = []
	return CrossfeedAudio.capture(audio) if audio != null else references

func _check_audio_release(references: Array[WeakRef]) -> bool:
	return _check(await CrossfeedAudio.wait_for_release(self, references), "退出房间后应释放旧音频")
