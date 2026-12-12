extends "res://tests/representative_trial_smoke.gd"
## P4-S2C-2A：通过应用入口与正常输入遍历 36 套合法装配，核对每个房间的结果快照。
var _selection_under_test: Array[int] = []
var _phase := ""
var _expected_rows: Array[Dictionary] = []
var _passed := 0
var _reflected_trials := 0
var _minimum_energy := INF
var _minimum_hull := INF
var _minimum_seconds := INF
var _maximum_seconds := 0.0

func _run() -> void:
	# 固定物理帧运行，不以加速执行的墙钟时间代替真人试玩。
	for drive in range(2):
		for vector_slot in range(3):
			for reaction in range(2):
				for power in range(3):
					var selection: Array[int] = [drive, vector_slot, reaction, power]
					if not await _matrix_trial(selection):
						return
					_passed += 1
	if not _check(_passed == 36 and _reflected_trials == 18, "必须覆盖全部 36 套装配及 18 套增幅装配"):
		return
	print("MATRIX SUMMARY trials=", _passed, " rooms=", _passed * 4, " reflected=", _reflected_trials, " min_hull=", _minimum_hull, " min_energy=", _minimum_energy, " simulated_seconds=", _minimum_seconds, "..", _maximum_seconds)
	print("Vector Shift P4 full loadout matrix and trial report passed")
	quit(0)

func _check(ok: bool, message: String) -> bool:
	if not ok:
		push_error("loadout=%s phase=%s: %s" % [_selection_under_test, _phase, message])
		quit(1)
	return ok

func _matrix_trial(selection: Array[int]) -> bool:
	_selection_under_test.assign(selection)
	_phase = "menu"
	entered.clear()
	retry_events.clear()
	completion_count = 0
	relay_hit = false
	air_hit = false
	_expected_rows.clear()
	var game := MAIN.instantiate()
	game.room_entered.connect(func(index): entered.append(index))
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	for slot in range(4):
		if not await _choose(game.menu, slot, selection[slot]):
			return false
	var expected := Catalog.build(selection).snapshot()
	if not _check(game.menu.preview_stats == expected, "菜单参数必须等于实际装配"):
		return false
	if not _check(not game.menu.report_button.visible and game.menu.get_trial_report().is_empty(), "新试验不得显示旧报告"):
		return false
	if selection[0] == 1 and not _check(String(game.menu._strategy_note.text).contains(tr("More speed raises redirect cost. Return light enemy shots.")), "增幅装配需要轻质弹体提示"):
		return false
	if selection[1] == 2 and not _check(String(game.menu._strategy_note.text).contains(tr("Short range: approach before locking.")), "重载装配需要短距提示"):
		return false
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(2)
	_phase = "training"
	if not _check(_room_matches(game, 0, expected), "第一房间实际装配"):
		return false
	if not await _training(game):
		return false
	if not await _advance_checked(game, 1, expected):
		return false
	_phase = "dynamic"
	if selection[1] == 2:
		if not await _heavy_dynamic(game.active_room):
			return false
	else:
		if not await _dynamic(game.active_room):
			return false
	if not await _advance_checked(game, 2, expected):
		return false
	_phase = "relay"
	if not await _relay(game.active_room):
		return false
	if not await _advance_checked(game, 3, expected):
		return false
	_phase = "combined"
	if selection[0] == 1:
		if not await _amplified_combined(game.active_room):
			return false
		_reflected_trials += 1
	elif selection[1] == 2:
		if not await _heavy_combined(game.active_room):
			return false
	else:
		if not await _combined(game.active_room):
			return false
	_phase = "report"
	_capture_departure(game)
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(game.active_room == null and game.completed_rooms == 4 and completion_count == 1 and entered == [0, 1, 2, 3] and game.retry_count == 0, "整轮实际清场及顺序"):
		return false
	if not _verify_report(game):
		return false
	if _passed == 0:
		if not await _check_report_dialog(game):
			return false
	var elapsed: float = game.elapsed_trial_seconds()
	_minimum_seconds = minf(_minimum_seconds, elapsed)
	_maximum_seconds = maxf(_maximum_seconds, elapsed)
	print("MATRIX ", selection, " 4/4; seconds=", elapsed, "; room_hull=", _expected_rows.map(func(row): return row.hull), "; final_energy=", _expected_rows[3].energy)
	game.queue_free()
	await _ui_frames()
	return _check(get_nodes_in_group("vector_enemies").is_empty() and get_nodes_in_group("guard_projectiles").is_empty(), "房间退出必须释放全部敌人和动态弹体")

func _capture_departure(game: Node) -> void:
	var lab: Node = game.active_room
	var vector := lab.get_node("VectorSystem")
	var player := lab.get_node("Player")
	var combat := lab.get_node("CombatSystem")
	_expected_rows.append({
		"room": game.room_index + 1,
		"hull": player.health,
		"energy": vector.control_energy,
		"capacity": vector.get_driver_stats().max_energy,
		"reserve": vector.reserve_remaining,
		"chain": combat.chain_count,
	})

func _advance_checked(game: Node, index: int, expected: Dictionary) -> bool:
	_capture_departure(game)
	return await _advance(game, index, expected)

func _verify_report(game: Node) -> bool:
	var rows: Array[Dictionary] = game.menu.get_trial_report()
	if not _check(rows.size() == 4 and game.menu.report_button.visible, "必须显示四个已完成房间的报告"):
		return false
	var sum := 0.0
	for i in range(rows.size()):
		var row := rows[i]
		for key in _expected_rows[i]:
			if not _check(is_equal_approx(float(row[key]), float(_expected_rows[i][key])), "报告字段与实际离场值不同: %s" % key):
				return false
		if not _check(row.room == i + 1 and not String(row.name).is_empty() and row.seconds > 0.0 and row.retries == 0 and row.hull > 0.0 and row.hull <= 100.0 and row.energy >= -0.001 and row.energy <= row.capacity + 0.001 and row.reserve >= -0.001, "报告时间、顺序及资源边界"):
			return false
		sum += float(row.seconds)
		_minimum_hull = minf(_minimum_hull, float(row.hull))
		_minimum_energy = minf(_minimum_energy, float(row.energy))
	if not _check(is_equal_approx(sum, game.elapsed_trial_seconds()), "四房间耗时应与整轮累计时间一致"):
		return false
	# 外部修改返回快照不得污染报告；切换装备也不改变上轮结果。
	var original := float(rows[0].energy)
	rows[0].energy = -999.0
	if not _check(is_equal_approx(game.menu.get_trial_report()[0].energy, original), "报告必须为独立快照"):
		return false
	return true

func _check_report_dialog(game: Node) -> bool:
	var menu: Control = game.menu
	var original: Array[Dictionary] = menu.get_trial_report()
	_click(menu.report_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(menu._report_dialog.visible and String(menu._report_dialog.dialog_text).contains(tr("COMBINED TRIAL")) and String(menu._report_dialog.dialog_text).contains(tr("Hull %.1f / 100   Energy %.1f / %.0f   Reserve %.1f   Chain %d").get_slice("%", 0)), "报告按钮应显示完整原生对话框"):
		return false
	# 使用原生关闭 API 验证模态生命周期，装备操作仍通过正常输入。
	menu._report_dialog.hide()
	await _ui_frames(2)
	if not await _choose(menu, 0, 1):
		return false
	if not _check(menu.get_trial_report() == original, "修改下一轮装配不得改写上轮报告"):
		return false
	_click(menu.reset_button.get_global_rect().get_center())
	await _ui_frames(2)
	return _check(menu.get_trial_report() == original, "重置下一轮装配不得改写上轮报告")

func _amplified_combined(lab: Node) -> bool:
	var a := lab.get_node("MassA") as RigidBody2D
	var player := lab.get_node("Player") as CharacterBody2D
	var enemy_a := lab.get_node("EnemyA") as RigidBody2D
	var elevated := lab.get_node("EnemyB") as RigidBody2D
	var room := lab.get_node("CombatRoom")
	var vector := lab.get_node("VectorSystem")
	var reflected := [false]
	lab.get_node("CombatSystem").enemy_impact.connect(func(source, enemy, damage):
		if source.is_in_group("guard_projectiles") and enemy.name == &"EnemyB" and damage > 0.0:
			reflected[0] = true
	)
	await _move(30)
	await _frames(20)
	_click(a.position)
	await _frames(5)
	_click(a.position)
	await _frames(35)
	if not _check(not is_instance_valid(enemy_a) and is_instance_valid(elevated), "增幅装配先击败地面守卫"):
		return false
	await _move(65)
	await _frames(10)
	var shot: RigidBody2D
	for i in range(180):
		await physics_frame
		for node in get_nodes_in_group("guard_projectiles"):
			if node.get_parent() == lab and vector._can_control(node) and node.global_position.distance_to(player.global_position) > 85.0:
				shot = node
				break
		if is_instance_valid(shot):
			break
	if not _check(is_instance_valid(shot), "等待实际守卫射击，不能生成测试弹体"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, true, shot.position)
	await _frames(2)
	if not _check(vector.locked_target == shot, "增幅装配必须能锁定实际发射弹体"):
		return false
	var point := elevated.position
	var quote: Dictionary = vector.quote_redirect(shot, point)
	if not _check(quote.reason == "READY" and float(quote.cost) > 0.0 and float(quote.cost) <= vector.control_energy, "低质量弹体折回应符合原能量约束"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, false, point)
	await _frames(3)
	if not _check(vector.feedback == "REDIRECT APPLIED" and shot.player_controlled, "必须实际付费折回"):
		return false
	await _frames(100)
	return _check(reflected[0] and not is_instance_valid(elevated) and room.room_is_cleared and not player.is_disabled, "实际弹体折回击败守卫并清场")
