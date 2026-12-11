extends "res://tests/loadout_menu_smoke.gd"
## P4-S2B：在实际应用入口运行两套代表性装配，并验证整房重试与耗时统计。
var retry_events: Array[Vector2i] = []
var observed_times: Array[float] = []

func _run() -> void:
	if not await _run_loadout([0, 1, 1, 1], false):
		return
	if not await _run_loadout([0, 2, 1, 2], true):
		return
	print("Vector Shift P4 representative loadout and retry checks passed; 2/2 trials, 8/8 rooms")
	quit(0)

func _run_loadout(selection: Array[int], heavy: bool) -> bool:
	entered.clear()
	retry_events.clear()
	completion_count = 0
	relay_hit = false
	air_hit = false
	var game := MAIN.instantiate()
	game.room_entered.connect(func(index): entered.append(index))
	game.room_retried.connect(func(index, count): retry_events.append(Vector2i(index, count)))
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	var menu: Control = game.menu
	for slot in range(4):
		if not await _choose(menu, slot, selection[slot]):
			return false
	var expected := Catalog.build(selection).snapshot()
	_click(menu.start_button.get_global_rect().get_center())
	await _frames(2)
	if not _check(_room_matches(game, 0, expected), "代表性装配必须匹配预览"):
		return false
	if not await _training(game):
		return false
	if not await _advance(game, 1, expected):
		return false
	if heavy:
		if not await _check_retry(game, expected):
			return false
		if not await _heavy_dynamic(game.active_room):
			return false
	else:
		if not await _dynamic(game.active_room):
			return false
	if not await _advance(game, 2, expected):
		return false
	if not await _relay(game.active_room):
		return false
	if not await _advance(game, 3, expected):
		return false
	if heavy:
		if not await _heavy_combined(game.active_room):
			return false
	else:
		if not await _combined(game.active_room):
			return false
	if not _check(game.completed_rooms == 4 and game.return_button.visible and not game.retry_button.visible, "完成四房间才出现最终完成按钮且不能重试"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	var elapsed: float = game.elapsed_trial_seconds()
	var expected_retries := 1 if heavy else 0
	var expected_entries := [0, 1, 1, 2, 3] if heavy else [0, 1, 2, 3]
	if not _check(game.active_room == null and game.menu != null and game.completed_rooms == 4 and completion_count == 1 and entered == expected_entries and game.retry_count == expected_retries and elapsed > 0.0, "完成统计、进入顺序及重试次数必须一致"):
		return false
	if not _check(String(game.menu._run_note.text).contains("Retries %d" % expected_retries) and String(game.menu._run_note.text).contains("%.1f s" % elapsed), "菜单必须显示实际试验统计"):
		return false
	var report: Array[Dictionary] = game.menu.get_trial_report()
	if not _check(report.size() == 4 and report[1].retries == expected_retries, "重试次数必须归入实际重试房间"):
		return false
	var report_seconds := 0.0
	var report_retries := 0
	for row in report:
		report_seconds += float(row.seconds)
		report_retries += int(row.retries)
	if not _check(is_equal_approx(report_seconds, elapsed) and report_retries == expected_retries, "房间报告耗时和重试合计必须等于整轮统计"):
		return false
	await _frames(15)
	if not _check(is_equal_approx(game.elapsed_trial_seconds(), elapsed), "完成后的菜单等待不计入试验耗时"):
		return false
	print("LOADOUT ", selection, " 4/4; simulated_seconds=", elapsed, "; retries=", game.retry_count)
	observed_times.append(elapsed)
	game.queue_free()
	await _ui_frames()
	return true

func _check_retry(game: Node, expected: Dictionary) -> bool:
	var old: Node = game.active_room
	var vector := old.get_node("VectorSystem")
	var a := old.get_node("MassA") as RigidBody2D
	var player := old.get_node("Player") as CharacterBody2D
	await _move(30)
	await _frames(20)
	_click(a.position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "重试前必须有真实锁定"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, false, a.position + Vector2(80, -150))
	await _frames(3)
	if not _check(vector.feedback == "REDIRECT APPLIED" and vector.control_energy < expected.max_energy, "重试前必须消耗真实能量"):
		return false
	var spent_energy: float = vector.control_energy
	var reserve_before: float = vector.reserve_remaining
	player.apply_damage(100.0)
	player.respawn()
	await _frames(2)
	if not _check(is_equal_approx(vector.control_energy, spent_energy) and is_equal_approx(vector.reserve_remaining, reserve_before), "普通复活不能刷新能量或储备"):
		return false
	# 首次点击只确认，跳跃键不能确认，第二次点击才重建当前房间。
	_click(game.retry_button.get_global_rect().get_center())
	await _ui_frames()
	if not _check(game.active_room == old and game.retry_button.text == "CONFIRM RETRY", "第一次重试点击不得重建房间"):
		return false
	_key(KEY_SPACE)
	await _ui_frames()
	if not _check(game.active_room == old and retry_events.is_empty(), "跳跃不得确认重试"):
		return false
	var elapsed_before: float = game.elapsed_trial_seconds()
	_click(game.retry_button.get_global_rect().get_center())
	await _frames(2)
	if not _check(not is_instance_valid(old) and _room_matches(game, 1, expected) and game.retry_count == 1 and retry_events == [Vector2i(1, 1)] and game.elapsed_trial_seconds() >= elapsed_before, "整房重试必须丢弃旧状态并保留已完成房间、装配与耗时"):
		return false
	var new_player: Node = game.active_room.get_node("Player")
	var new_vector: Node = game.active_room.get_node("VectorSystem")
	var objective: Node = game.active_room.get_node("CombatRoom")
	return _check(new_player.health == 100.0 and new_vector.locked_target == null and new_vector._reaction_tickets.is_empty() and objective.active_enemy_count == 2 and not objective.room_is_cleared, "重试不能保留旧伤害或回收资格")

func _heavy_dynamic(lab: Node) -> bool:
	var a := lab.get_node("MassA") as RigidBody2D
	var enemy_a := lab.get_node("EnemyA") as RigidBody2D
	var enemy_b := lab.get_node("EnemyB") as RigidBody2D
	var room := lab.get_node("CombatRoom")
	await _move(30)
	await _frames(20)
	_click(a.position)
	await _frames(5)
	_click(a.position)
	await _frames(30)
	if not _check(not is_instance_valid(enemy_a) and not room.room_is_cleared, "重载装配必须击败第一敌人"):
		return false
	# 重载耦合器只有 336 px 控制距离，必须主动接近。
	await _move(52)
	await _frames(10)
	if is_instance_valid(enemy_b):
		_click(a.position)
		await _frames(5)
		_click(a.position)
	await _frames(90)
	return _check(room.room_is_cleared and not is_instance_valid(enemy_b) and not lab.get_node("Player").is_disabled, "重载装配动态房真实输入清场")

func _heavy_combined(lab: Node) -> bool:
	var a := lab.get_node("MassA") as RigidBody2D
	var enemy_a := lab.get_node("EnemyA") as RigidBody2D
	var elevated := lab.get_node("EnemyB") as RigidBody2D
	var room := lab.get_node("CombatRoom")
	var vector := lab.get_node("VectorSystem")
	lab.get_node("CombatSystem").enemy_impact.connect(func(source, enemy, damage):
		if source.name == &"MassA" and enemy.name == &"EnemyB" and damage > 0.0:
			air_hit = true
	)
	await _move(30)
	await _frames(20)
	_click(a.position)
	await _frames(5)
	_click(a.position)
	await _frames(35)
	if not _check(not is_instance_valid(enemy_a) and is_instance_valid(elevated), "重载综合房先击败地面目标"):
		return false
	await _move(62)
	await _frames(6)
	_click(a.position)
	_click(a.position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "重载装配必须实际锁定"):
		return false
	var target_point := elevated.position
	var quote: Dictionary = vector.quote_redirect(a, target_point)
	if not _check(quote.reason == "READY" and float(quote.cost) <= vector.control_energy, "重载组合须采用可负担的实际折轨角度"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, false, target_point)
	await _frames(3)
	if not _check(vector.feedback == "REDIRECT APPLIED" and vector.control_energy < 100.0, "重载装配付费折轨必须成功"):
		return false
	await _frames(90)
	return _check(air_hit and not is_instance_valid(elevated) and room.room_is_cleared and not lab.get_node("Player").is_disabled, "重载装配须真正击中悬空守卫并清场")
