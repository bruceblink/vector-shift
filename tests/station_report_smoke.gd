extends "res://tests/station_risk_smoke.gd"
## 真实首领通关后生成独立报告、双语展示、显式保存和种子复用；保存进度失败仍如实报告。
const RunReport = preload("res://scripts/core/playtest_report.gd")
const AudioRelease = preload("res://scripts/audio/audio_release.gd")

func _run() -> void:
	var rendered := OS.get_cmdline_user_args().has("--rendered")
	if rendered and not _check(DisplayServer.get_name() != "headless", "窗口专项必须实际渲染"):
		return
	var game := MAIN.instantiate()
	var path := "user://station-report-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	game.station_progress_path = path
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base: Dictionary = game.menu.preview_stats.duplicate()
	var seed_value := _seed_for_encounter(3)
	var first := Driver.Upgrade.EFFICIENCY
	var scenarios := [Trial.RELAY_SUCCESS] if rendered else [Trial.RELAY_SUCCESS, Trial.RETRY, Trial.NORMAL]
	for scenario in scenarios:
		_scenario = scenario
		if not _check(not game.menu.station_report_button.visible or not game.menu.get_station_report().is_empty(), "报告入口不得展示空报告"):
			return
		if not await _start_contract(game, base, seed_value, scenario != Trial.NORMAL, scenario == Trial.RELAY_SUCCESS):
			return
		if scenario == Trial.RETRY and not await _retry_contract(game, base):
			return
		var earned: bool = scenario == Trial.RELAY_SUCCESS
		var choice: Driver.Upgrade = Rewards.draw(seed_value, first, earned).back()
		if scenario == Trial.NORMAL:
			if not await _finish_with_failed_progress(game, first, choice):
				return
		elif not await _finish_dispatch(game, base, first, choice):
			return
		if not await _check_completed_report(game, seed_value, first, choice, scenario, base, selection):
			return
		if not _check(game.menu.seed_input.text == str(seed_value) and not game.menu.station_button.disabled and game.active_room == null, "复用只填种子、不启动"):
			return
	# 放弃下一轮时必须销毁旧报告，不能再次保存上轮报告或更改进度。
	if not await _open_upgrade_menu(game, base):
		return
	if not await _abandon_upgrade_menu(game, selection):
		return
	if not _check(game.menu.get_station_report().is_empty() and not game.menu.station_report_button.visible, "放弃后不得残留上轮报告"):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(_room_matches(game, 0, base) and game._reward_seed == -1, "实验室独立于报告和种子"):
		return
	# 实窗的混音线程可能在游戏实例销毁后短暂持有实验室音源。
	var audio: Node = game.active_room.get_node_or_null("RoomSfx")
	var references: Array[WeakRef] = []
	if audio != null:
		references = AudioRelease.capture(audio)
	game.queue_free()
	await process_frame
	if not _check(await AudioRelease.wait_for_release(self, references), "报告专项退出前应释放实验室音频"):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("STATION REPORT ", scenarios.size(), " actual clears; snapshot, bilingual dialog, explicit JSON and seed reuse passed")
	quit(0)

# 在最后一间真实清场后故意损坏隔离进度文件，检查报告与持久化结果独立。
func _finish_with_failed_progress(game: Node, first: Driver.Upgrade, choice: Driver.Upgrade) -> bool:
	var expected: Dictionary = game.active_room.get_node("VectorSystem").get_driver_stats()
	if not await _open_second_reward(game, first):
		return false
	if not await _choose_second_reward(game, first, choice, expected):
		return false
	if not await _defeat_warden(game):
		return false
	var file := FileAccess.open(game.station_progress_path, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	return _check(game.menu != null and not game.menu._station_progress.ok and FileAccess.get_file_as_string(game.station_progress_path) == "{broken", "进度损坏必须保留，不能冒充已保存")

func _check_completed_report(game: Node, seed_value: int, first: Driver.Upgrade, choice: Driver.Upgrade, scenario: int, base: Dictionary, selection: Array[int]) -> bool:
	var menu: Control = game.menu
	var report: Dictionary = menu.get_station_report()
	var relay: bool = scenario == Trial.RELAY_SUCCESS
	var contract := "fulfilled" if relay else ("failed" if scenario == Trial.RETRY else "disabled")
	if not _check(menu.station_report_button.visible and not menu.report_button.visible and menu.get_playtest_report().is_empty() and menu.get_trial_report().is_empty(), "三工段报告与旧实验室报告隔离"):
		return false
	if not _check(report.kind == "station" and report.schema == 1 and report.seed == seed_value and report.dispatch_route == ("relay" if relay else "freight") and report.freight_encounter == (null if relay else "mixed_brake") and report.contract == contract and report.progress_saved == (scenario != Trial.NORMAL), "报告记录真实路线、遭遇、契约及保存结果"):
		return false
	if not report.progress_saved and not _check(menu._recent_unlocks.is_empty(), "保存失败不得显示新模块解锁"):
		return false
	var expected_driver := Catalog.build(selection).snapshot(first, choice)
	if not _check(report.selection == selection and report.module_ids == ["drive_amplifier", "mass_coupler", "expanded_cell"] and report.driver == base and report.final_driver == expected_driver and report.upgrades == [String(Driver.Upgrade.keys()[first]).to_lower(), String(Driver.Upgrade.keys()[choice]).to_lower()], "报告记录原装配及两项强化顺序"):
		return false
	var seconds := 0.0
	var retries := 0
	var expected_names := [Station.BAYS[0], Station.RELAY_BAY if relay else Station.PATROL_BRAKE_BAY, Station.BAYS[2]]
	for i in range(3):
		var row: Dictionary = report.rooms[i]
		if not _check(row.room == i + 1 and row.name == expected_names[i] and row.seconds > 0.0 and row.hull > 0.0 and row.energy >= 0.0 and row.energy <= row.capacity, "报告必须采用真实离场工段名称、时间和资源"):
			return false
		seconds += row.seconds
		retries += row.retries
	if not _check(is_equal_approx(seconds, report.simulation_seconds) and is_equal_approx(seconds, game.elapsed_trial_seconds()) and retries == report.retries and retries == game.retry_count and report.wall_seconds >= report.paused_wall_seconds, "工段模拟时间和重试必须等于总计"):
		return false
	var original: Dictionary = menu.get_station_report()
	report.rooms[0].energy = -1
	if not await _choose(menu, 0, 0):
		return false
	if not _check(menu.get_station_report() == original, "修改返回数据或下一轮装配不得改变报告"):
		return false
	if not await _choose(menu, 0, selection[0]):
		return false
	return await _check_dialog_and_save(menu, original)

# 使用原生报告窗口按钮；仅显式保存后生成 JSON，复用种子不保存或启动。
func _check_dialog_and_save(menu: Control, report: Dictionary) -> bool:
	var before := _files()
	var previous := TranslationServer.get_locale()
	for locale in ["en", "zh_CN"]:
		TranslationServer.set_locale(locale)
		menu.set_station_progress(menu._station_progress)
		_click(menu.station_report_button.get_global_rect().get_center())
		await _ui_frames(4)
		var dialog: Window = menu._report_dialog
		var text := String(dialog.dialog_text)
		var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		if not _check(dialog.visible and bounds.encloses(Rect2(Vector2(dialog.position), Vector2(dialog.size))) and bounds.encloses(menu.station_report_button.get_global_rect()) and menu._reuse_seed_button.visible and not menu._report_save_button.disabled, "双语报告窗口及操作按钮不得越界"):
			return false
		if not _check(text.contains(str(report.seed)) and text.contains(tr(report.rooms[1].name)) and text.contains(tr("Station progress saved." if report.progress_saved else "Station progress not saved.")), "报告界面须反映路线、种子和保存结果"):
			return false
		if not _check(_files() == before, "查看报告不得自动写文件"):
			return false
		dialog.hide()
		await _ui_frames()
	TranslationServer.set_locale(previous)
	menu.set_station_progress(menu._station_progress)
	_click(menu.station_report_button.get_global_rect().get_center())
	await _ui_frames(4)
	_click_dialog(menu._report_dialog, menu._report_save_button)
	await _ui_frames(4)
	var created: Array[String] = []
	for file in _files():
		if file not in before:
			created.append(file)
	if not _check(created.size() == 1 and menu._save_ok, "显式保存只产生一份独立 JSON"):
		return false
	var path := RunReport.STATION_REPORT_DIRECTORY.path_join(created[0])
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not _check(saved is Dictionary and saved.kind == "station" and int(saved.seed) == report.seed and saved.upgrades == report.upgrades and saved.contract == report.contract and saved.progress_saved == report.progress_saved and saved.rooms.size() == 3 and is_equal_approx(saved.simulation_seconds, report.simulation_seconds), "保存文件应反映真实通关快照"):
		return false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var incomplete := report.duplicate(true)
	incomplete.erase("seed")
	if not _check(not RunReport.save_local(report).ok and not RunReport.save_station_local({}).ok and not RunReport.save_station_local(incomplete).ok and not RunReport.save_station_local(report, "user://../bad").ok, "禁止跨类型保存、不完整报告和非法目录"):
		return false
	_click_dialog(menu._report_dialog, menu._reuse_seed_button)
	await _ui_frames(4)
	return _check(not menu._report_dialog.visible and menu.selected_station_seed() == report.seed and _files() == before, "复用种子不能产生报告写入")

func _click_dialog(dialog: Window, button: Button) -> void:
	var point := button.get_global_rect().get_center()
	if dialog.is_embedded():
		_click(Vector2(dialog.position) + point)
	else:
		for press in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = press
			event.position = point
			event.global_position = point
			dialog.push_input(event, true)

func _files() -> Array[String]:
	var result: Array[String] = []
	var dir := DirAccess.open(RunReport.STATION_REPORT_DIRECTORY)
	if dir != null:
		for file in dir.get_files():
			if file.ends_with(".json"):
				result.append(file)
	return result
