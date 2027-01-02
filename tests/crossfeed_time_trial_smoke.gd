extends "res://tests/station_crossfeed_smoke.gd"
## 从装配菜单实际挑战两路供电，核对计时、个人最佳和装配站数据隔离。
const TimeTrial = preload("res://scripts/core/crossfeed_time_trial.gd")
var _time_path := _directory.path_join("personal-best.json")
var _menu_selection: Array[int] = [1, 0, 0, 0]

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_directory))
	if not _check(ProgressStore.record_completion(10000, 0, "freight", _progress_file).ok, "应能建立单独的装配站记录"):
		return
	var station_progress := FileAccess.get_file_as_string(_progress_file)
	var game := _create_timed_game()
	await _ui_frames(4)
	if not await _choose(game.menu, 0, 1):
		return
	game.menu.seed_input.text = "invalid"
	game.menu.seed_input.text_changed.emit("invalid")
	if not _check(game.menu.station_button.disabled and not game.menu.time_trial_button.disabled and game.menu.preview_stats.impulse_strength > Driver.BASE_IMPULSE, "装配站种子与菜单装备不限制计时挑战"):
		return
	if not await _start_challenge(game) or not await _check_pause_and_restart(game) or not await _abandon_unfinished(game):
		return
	var first := await _finish_challenge(game, true, 120)
	if not _check(first > 0 and TimeTrial.best_time_ms(_time_path) == first and game.menu._run_note.text.contains(tr("New personal best")), "第一次确认结束保存个人最佳"):
		return
	var faster := await _finish_challenge(game, false, 0)
	if not _check(faster > 0 and faster < first and TimeTrial.best_time_ms(_time_path) == faster and game.menu.time_trial_button.text.contains("%.3f" % (faster / 1000.0)), "第二次可换顺序并刷新个人最佳"):
		return
	var saved_best := FileAccess.get_file_as_string(_time_path)
	var slower := await _finish_challenge(game, true, 100)
	if not _check(slower > faster and FileAccess.get_file_as_string(_time_path) == saved_best and not game.menu._run_note.text.contains(tr("New personal best")), "较慢的完整成绩不覆盖个人最佳"):
		return
	if not _check(TimeTrial.record_clear(faster, _time_path) == TimeTrial.Result.UNCHANGED and FileAccess.get_file_as_string(_time_path) == saved_best, "相同成绩保留既有纪录"):
		return
	if not _check(completion_count == 3 and game.menu.selected_indices() == _menu_selection and game.menu.get_station_report().is_empty() and game.menu.get_playtest_report().is_empty() and FileAccess.get_file_as_string(_progress_file) == station_progress and not FileAccess.file_exists(_suspension_file), "计时挑战不改变装配、通关记录、奖励暂存或其他报告"):
		return
	game.queue_free()
	await _ui_frames(4)
	game = _create_timed_game()
	await _ui_frames(4)
	if not _check(game.menu.time_trial_button.text.contains("%.3f" % (faster / 1000.0)), "新游戏实例应读回个人最佳") or not await _check_translation(game):
		return
	if not await _check_unavailable_record(game):
		return
	game.queue_free()
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_time_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_progress_file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_directory))
	print("CROSSFEED TIME TRIAL restart, pause, both orders, personal best, reload and isolation passed")
	quit(0)

func _create_timed_game() -> Node:
	var game := MAIN.instantiate()
	game.station_progress_path = _progress_file
	game.station_suspension_path = _suspension_file
	game.time_trial_path = _time_path
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	return game

func _start_challenge(game: Node) -> bool:
	_click(game.menu.time_trial_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(game.menu == null and game.active_room != null and game.upgrade_menu == null, "计时入口应直接进入挑战房间"):
		return false
	var room: Node = game.active_room
	var objective: Node = room.get_node("CombatRoom")
	var vector: Node = room.get_node("VectorSystem")
	var fixed: bool = objective.room_number == 1 and objective.room_total == 1 and objective.room_name == Station.CROSSFEED_BAY
	fixed = fixed and vector.get_driver_stats() == Driver.new().snapshot() and room.get_node("MassA").position.is_equal_approx(Vector2(392, 575))
	return _check(fixed and game.elapsed_trial_seconds() < 0.2 and game.return_button == null, "挑战应使用固定房间、标准驱动器和新计时")

func _check_pause_and_restart(game: Node) -> bool:
	var room: Node = game.active_room
	_click(room.get_node("MassB").position)
	await _frames(68)
	if not _check(room.get_node("GroundMomentumSwitch").is_activated and game.elapsed_trial_seconds() > 1.0 and game.return_button == null, "地面供电完成后计时仍在继续"):
		return false
	_key(KEY_P)
	await _ui_frames(3)
	var paused_time: float = game.elapsed_trial_seconds()
	await _ui_frames(18)
	if not _check(paused and game.elapsed_trial_seconds() == paused_time, "暂停不推进挑战的物理计时"):
		return false
	_key(KEY_P)
	await _frames(4)
	if not _check(not paused and game.elapsed_trial_seconds() > paused_time, "恢复后继续计时"):
		return false
	var audio_refs := _room_audio_refs(room)
	for _click_index in range(2):
		_click(game.retry_button.get_global_rect().get_center())
		await _frames(4)
	if not await _check_audio_release(audio_refs):
		return false
	return _check(not is_instance_valid(room) and game.elapsed_trial_seconds() < 0.2 and not game.active_room.get_node("GroundMomentumSwitch").is_activated and not FileAccess.file_exists(_time_path), "重试重置计时和机关，不保存未完成成绩")

func _abandon_unfinished(game: Node) -> bool:
	var audio_refs := _room_audio_refs(game.active_room)
	for _click_index in range(2):
		_click(game.abort_button.get_global_rect().get_center())
		await _ui_frames(4)
	if not await _check_audio_release(audio_refs):
		return false
	return _check(game.menu != null and game.active_room == null and game.menu.selected_indices() == _menu_selection and not FileAccess.file_exists(_time_path) and completion_count == 0, "放弃应保留装配选择并且不保存成绩")

func _finish_challenge(game: Node, high_first: bool, delay: int) -> int:
	if not await _start_challenge(game):
		return -1
	var room: Node = game.active_room
	var before := TimeTrial.best_time_ms(_time_path)
	await _frames(delay)
	if not await _clear_crossfeed(room, high_first):
		return -1
	var seconds: float = game.elapsed_trial_seconds()
	await _frames(50)
	if not _check(game.return_button != null and game.elapsed_trial_seconds() == seconds and TimeTrial.best_time_ms(_time_path) == before, "计时在清场时冻结，等待确认既不计时也不保存"):
		return -1
	var audio_refs := _room_audio_refs(room)
	var finish: Vector2 = game.return_button.get_global_rect().get_center()
	_click(finish)
	_click(finish)
	await _ui_frames(4)
	if not await _check_audio_release(audio_refs) or not _check(game.menu != null and game.active_room == null, "确认应直接返回装配菜单"):
		return -1
	return roundi(seconds * 1000.0)

func _check_translation(game: Node) -> bool:
	var original := TranslationServer.get_locale()
	for locale in ["en", "zh_CN"]:
		TranslationServer.set_locale(locale)
		game.menu.set_time_trial_best(TimeTrial.best_time_ms(_time_path))
		await _ui_frames(4)
		var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		var title := "双路供电计时挑战" if locale == "zh_CN" else "Crossfeed time trial"
		if not _check(game.menu.time_trial_button.text.contains(title) and bounds.encloses(game.menu.time_trial_button.get_global_rect()) and bounds.encloses(game.menu.station_button.get_global_rect()), "中英文的计时入口和个人最佳需要留在窗口内"):
			return false
	TranslationServer.set_locale(original)
	return true

func _check_unavailable_record(game: Node) -> bool:
	var corrupt := "{invalid"
	var file := FileAccess.open(_time_path, FileAccess.WRITE)
	file.store_string(corrupt)
	file.close()
	var completed := await _finish_challenge(game, false, 0)
	if not _check(completed > 0 and game.menu._run_note.text.contains(tr("Personal best could not be saved")) and FileAccess.get_file_as_string(_time_path) == corrupt, "不可读时保留旧文件并提示成绩未保存"):
		return false
	var missing_parent := _directory.path_join("missing/best.json")
	return _check(TimeTrial.record_clear(completed, missing_parent) == TimeTrial.Result.SAVE_FAILED and not FileAccess.file_exists(missing_parent), "磁盘写入失败应返回失败")
