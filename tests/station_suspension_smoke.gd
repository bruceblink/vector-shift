extends "res://tests/station_risk_smoke.gd"
## 从真实工段离场，重建游戏实例恢复奖励界面，并完成首领结算。
const Suspension = preload("res://scripts/core/station_suspension.gd")
var _directory := "user://station-suspension-" + Crypto.new().generate_random_bytes(8).hex_encode()
var _suspension_file := _directory.path_join("checkpoint.json")
var _progress_file := _directory.path_join("progress.json")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_directory))
	var game := _create_game()
	await _ui_frames(4)
	if not _check(not game.menu.station_continue_button.visible and not game.menu.station_button.disabled and not FileAccess.file_exists(_suspension_file), "首次启动不创建暂存"):
		return
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base := Catalog.build(selection).snapshot()
	var seed_value := _seed_for_encounter(3)
	game.station_seed_override = seed_value
	if not await _open_upgrade_menu(game, base):
		return
	if not await _check_write_failure(game):
		return
	game = await _suspend_and_continue(game, 1, seed_value, selection)
	if game == null:
		return
	if not _check(game.upgrade_menu.route_selector != null and not game.upgrade_menu.contract_selected, "首项奖励恢复时允许选择路线与契约"):
		return
	if not await _abandon_upgrade_menu(game, selection):
		return
	_scenario = Trial.RELAY_SUCCESS
	if not await _start_contract(game, base, seed_value, true, true):
		return
	var first := Driver.Upgrade.EFFICIENCY
	var expected: Dictionary = game.active_room.get_node("VectorSystem").get_driver_stats()
	if not await _open_second_reward(game, first):
		return
	game = await _suspend_and_continue(game, 2, seed_value, selection)
	if game == null:
		return
	if not _check(game.upgrade_menu.contract_earned and game._risk_eligible and game._upgrade == first and game._dispatch_route == Station.DispatchRoute.RELAY and game.upgrade_menu.route_selector == null, "次项奖励恢复前序选择与超载资格"):
		return
	var final_choice: Driver.Upgrade = Rewards.draw(seed_value, first, true).back()
	if not await _choose_second_reward(game, first, final_choice, expected) or not await _defeat_warden(game):
		return
	var finish: Button = game.return_button
	_click(finish.get_global_rect().get_center())
	finish.pressed.emit()
	await _ui_frames(4)
	var progress := ProgressStore.load_record(_progress_file)
	var report: Dictionary = game.menu.get_station_report()
	if not _check(completion_count == 1 and progress.ok and progress.record.completed_runs == 1 and progress.record.routes.relay.completed_runs == 1 and not FileAccess.file_exists(_suspension_file), "恢复后通关只结算真实路线一次"):
		return
	var seconds := 0.0
	for row in report.rooms:
		seconds += row.seconds
	if not _check(is_equal_approx(seconds, report.simulation_seconds) and report.contract == "fulfilled" and report.selection == selection and report.seed == seed_value, "报告汇总恢复前后的工段"):
		return
	if not await _check_discard_and_laboratory(game, base):
		return
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_progress_file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_directory))
	print("STATION SUSPENSION both reward checkpoints, restart, contract, report, failed write, discard and laboratory passed")
	quit(0)

func _create_game() -> Node:
	var game := MAIN.instantiate()
	game.station_progress_path = _progress_file
	game.station_suspension_path = _suspension_file
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	return game

# 用不存在的父目录触发真实写入错误；保持同一奖励界面与选择。
func _check_write_failure(game: Node) -> bool:
	var reward: Node = game.upgrade_menu
	game.station_suspension_path = _directory.path_join("absent/checkpoint.json")
	_click(reward.suspend_button.get_global_rect().get_center())
	await _ui_frames(4)
	game.station_suspension_path = _suspension_file
	return _check(game.upgrade_menu == reward and not reward._suspension_error.text.is_empty() and not FileAccess.file_exists(_suspension_file), "写入失败要保留奖励界面并提示")

# 暂存后销毁整个游戏实例，避免读取同一内存对象冒充恢复。
func _suspend_and_continue(game: Node, count: int, seed_value: int, selection: Array[int]) -> Node:
	var reward: Node = game.upgrade_menu
	var choices: Array = reward.offered_upgrades.duplicate()
	var elapsed: float = game.elapsed_trial_seconds()
	_click(reward.suspend_button.get_global_rect().get_center())
	reward.suspend_requested.emit()
	await _ui_frames(4)
	if not _check(game.menu != null and game.active_room == null and game.upgrade_menu == null and FileAccess.file_exists(_suspension_file) and not FileAccess.file_exists(_progress_file), "暂存返回菜单且不结算通关"):
		return null
	game.queue_free()
	await _ui_frames(4)
	game = _create_game()
	await _ui_frames(4)
	if not _check(game.menu.station_continue_button.visible and game.menu.station_discard_button.visible and game.menu.station_button.disabled and not game.menu.start_button.disabled, "重启后应提供继续、丢弃和实验室"):
		return null
	var source: Node = game.menu
	_click(source.station_continue_button.get_global_rect().get_center())
	source.station_continue_requested.emit()
	await _ui_frames(4)
	if not _check(game.upgrade_menu != null and game.active_room == null and game.menu == null and not FileAccess.file_exists(_suspension_file) and game.completed_rooms == count and game._reward_seed == seed_value and game._selection == selection and game._reward_offer == choices and is_equal_approx(game.elapsed_trial_seconds(), elapsed), "继续应恢复相同奖励及累计数据，并移除已使用的暂存"):
		return null
	return game

# 损坏文件保留到显式确认丢弃。实验室入口始终独立于检查点。
func _check_discard_and_laboratory(game: Node, base: Dictionary) -> bool:
	if not await _check_remove_failure(game):
		return false
	var file := FileAccess.open(_suspension_file, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	game.queue_free()
	await _ui_frames(4)
	var sandbox := _create_game()
	await _ui_frames(4)
	if not _check(sandbox.menu.station_button.disabled and not sandbox.menu.station_continue_button.visible and not sandbox.menu.start_button.disabled and FileAccess.get_file_as_string(_suspension_file) == "{broken", "损坏暂存保留且不影响实验室入口"):
		return false
	var discard: Button = sandbox.menu.station_discard_button
	_click(discard.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(FileAccess.file_exists(_suspension_file) and discard.visible, "首次点击仅确认丢弃意图"):
		return false
	_click(discard.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(not FileAccess.file_exists(_suspension_file) and not sandbox.menu.station_button.disabled, "确认丢弃后允许开始新一轮"):
		return false
	for slot in range(4):
		if not await _choose(sandbox.menu, slot, [1, 2, 0, 1][slot]):
			return false
	_click(sandbox.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	var passed := _check(_room_matches(sandbox, 0, base) and sandbox._reward_seed == -1 and not sandbox._risk_contract, "实验室使用自己的装配和状态")
	sandbox.queue_free()
	return passed

# 暂存路径被目录占用时，丢弃应报告失败，不删除目录。
func _check_remove_failure(game: Node) -> bool:
	var absolute := ProjectSettings.globalize_path(_suspension_file)
	if not _check(DirAccess.make_dir_absolute(absolute) == OK, "创建目录占用暂存路径"):
		return false
	game.menu.set_station_suspension(Suspension.load_checkpoint(_suspension_file))
	for attempt in range(2):
		_click(game.menu.station_discard_button.get_global_rect().get_center())
		await _ui_frames(4)
	var passed := _check(DirAccess.dir_exists_absolute(absolute) and game.menu.station_discard_button.visible and game.menu._run_note.text == "Could not remove the saved run.", "移除失败应保留原目录及菜单状态")
	DirAccess.remove_absolute(absolute)
	return passed
