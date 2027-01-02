extends "res://tests/station_crossfeed_smoke.gd"
## 通过菜单和物理输入跑完整轮。以每次清场的实际时钟核对磁盘分段与快慢提示。
const TimeTrial = preload("res://scripts/core/time_trial.gd")
var _sprint_path := _directory.path_join("sprint.json")
var _single_path := _directory.path_join("single.json")
var _observed: Array[int] = []

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_directory))
	if not _check(ProgressStore.record_completion(10000, 0, "freight", _progress_file).ok and TimeTrial.record_clear(3175, _single_path) == TimeTrial.Result.IMPROVED, "建立独立的历史纪录"):
		return
	var game := _new_game()
	await _ui_frames(4)
	if not await _open_upgrade_menu(game, Driver.new().snapshot()):
		return
	_click(game.upgrade_menu.suspend_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(game.menu.station_continue_button.visible and FileAccess.file_exists(_suspension_file), "从正常奖励入口暂存装配站"):
		return
	var checkpoint := FileAccess.get_file_as_string(_suspension_file)
	var progress := FileAccess.get_file_as_string(_progress_file)
	if not await _choose(game.menu, 0, 1):
		return
	game.menu.seed_input.text = "invalid"
	game.menu.seed_input.text_changed.emit("invalid")
	if not await _check_restart(game):
		return
	if not await _race(game, true, 75):
		return
	var first := _observed.duplicate()
	var review: Control = game.menu.get_node("SprintReview")
	if not _check(review.status.text == tr("First clear") and review.total_difference == null and review.rows[0].get_child(-1).text == "—", "首轮只显示本次用时"):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _ui_frames()
	if not _check(game.active_room == null and review.again.has_focus(), "复盘隔离下层菜单输入"):
		return
	if not _check(_read_splits() == first and game.menu._run_note.text.contains(tr("New personal best")), "初次确认只保存三舱的累计时间"):
		return
	if not await _race(game, false, 0):
		return
	var best := _observed.duplicate()
	review = game.menu.get_node("SprintReview")
	var gain := tr("%.3f s faster") % ((first[2] - best[2]) / 1000.0)
	if not _check(review.status.text == tr("New personal best") and review.total_difference.text == gain and review.rows[1].get_child(-2).text == tr("%.3f s") % ((first[1] - first[0]) / 1000.0), "破纪录后仍比较开赛时的最佳轮次，各舱单独计时"):
		return
	_key(KEY_ESCAPE)
	await _ui_frames()
	if not _check(not game.menu.has_node("SprintReview") and game.menu.sprint_button.has_focus(), "退出复盘后焦点回到冲刺入口"):
		return
	if not _check(best.back() < first.back() and _read_splits() == best and game.menu._run_note.text.contains(tr("New personal best")), "换序跑出更快总成绩，替换同一轮的全部分段"):
		return
	var tie := TimeTrial.new(TimeTrial.Course.SPRINT, _sprint_path)
	tie.splits.assign([best[0] - 1, best[1], best[2]])
	if not _check(tie.save() == TimeTrial.Result.UNCHANGED and _read_splits() == best, "即使首舱更快，同总成绩也不能拼接分段"):
		return
	if not await _check_tie(game, tie):
		return
	game.queue_free()
	await _ui_frames(4)
	game = _new_game()
	await _ui_frames(4)
	if not await _check_menu(game, best.back()) or not await _race(game, true, 100):
		return
	if not _check(_observed.back() > best.back() and _read_splits() == best and not game.menu._run_note.text.contains(tr("New personal best")), "重启后较慢整轮保留原成绩"):
		return
	review = game.menu.get_node("SprintReview")
	if not _check(review.total_difference.text == tr("%.3f s slower") % ((_observed[2] - best[2]) / 1000.0), "落后时显示实际总差"):
		return
	_click(review.back.get_global_rect().get_center())
	await _ui_frames()
	if not await _check_invalid_record(game):
		return
	review = game.menu.get_node("SprintReview")
	if not _check(review.status.text == tr("Personal best could not be saved") and review.total_difference == null, "损坏纪录不能用作复盘基准"):
		return
	_click(review.back.get_global_rect().get_center())
	await _ui_frames()
	if not _check(TimeTrial.best_time_ms(_single_path) == 3175 and FileAccess.get_file_as_string(_suspension_file) == checkpoint and FileAccess.get_file_as_string(_progress_file) == progress, "单舱、暂存与通关记录独立"):
		return
	if not _check(completion_count == 4 and game.menu.get_playtest_report().is_empty() and game.menu.get_station_report().is_empty(), "冲刺每轮结算一次，独立于实验室和装配站报告"):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(game.active_room.get_node("CombatRoom").room_total == 4 and not game.active_room.has_node("Interface/TrialClock"), "回到实验室恢复四房间与原有界面"):
		return
	var audio_refs := _room_audio_refs(game.active_room)
	game.queue_free()
	await _ui_frames(4)
	if not await _check_audio_release(audio_refs):
		return
	for path in [_single_path, _sprint_path, _progress_file, _suspension_file, _directory]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("BAY SPRINT both orders, restart, pause, splits, reload and isolation passed. Best cumulative ms: ", best)
	quit(0)

func _new_game() -> Node:
	var game := MAIN.instantiate()
	game.station_progress_path = _progress_file
	game.station_suspension_path = _suspension_file
	game.time_trial_path = _single_path
	game.sprint_path = _sprint_path
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	return game

func _read_splits() -> Array:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_sprint_path))
	return data.splits_ms.map(func(value): return int(value))

func _start_sprint(game: Node) -> bool:
	_observed.clear()
	var review: Control = game.menu.get_node_or_null("SprintReview")
	if review:
		_click(review.again.get_global_rect().get_center())
	else:
		_click(game.menu.sprint_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(game._trial != null, "冲刺入口应开始计时"):
		return false
	if TimeTrial.best_time_ms(_sprint_path, true) > 0:
		if not _check(game._trial.previous == _read_splits() and game._trial.splits.is_empty(), "再战应采用新纪录并清空分段"):
			return false
	return _check(_room_matches_station(game, 0, Driver.new().snapshot()) and game.elapsed_trial_seconds() < 0.2 and game.active_room.has_node("ElasticPuck"), "固定标准驱动器，从弹性回流舱起计")

# 用相同总成绩、前两舱各差一毫秒的样本核对复盘，不能用累计差代替单舱差。
func _check_tie(game: Node, trial: TimeTrial) -> bool:
	var review := game.SprintReview.new(trial, TimeTrial.Result.UNCHANGED, game.menu.sprint_button) as Control
	game.menu.add_child(review)
	await _ui_frames(4)
	var correct: bool = review.total_difference.text == tr("Even") and review.rows[2].get_child(-1).text == tr("Even")
	correct = correct and review.rows[0].get_child(-1).text == tr("%.3f s faster") % 0.001
	correct = correct and review.rows[1].get_child(-1).text == tr("%.3f s slower") % 0.001
	correct = correct and review.rows[2].get_child(1).get_child(1).text == tr("Longest")
	_click(review.back.get_global_rect().get_center())
	await _ui_frames(4)
	return _check(correct and not game.menu.has_node("SprintReview"), "持平时显示各舱得失和最长一段，可返回装配")

# 末舱预先叠加冲量能清敌，却不能绕过制动后再冲击。重开必须清除前两舱成绩。
func _check_restart(game: Node) -> bool:
	if not await _start_sprint(game) or not await _first_two(game):
		return false
	var room: Node = game.active_room
	var ground: Node = room.get_node("GroundMomentumSwitch")
	var cargo: Node = room.get_node("MassB")
	for i in range(4):
		_click(cargo.position)
	await _frames(100)
	if not await _redirect_to_high(room, room.get_node("MassA")):
		return false
	await _frames(65)
	if not _check(ground.brake_observed and not ground.recovery_observed and not ground.is_activated and room.get_node("MomentumSwitch").is_activated and room.get_node("CombatRoom").active_enemy_count == 0 and game.return_button == null, "A 路冲击不能代替 B 路再加速，清敌不能提前通关"):
		return false
	_key(KEY_P)
	await _ui_frames(3)
	var frozen: float = game.elapsed_trial_seconds()
	await _ui_frames(10)
	if not _check(paused and game.elapsed_trial_seconds() == frozen, "暂停冻结累计时间"):
		return false
	_key(KEY_P)
	await _frames(4)
	for i in range(2):
		_click(game.retry_button.get_global_rect().get_center())
		await _frames(4)
	if not _check(not is_instance_valid(room) and game.room_index == 0 and game.completed_rooms == 0 and game.active_room.has_node("ElasticPuck") and game.elapsed_trial_seconds() < 0.2 and game._trial.splits.is_empty(), "重开回到第一舱，清除分段"):
		return false
	for i in range(2):
		_click(game.abort_button.get_global_rect().get_center())
		await _ui_frames(4)
	return _check(game.menu.selected_indices()[0] == 1 and not FileAccess.file_exists(_sprint_path) and completion_count == 0, "放弃保留原菜单装备，无成绩")

func _race(game: Node, high_first: bool, delay: int) -> bool:
	var before := FileAccess.get_file_as_string(_sprint_path) if FileAccess.file_exists(_sprint_path) else ""
	if not await _start_sprint(game):
		return false
	await _frames(delay)
	if not await _first_two(game):
		return false
	var room: Node = game.active_room
	var high: Node = room.get_node("MomentumSwitch")
	var ground: Node = room.get_node("GroundMomentumSwitch")
	var clock: Control = room.get_node("Interface/TrialClock")
	if TimeTrial.best_time_ms(_sprint_path, true) > 0:
		if not _check(clock._pace.text == tr("Target  %.3f s") % (_read_splits()[2] / 1000.0), "末舱进行中显示整轮目标时间"):
			return false
	if high_first and not await _redirect_to_high(room, room.get_node("MassA")):
		return false
	await _frames(60)
	if not _check(high.is_activated == high_first and not ground.is_activated and game.return_button == null, "地面支路必须独立接通"):
		return false
	if not await _brake_and_boost(room.get_node("MassB"), ground):
		return false
	await _frames(68)
	var gantry := room.get_child(0) as AssemblyStation
	if not _check(ground.is_activated and ground.recovery_observed and ground.last_momentum >= 350.0 and room.get_node("CombatRoom").active_enemy_count == 0 and gantry._route_stage_state == Vector4i(int(high_first), 1, 1, int(high_first)), "B 路减速后再冲击，实际通过开关并击败守卫，面板同步更新"):
		return false
	if not high_first:
		if not _check(game.return_button == null, "高处开关未通电时禁止离场") or not await _redirect_to_high(room, room.get_node("MassA")):
			return false
		await _frames(65)
	if not await _check_split(game):
		return false
	var pending := FileAccess.get_file_as_string(_sprint_path) if FileAccess.file_exists(_sprint_path) else ""
	if not _check(before == pending, "离场确认前保留磁盘原记录"):
		return false
	var finish: Vector2 = game.return_button.get_global_rect().get_center()
	_click(finish)
	_click(finish)
	await _ui_frames(5)
	return _check(game.menu != null and game.active_room == null, "确认离场后回到菜单")

func _first_two(game: Node) -> bool:
	_click(game.active_room.get_node("ElasticPuck").position)
	await _frames(145)
	if not await _advance_sprint(game, 1, Station.CALIBRATION_BAY):
		return false
	var room: Node = game.active_room
	if not await _brake_and_boost(room.get_node("MassA"), room.get_node("MomentumSwitch")):
		return false
	await _frames(80)
	return await _advance_sprint(game, 2, Station.SPLIT_BRAKE_BAY)

func _brake_and_boost(cargo: RigidBody2D, receiver: Node) -> bool:
	_click(cargo.position)
	for i in range(40):
		if receiver.brake_observed:
			break
		await physics_frame
	if not _check(receiver.brake_observed and not receiver.recovery_observed and not receiver.is_activated, "先观察到减速，再冲击指定配重"):
		return false
	_click(cargo.position)
	return true

func _advance_sprint(game: Node, index: int, expected: String) -> bool:
	if not await _check_split(game):
		return false
	var elapsed: float = game.elapsed_trial_seconds()
	_click(game.return_button.get_global_rect().get_center())
	await _frames(4)
	var objective: Node = game.active_room.get_node("CombatRoom")
	return _check(_room_matches_station(game, index, Driver.new().snapshot()) and objective.room_name == expected and game.elapsed_trial_seconds() > elapsed and game.elapsed_trial_seconds() < elapsed + 0.15, "按固定顺序换舱，累计时间从上次清场继续")

func _check_split(game: Node) -> bool:
	var seconds: float = game.elapsed_trial_seconds()
	var index: int = game.room_index
	await _frames(15)
	if not _check(game.return_button != null and game.elapsed_trial_seconds() == seconds, "每次清场停表，等待离场不计时"):
		return false
	_observed.append(roundi(seconds * 1000.0))
	var clock: Control = game.active_room.get_node("Interface/TrialClock")
	if not _check(game._trial.splits == _observed and clock.get_global_rect().end.x < game.pause_layer.pause_button.position.x and clock._timer.text.contains("%.3f" % seconds), "累计分段和时钟一致，并避开暂停按钮"):
		return false
	if TimeTrial.best_time_ms(_sprint_path, true) > 0:
		var delta: int = _observed[index] - _read_splits()[index]
		var expected := tr("On pace")
		if delta != 0:
			expected = tr("%.3f s ahead" if delta < 0 else "%.3f s behind") % (absi(delta) / 1000.0)
		return _check(clock._pace.text == expected, "分段显示与整轮个人最佳在同一舱的时间差")
	return _check(clock._pace.text == tr("COMPLETE"), "首次挑战或原纪录不可用时只显示完成状态")

func _check_menu(game: Node, best: int) -> bool:
	for i in range(2):
		_click(game.menu.language_button.get_global_rect().get_center())
		await _ui_frames(5)
		var menu: Control = game.menu
		var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		var title := "三舱冲刺" if TranslationServer.get_locale().begins_with("zh") else "Three-bay sprint"
		if not _check(menu.sprint_button.text.contains(title) and menu.sprint_button.text.contains("%.3f" % (best / 1000.0)) and menu.time_trial_button.text.contains("3.175"), "切换语言后显示两种挑战的独立最佳"):
			return false
		for button in [menu.sprint_button, menu.time_trial_button, menu.station_button, menu.start_button]:
			if not _check(bounds.encloses(button.get_global_rect()), "有暂存与两项纪录时各入口都在视口内"):
				return false
	return true

func _check_invalid_record(game: Node) -> bool:
	var broken := '{"splits_ms":[1234,1000,3789]}'
	var file := FileAccess.open(_sprint_path, FileAccess.WRITE)
	file.store_string(broken)
	file.close()
	if not await _race(game, true, 0):
		return false
	return _check(game.menu._run_note.text.contains(tr("Personal best could not be saved")) and FileAccess.get_file_as_string(_sprint_path) == broken, "累计分段倒退时保留旧文件并提示")
