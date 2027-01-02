extends "res://tests/station_crossfeed_smoke.gd"
## 从装配菜单进入空轨拦截，用真实中继和折回的守卫弹体验证两种通关顺序。
const TimeTrial = preload("res://scripts/core/time_trial.gd")
var _intercept := _directory.path_join("intercept.json")
var _single := _directory.path_join("single.json")
var _sprint := _directory.path_join("sprint.json")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_directory))
	var sprint := TimeTrial.new(TimeTrial.Course.SPRINT, _sprint)
	sprint.splits.assign([1234, 5678, 10234])
	if not _check(sprint.save() == TimeTrial.Result.IMPROVED and TimeTrial.record_clear(3141, _single) == TimeTrial.Result.IMPROVED, "准备另两项挑战的独立纪录"):
		return
	var game := _intercept_game()
	await _ui_frames(4)
	if not await _choose(game.menu, 0, 1):
		return
	game.menu.seed_input.text = "invalid"
	game.menu.seed_input.text_changed.emit("invalid")
	if not await _begin_intercept(game) or not await _fail_and_retry(game):
		return
	if not await _finish_intercept(game, true):
		return
	var first := TimeTrial.best_time_ms(_intercept)
	if not _check(first > 0 and game.menu.selected_indices()[0] == 1 and game.menu._run_note.text.contains(tr("New personal best")), "确认离场保存首次成绩并恢复菜单装备"):
		return
	if not await _begin_intercept(game) or not await _finish_intercept(game, false):
		return
	var best := TimeTrial.best_time_ms(_intercept)
	if not _check(best < first and completion_count == 2 and game.menu.get_station_report().is_empty() and game.menu.get_playtest_report().is_empty(), "地面先行可在蓄力期间供电并刷新纪录"):
		return
	game.queue_free()
	await _ui_frames(4)
	game = _intercept_game()
	await _ui_frames(4)
	if not await _check_entrances(game.menu, best) or not await _begin_intercept(game):
		return
	var refs := _room_audio_refs(game.active_room)
	for i in range(2):
		_click(game.abort_button.get_global_rect().get_center())
		await _ui_frames(4)
	if not await _check_audio_release(refs):
		return
	if not _check(game.menu != null and completion_count == 2 and TimeTrial.best_time_ms(_intercept) == best and not FileAccess.file_exists(_progress_file) and not FileAccess.file_exists(_suspension_file), "放弃不结算，不写装配站记录"):
		return
	game.queue_free()
	await _ui_frames(4)
	for path in [_single, _sprint, _intercept, _directory]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("AERIAL RELAY both orders, physical return, switch, defeat, restart, pause, abandon and records passed")
	quit(0)

func _intercept_game() -> Node:
	var game := MAIN.instantiate()
	game.station_progress_path = _progress_file
	game.station_suspension_path = _suspension_file
	game.intercept_path = _intercept
	game.time_trial_path = _single
	game.sprint_path = _sprint
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	return game

func _begin_intercept(game: Node) -> bool:
	_click(game.menu.intercept_button.get_global_rect().get_center())
	await _frames(4)
	var room: Node = game.active_room
	if not _check(room != null and game.upgrade_menu == null and game.menu == null and game.elapsed_trial_seconds() < 0.2, "从菜单直接进入独立计时舱"):
		return false
	var objective: Node = room.get_node("CombatRoom")
	var fixed: bool = objective.room_number == 1 and objective.room_total == 1 and objective.room_name == Station.AERIAL_BAY
	return _check(fixed and room.get_node("VectorSystem").get_driver_stats() == Driver.new().snapshot() and room.get_node("MassB").position.x == 715, "固定标准驱动器与中继布局")

# 直接冲击 B 虽然能达到动量要求，也必须先有 A、B 之间的有效碰撞。
func _fail_and_retry(game: Node) -> bool:
	var room: Node = game.active_room
	var air: Node = room.get_node("EnemyA")
	var receiver: Node = room.get_node("MomentumSwitch")
	var entries: Array[float] = []
	receiver.body_entered.connect(func(body):
		if body.name == &"MassB":
			entries.append(body.mass * body.linear_velocity.length()))
	_click(room.get_node("MassB").position)
	await _frames(18)
	_key(KEY_P)
	await _ui_frames(4)
	var elapsed: float = game.elapsed_trial_seconds()
	var remaining: float = air.attack_remaining
	await _ui_frames(8)
	if not _check(paused and remaining > 0.0 and air.attack_remaining == remaining and game.elapsed_trial_seconds() == elapsed, "暂停同时冻结守卫蓄力和计时"):
		return false
	_key(KEY_P)
	await _frames(62)
	if not _check(entries.size() == 1 and entries[0] >= receiver.required_momentum and not receiver.is_activated and game.return_button == null, "未经中继不能直接供电"):
		return false
	var player: Node = room.get_node("Player")
	for i in range(1350):
		if player.is_disabled:
			break
		await physics_frame
	if not _check(player.is_disabled and air.attacks_launched >= 6 and game.return_button == null, "守卫持续射击可使玩家失效，失败后禁止离场结算"):
		return false
	var refs := _room_audio_refs(room)
	for i in range(2):
		_click(game.retry_button.get_global_rect().get_center())
		await _frames(4)
	if not await _check_audio_release(refs):
		return false
	var fresh: Node = game.active_room
	var reset: bool = not is_instance_valid(room) and fresh.get_node("Player").health == 100 and fresh.get_node("EnemyA").attacks_launched == 0
	return _check(reset and game.elapsed_trial_seconds() < 0.3 and not fresh.get_node("MomentumSwitch").is_activated and not FileAccess.file_exists(_intercept), "失败后重试重置守卫、计时、机关和生命")

func _power_track(room: Node) -> bool:
	var a: RigidBody2D = room.get_node("MassA")
	var b: RigidBody2D = room.get_node("MassB")
	var receiver: Node = room.get_node("MomentumSwitch")
	var powered: Array[int] = []
	receiver.activated.connect(func(body, _momentum): powered.append(body.get_instance_id()))
	_click(a.position)
	await _frames(2)
	_click(a.position)
	for i in range(75):
		if receiver.is_activated:
			break
		await physics_frame
	await _ui_frames(2)
	return _check(room.get_node("CombatRoom").relayed and powered == [b.get_instance_id()] and receiver.last_momentum >= receiver.required_momentum, "A 碰撞 B 后由 B 实际经过开关")

func _finish_intercept(game: Node, air_first: bool) -> bool:
	var room: Node = game.active_room
	var objective: Node = room.get_node("CombatRoom")
	var gantry := room.get_child(0) as AssemblyStation
	var before := TimeTrial.best_time_ms(_intercept)
	if air_first:
		if not await _return_guard_shot(room, room.get_node("EnemyA"), 0):
			return false
		if not _check(game.return_button == null and not objective.room_is_cleared and gantry._route_stage_state == Vector4i(0, 0, 1, 0), "先击败守卫仍需中继供电"):
			return false
		if not await _power_track(room):
			return false
	else:
		if not await _power_track(room):
			return false
		if not _check(game.return_button == null and not objective.room_is_cleared and gantry._route_stage_state == Vector4i(1, 1, 0, 0), "先通电仍需击败空中守卫"):
			return false
		if not await _return_guard_shot(room, room.get_node("EnemyA"), 0):
			return false
	await _ui_frames()
	var elapsed: float = game.elapsed_trial_seconds()
	await _frames(20)
	if not _check(game.return_button != null and objective.room_is_cleared and elapsed == game.elapsed_trial_seconds() and TimeTrial.best_time_ms(_intercept) == before, "清场停表，确认前不写入"):
		return false
	var refs := _room_audio_refs(room)
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(5)
	if not await _check_audio_release(refs):
		return false
	return _check(game.menu != null and game.menu.intercept_button.text.contains("%.3f" % elapsed) and game.menu._run_note.text.contains("%.3f" % elapsed), "返回菜单显示独立用时和个人最佳")

func _check_entrances(menu: Control, best: int) -> bool:
	var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	for i in range(2):
		_click(menu.language_button.get_global_rect().get_center())
		await _ui_frames(5)
		var title := "空轨拦截" if TranslationServer.get_locale().begins_with("zh") else "Aerial relay"
		var valid: bool = menu.intercept_button.text.contains(title) and menu.intercept_button.text.contains("%.3f" % (best / 1000.0))
		if not _check(valid and menu.time_trial_button.text.contains("3.141") and menu.sprint_button.text.contains("10.234"), "重启和切换语言后显示三项独立纪录"):
			return false
		for button in [menu.intercept_button, menu.station_button, menu.start_button]:
			if not _check(bounds.encloses(button.get_global_rect()), "中英文入口需要留在视口内"):
				return false
	return true
