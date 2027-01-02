extends Node
## 管理实验室与装配站的房间、工段间强化和整轮装配。
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Menu = preload("res://scripts/ui/loadout_menu.gd")
const Route = preload("res://scripts/world/laboratory_route.gd")
const Station = preload("res://scripts/world/assembly_station.gd")
const MENU_SCENE = preload("res://scenes/ui/loadout_menu.tscn")
const TrialPause = preload("res://scripts/ui/trial_pause.gd")
const UpgradeMenu = preload("res://scripts/ui/station_upgrade_menu.gd")
const Rewards = preload("res://scripts/equipment/station_rewards.gd")
const Report = preload("res://scripts/core/playtest_report.gd")
const Progress = preload("res://scripts/core/station_progress.gd")
const Suspension = preload("res://scripts/core/station_suspension.gd")
const Unlocks = preload("res://scripts/equipment/station_unlocks.gd")
const Catalog = preload("res://scripts/equipment/equipment_catalog.gd")
const AudioRelease = preload("res://scripts/audio/audio_release.gd")
const TimeTrial = preload("res://scripts/core/time_trial.gd")
const TrialClock = preload("res://scripts/ui/trial_clock.gd")
const SprintReview = preload("res://scripts/ui/sprint_review.gd")
const MIN_WINDOW_SIZE := Vector2i(1920, 1080)
enum RunMode { LABORATORY, STATION, TIME_TRIAL }

signal room_entered(index: int)
signal room_retried(index: int, retry_count: int)
signal route_completed

var menu: Menu
var upgrade_menu: UpgradeMenu
var active_room: Node
var return_button: Button
var abort_button: Button
var retry_button: Button
var pause_layer: TrialPause
var _abort_armed := false
var _retry_armed := false
var _trial_ticks := 0
var _trial_wall_start := 0
var _paused_wall_msec := 0
var _pause_started_msec := -1
var retry_count := 0
var _room_started_tick := 0
var _room_retry_base := 0
var _room_results: Array[Dictionary] = []
var room_index := -1
var completed_rooms := 0
var _selection: Array[int] = [0, 0, 0, 0]
var _run_driver: Driver
var _transition_pending := false
var _closing := false
var _run_mode := RunMode.LABORATORY
var _upgrade := Driver.Upgrade.NONE
var _followup_upgrade := Driver.Upgrade.NONE
var _dispatch_route := Station.DispatchRoute.FREIGHT
var _freight_encounter := Station.FreightEncounter.STANDARD
var _reward_seed := -1
# 契约只作用于第二工段；资格一旦失效，本轮不能恢复。
var _risk_contract := false
var _risk_eligible := false
# 固定种子可供开发复现；正常游戏每轮生成新种子，不写入存档。
var station_seed_override := -1
var _reward_offer: Array[Driver.Upgrade] = []
# 默认写入玩家本机数据目录；隔离测试在实例加入场景前指定独立文件。
var station_progress_path := Progress.PATH
var station_suspension_path := Suspension.PATH
var time_trial_path := TimeTrial.PATH
var sprint_path := TimeTrial.SPRINT_PATH
var intercept_path := TimeTrial.INTERCEPT_PATH
var _trial: TimeTrial
var _clock: TrialClock

func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(_request_close)
	# 保证试玩窗口始终满足 1080P 最低尺寸，逻辑视口仍由 project.godot 负责缩放。
	DisplayServer.window_set_min_size(MIN_WINDOW_SIZE)
	_show_menu()

# 在窗口事件处理完后再移除房间，避免在通知传播期间修改场景树。
func _request_close() -> void:
	if _closing:
		return
	_closing = true
	_close_game.call_deferred()

# 直接关闭窗口不结算通关。房间销毁会停止播放，混音线程可能仍短暂持有音源。
func _close_game() -> void:
	var tree := get_tree()
	if is_instance_valid(active_room):
		var audio := active_room.get_node_or_null("RoomSfx")
		var references: Array[WeakRef] = []
		if audio != null:
			references = AudioRelease.capture(audio)
		_dispose_room()
		if not await AudioRelease.wait_for_release(tree, references):
			push_warning("Room audio release timed out during shutdown.")
	tree.quit()

# 只统计实际房间内的物理步，不包含装配菜单等待时间。
func _physics_process(_delta: float) -> void:
	if is_instance_valid(active_room) and not _transition_pending:
		if _trial and is_instance_valid(return_button):
			return
		_trial_ticks += 1
		if _trial:
			_clock.set_time(elapsed_trial_seconds())

func elapsed_trial_seconds() -> float:
	return float(_trial_ticks) / float(Engine.physics_ticks_per_second)

func _on_pause_changed(paused: bool) -> void:
	var now := Time.get_ticks_msec()
	if paused:
		_pause_started_msec = now
	elif _pause_started_msec >= 0:
		_paused_wall_msec += now - _pause_started_msec
		_pause_started_msec = -1

func _show_menu() -> void:
	_trial = null
	_upgrade = Driver.Upgrade.NONE
	_followup_upgrade = Driver.Upgrade.NONE
	_dispatch_route = Station.DispatchRoute.FREIGHT
	_freight_encounter = Station.FreightEncounter.STANDARD
	_reward_seed = -1
	_risk_contract = false
	_risk_eligible = false
	_reward_offer.clear()
	menu = MENU_SCENE.instantiate() as Menu
	menu.initial_indices.assign(_selection)
	menu.start_requested.connect(_request_start)
	menu.station_requested.connect(_request_start.bind(RunMode.STATION))
	menu.time_trial_requested.connect(_request_time_trial)
	menu.station_continue_requested.connect(_continue_station.bind(menu))
	menu.station_discard_requested.connect(_discard_suspension.bind(menu))
	add_child(menu)
	menu.set_station_progress(Progress.load_record(station_progress_path))
	menu.set_station_suspension(Suspension.load_checkpoint(station_suspension_path))
	menu.set_time_trial_best(TimeTrial.best_time_ms(time_trial_path), TimeTrial.best_time_ms(sprint_path, true), TimeTrial.best_time_ms(intercept_path))

func _request_time_trial(course: TimeTrial.Course) -> void:
	if is_instance_valid(menu) and not _transition_pending:
		var paths := {TimeTrial.Course.CROSSFEED: time_trial_path, TimeTrial.Course.SPRINT: sprint_path, TimeTrial.Course.INTERCEPT: intercept_path}
		_trial = TimeTrial.new(course, paths[course])
		_request_start(Driver.new(), menu.selected_indices(), RunMode.TIME_TRIAL)

func _request_start(driver: Driver, indices: Array[int], mode: RunMode = RunMode.LABORATORY) -> void:
	if _transition_pending or not is_instance_valid(menu) or is_instance_valid(active_room) or driver == null or not driver.is_valid_loadout():
		return
	# 装配站入口重新读取种子和已保存记录；禁止旧菜单或信号绕过约束。
	var requested_seed := Rewards.RANDOM_SEED
	if mode == RunMode.STATION:
		var suspended := Suspension.load_checkpoint(station_suspension_path)
		if not suspended.ok or not suspended.checkpoint.is_empty():
			menu.reject_station_start(Progress.load_record(station_progress_path))
			menu.set_station_suspension(suspended)
			return
		requested_seed = menu.selected_station_seed()
		if requested_seed == Rewards.INVALID_SEED:
			menu.reject_station_start(Progress.load_record(station_progress_path))
			return
		var progress := Progress.load_record(station_progress_path)
		if not Unlocks.allows(indices, progress):
			if is_instance_valid(menu):
				menu.reject_station_start(progress)
			return
		# 以已校验目录重建装配，避免索引与传入 Resource 不一致。
		driver = Catalog.build(indices)
	_transition_pending = true
	_selection.assign(indices)
	_run_mode = mode
	if mode == RunMode.STATION:
		# 显式玩家输入优先；空输入保留开发测试覆盖及默认随机行为。
		_reward_seed = requested_seed
		if _reward_seed == Rewards.RANDOM_SEED:
			_reward_seed = station_seed_override if station_seed_override >= 0 and station_seed_override <= Rewards.MAX_SEED else Rewards.new_seed()
		_freight_encounter = Station.encounter_for_seed(_reward_seed)
	# 装配数据深复制，整轮试验不从共享 Resource 再读取外部修改。
	_run_driver = driver.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Driver
	completed_rooms = 0
	_trial_ticks = 0
	_trial_wall_start = Time.get_ticks_msec()
	_paused_wall_msec = 0
	_pause_started_msec = -1
	retry_count = 0
	_room_results.clear()
	_enter_room.call_deferred(0)

func _enter_room(index: int, retry: bool = false) -> void:
	var next_room: Node2D
	if _trial:
		next_room = _trial.create_room(_run_driver, index)
	else:
		next_room = Route.create(index, _run_driver, _run_mode == RunMode.STATION, _dispatch_route, _freight_encounter, _reward_seed)
	if next_room == null:
		_transition_pending = false
		if is_instance_valid(retry_button):
			retry_button.disabled = false
		if is_instance_valid(return_button):
			return_button.disabled = false
		if is_instance_valid(pause_layer):
			pause_layer.restore_after_failed_transition()
		# 选项已记录但未成功创建房间时，恢复选取阶段，避免卡死或重复生效。
		if is_instance_valid(upgrade_menu):
			if room_index == 0:
				_upgrade = Driver.Upgrade.NONE
				_dispatch_route = Station.DispatchRoute.FREIGHT
				_risk_contract = false
				_risk_eligible = false
			else:
				_followup_upgrade = Driver.Upgrade.NONE
		push_error("Invalid laboratory route room")
		return
	if is_instance_valid(menu):
		remove_child(menu)
		menu.queue_free()
		menu = null
	_close_upgrade_menu()
	_dispose_room()
	room_index = index
	if _trial and retry:
		_trial.splits.clear()
		_trial_ticks = 0
	if not retry:
		_room_started_tick = _trial_ticks
		_room_retry_base = retry_count
	active_room = next_room
	active_room.get_node("VectorSystem").upgrade = _upgrade
	active_room.get_node("VectorSystem").followup_upgrade = _followup_upgrade
	if _run_mode == RunMode.STATION and index == 1 and _risk_contract:
		# 重试仍以半能量开始，但不再具备奖励资格。
		if retry:
			_risk_eligible = false
		active_room.get_node("VectorSystem").initial_energy_fraction = Rewards.CONTRACT_ENERGY_FRACTION
		active_room.get_node("Player").health_changed.connect(_on_contract_health_changed.bind(active_room))
	var objective := active_room.get_node("CombatRoom")
	objective.room_cleared.connect(_show_return)
	add_child(active_room)
	if _trial:
		active_room.get_node("Interface/Footer").hide()
		_clock = TrialClock.new(_trial, index)
		active_room.get_node("Interface").add_child(_clock)
		_clock.set_time(elapsed_trial_seconds())
	if _upgrade != Driver.Upgrade.NONE:
		var footer: Label = active_room.get_node("Interface/Footer")
		var names := tr(UpgradeMenu.TITLES[_upgrade])
		if _followup_upgrade != Driver.Upgrade.NONE:
			names += " + " + tr(UpgradeMenu.TITLES[_followup_upgrade])
		footer.text = tr("UPGRADE  /  %s") % names
		footer.add_theme_color_override("font_color", Color("65DACE"))
	_update_contract_footer()
	_add_trial_buttons()
	pause_layer = TrialPause.new()
	pause_layer.location_name = active_room.location_name
	pause_layer.name = "TrialPause"
	pause_layer.pause_changed.connect(_on_pause_changed)
	active_room.add_child(pause_layer)
	_transition_pending = false
	if retry:
		completed_rooms = index
		retry_count += 1
		room_retried.emit(index, retry_count)
	room_entered.emit(index)

# 监听实际生命值变化，恢复生命或重试不能重新获得资格。
func _on_contract_health_changed(current: float, maximum: float, source: Node) -> void:
	if source != active_room or room_index != 1 or not _risk_contract or not _risk_eligible:
		return
	if current < maximum:
		_risk_eligible = false
		_update_contract_footer()

# 保留原强化名称，在现有底部状态区显示当前契约状态。
func _update_contract_footer() -> void:
	if not _risk_contract or room_index != 1 or not is_instance_valid(active_room):
		return
	var footer: Label = active_room.get_node("Interface/Footer")
	footer.text = tr("UPGRADE  /  %s") % tr(UpgradeMenu.TITLES[_upgrade]) + "  |  " + tr("CONTRACT ACTIVE" if _risk_eligible else "CONTRACT FAILED")

# 计时赛重开整轮。普通模式仅重试当前房间。
func _add_trial_buttons() -> void:
	abort_button = _trial_button("AbortTrial", 752, 206, "ABANDON TRIAL")
	abort_button.pressed.connect(_request_abort)
	retry_button = _trial_button("RetryRoom", 540, 200, _retry_caption())
	retry_button.pressed.connect(_request_retry)

func _retry_caption() -> String:
	return "RESTART SPRINT" if _trial and _trial.sprint else "RETRY ROOM"

func _trial_button(id: String, x: int, width: int, caption: String) -> Button:
	var button := Button.new()
	button.name = id
	button.focus_mode = Control.FOCUS_NONE
	button.text = caption
	button.position = Vector2(x, 642)
	button.size = Vector2(width, 44)
	active_room.get_node("Interface").add_child(button)
	return button

func _request_retry() -> void:
	if get_tree().paused or _transition_pending or not is_instance_valid(active_room) or not is_instance_valid(retry_button):
		return
	if active_room.get_node("CombatRoom").room_is_cleared:
		return
	_abort_armed = false
	abort_button.text = "ABANDON TRIAL"
	if not _retry_armed:
		_retry_armed = true
		retry_button.text = "CONFIRM RETRY"
		return
	_transition_pending = true
	pause_layer.disable_for_transition()
	retry_button.disabled = true
	_enter_room.call_deferred(0 if _trial else room_index, true)

func _request_abort() -> void:
	if get_tree().paused or _transition_pending or not is_instance_valid(active_room):
		return
	_retry_armed = false
	if is_instance_valid(retry_button):
		retry_button.text = _retry_caption()
	if not _abort_armed:
		_abort_armed = true
		abort_button.text = "CONFIRM ABANDON"
		return
	_transition_pending = true
	pause_layer.disable_for_transition()
	abort_button.disabled = true
	_abort_route.call_deferred()

func _abort_route(suspended: bool = false) -> void:
	_close_upgrade_menu()
	_dispose_room()
	completed_rooms = 0
	_trial_ticks = 0
	_trial_wall_start = 0
	_paused_wall_msec = 0
	_pause_started_msec = -1
	retry_count = 0
	_room_results.clear()
	room_index = -1
	_run_driver = null
	_show_menu()
	if not suspended:
		menu.set_abandoned_message()
	_transition_pending = false

func _show_return() -> void:
	if not is_instance_valid(active_room) or is_instance_valid(return_button):
		return
	completed_rooms = room_index + 1
	if _trial:
		_trial.splits.append(roundi(elapsed_trial_seconds() * 1000.0))
		_clock.show_split(_trial.splits.back())
	_retry_armed = false
	if is_instance_valid(retry_button):
		retry_button.hide()
		retry_button.disabled = true
	var final_room: bool = completed_rooms == active_room.get_node("CombatRoom").room_total
	return_button = _trial_button("AdvanceRoom", 970, 238, "FINISH / LOADOUT" if final_room else "NEXT ROOM  >")
	if _run_mode == RunMode.STATION and room_index == 0:
		return_button.text = "CHOOSE UPGRADE  >"
	elif _run_mode == RunMode.STATION and room_index == 1:
		return_button.text = "CHOOSE REWARD  >"
	return_button.pressed.connect(_request_return)

func _request_return() -> void:
	if get_tree().paused or _transition_pending or not is_instance_valid(active_room) or not is_instance_valid(return_button):
		return
	if not active_room.get_node("CombatRoom").room_is_cleared or active_room.get_node("Player").is_disabled:
		return
	_transition_pending = true
	pause_layer.disable_for_transition()
	return_button.disabled = true
	# 计时挑战使用清场时冻结的计时。连续路线在确认离开时记录工段。
	if not _trial:
		_record_room_result()
	if _run_mode == RunMode.STATION and room_index in [0, 1]:
		_open_upgrade_menu.call_deferred()
		return
	if room_index + 1 < active_room.get_node("CombatRoom").room_total:
		_enter_room.call_deferred(room_index + 1)
	else:
		_finish_route.call_deferred()

# 先销毁已清场工段；两个奖励菜单均与战斗输入和有效物理计时隔离。
func _open_upgrade_menu() -> void:
	# 在销毁房间前读取真实清场与存活状态；额外候选不能仅凭菜单状态生成。
	var contract_earned: bool = room_index == 1 and _risk_contract and _risk_eligible and is_instance_valid(active_room) and active_room.get_node("CombatRoom").room_is_cleared and not active_room.get_node("Player").is_disabled
	_dispose_room()
	_show_station_reward(contract_earned)

func _show_station_reward(contract_earned: bool) -> void:
	upgrade_menu = UpgradeMenu.new()
	upgrade_menu.driver = _run_driver
	upgrade_menu.first_upgrade = _upgrade
	# 只在已完成第二工段、玩家确认离开后结算；菜单只接收权威候选的副本。
	_reward_offer = Rewards.draw(_reward_seed, _upgrade, contract_earned)
	upgrade_menu.offered_upgrades.assign(_reward_offer)
	upgrade_menu.contract_selected = room_index == 1 and _risk_contract
	upgrade_menu.contract_earned = contract_earned
	upgrade_menu.run_seed = _reward_seed
	upgrade_menu.freight_encounter = _freight_encounter
	upgrade_menu.upgrade_selected.connect(_select_upgrade.bind(upgrade_menu))
	upgrade_menu.abandon_requested.connect(_abandon_upgrade.bind(upgrade_menu))
	upgrade_menu.suspend_requested.connect(_suspend_station.bind(upgrade_menu))
	add_child(upgrade_menu)
	_transition_pending = false

# 仅在奖励界面暂存，文件写入成功后才释放本轮内存状态。
func _suspend_station(source: UpgradeMenu) -> void:
	if _transition_pending or _run_mode != RunMode.STATION or not is_instance_valid(upgrade_menu) or source != upgrade_menu:
		return
	var modules: Array[String] = []
	for module in _run_driver.modules:
		modules.append(String(module.module_id))
	var checkpoint := {
		"schema": Suspension.SCHEMA, "module_ids": modules, "seed": _reward_seed,
		"route": String(Station.DispatchRoute.keys()[_dispatch_route]).to_lower(),
		"first_upgrade": String(Driver.Upgrade.keys()[_upgrade]).to_lower(),
		"contract_selected": _risk_contract, "contract_earned": room_index == 1 and _risk_contract and _risk_eligible,
		"trial_ticks": _trial_ticks, "wall_ms": Time.get_ticks_msec() - _trial_wall_start,
		"paused_ms": _paused_wall_msec, "rooms": _room_results,
	}
	var result := Suspension.save_checkpoint(checkpoint, station_suspension_path)
	if result != OK:
		print("装配站暂存写入失败，工段 ", completed_rooms, "，错误 ", error_string(result))
		source.show_suspension_error()
		return
	print("装配站试验已暂存，工段 ", completed_rooms)
	_transition_pending = true
	_abort_route.call_deferred(true)

# 恢复前核验当前装配权限。成功移除暂存后，从已保存的工段边界恢复计时与奖励。
func _continue_station(source: Menu) -> void:
	if _transition_pending or not is_instance_valid(menu) or menu != source:
		return
	var loaded := Suspension.load_checkpoint(station_suspension_path)
	if not loaded.ok or loaded.checkpoint.is_empty():
		menu.set_station_suspension(loaded)
		return
	var checkpoint: Dictionary = loaded.checkpoint
	if not Unlocks.allows(checkpoint.selection, Progress.load_record(station_progress_path)):
		menu.show_suspension_error("Saved loadout is locked.")
		return
	if Suspension.consume_checkpoint(station_suspension_path) != OK:
		menu.show_suspension_error("Could not remove the saved run.")
		return
	_transition_pending = true
	_resume_station.call_deferred(checkpoint)

func _resume_station(checkpoint: Dictionary) -> void:
	remove_child(menu)
	menu.queue_free()
	menu = null
	_run_mode = RunMode.STATION
	_selection.assign(checkpoint.selection)
	_run_driver = Catalog.build(_selection)
	_reward_seed = checkpoint.seed
	_freight_encounter = Station.encounter_for_seed(_reward_seed)
	_dispatch_route = checkpoint.route
	_upgrade = checkpoint.first_upgrade
	_risk_contract = checkpoint.contract_selected
	_risk_eligible = checkpoint.contract_earned
	_room_results.assign(checkpoint.rooms)
	completed_rooms = _room_results.size()
	room_index = completed_rooms - 1
	_trial_ticks = checkpoint.trial_ticks
	_trial_wall_start = Time.get_ticks_msec() - checkpoint.wall_ms
	_paused_wall_msec = checkpoint.paused_ms
	_pause_started_msec = -1
	retry_count = checkpoint.retry_count
	print("装配站试验已恢复，工段 ", completed_rooms)
	_show_station_reward(checkpoint.contract_earned)

func _discard_suspension(source: Menu) -> void:
	if _transition_pending or not is_instance_valid(menu) or menu != source:
		return
	if Suspension.consume_checkpoint(station_suspension_path) != OK:
		menu.show_suspension_error("Could not remove the saved run.")
		return
	menu.set_station_suspension(Suspension.load_checkpoint(station_suspension_path))

# 校验来源、工段和已选强化，重复信号不能再次领取或越过房间。
func _select_upgrade(choice: Driver.Upgrade, source: UpgradeMenu) -> void:
	if _transition_pending or _run_mode != RunMode.STATION or not is_instance_valid(upgrade_menu) or source != upgrade_menu or is_instance_valid(active_room):
		return
	if not Driver.is_upgrade_choice(choice) or not _reward_offer.has(choice) or completed_rooms != room_index + 1:
		return
	if room_index == 0 and _upgrade == Driver.Upgrade.NONE and _followup_upgrade == Driver.Upgrade.NONE:
		var branch := source.selected_dispatch_route()
		if not Station.is_valid_dispatch_route(branch):
			return
		_dispatch_route = branch
		_risk_contract = source.selected_risk_contract()
		_risk_eligible = _risk_contract
		_upgrade = choice
	elif room_index == 1 and Driver.is_upgrade_choice(_upgrade) and _followup_upgrade == Driver.Upgrade.NONE and choice != _upgrade:
		_followup_upgrade = choice
	else:
		return
	_transition_pending = true
	_enter_room.call_deferred(room_index + 1)

func _abandon_upgrade(source: UpgradeMenu) -> void:
	if not _transition_pending and is_instance_valid(upgrade_menu) and source == upgrade_menu:
		_transition_pending = true
		_abort_route.call_deferred()

func _close_upgrade_menu() -> void:
	if is_instance_valid(upgrade_menu):
		remove_child(upgrade_menu)
		upgrade_menu.queue_free()
		upgrade_menu = null
		_reward_offer.clear()

# 仅在玩家明确离开已完成房间时记录数值；不保留场景或目标引用。
# 耗时包含该房间的所有重试与清场后等待，暂停切换及菜单不计入。
func _record_room_result() -> void:
	var vector := active_room.get_node("VectorSystem")
	var player := active_room.get_node("Player")
	var combat := active_room.get_node("CombatSystem")
	var stats: Dictionary = vector.get_driver_stats()
	_room_results.append({
		"room": room_index + 1,
		"name": String(active_room.get_node("CombatRoom").room_name),
		"seconds": float(_trial_ticks - _room_started_tick) / float(Engine.physics_ticks_per_second),
		"retries": retry_count - _room_retry_base,
		"hull": float(player.health),
		"energy": float(vector.control_energy),
		"capacity": float(stats.max_energy),
		"reserve": float(vector.reserve_remaining),
		"chain": int(combat.chain_count),
	})

func _dispose_room() -> void:
	if is_instance_valid(active_room):
		remove_child(active_room)
		active_room.queue_free()
		active_room = null
	return_button = null
	abort_button = null
	retry_button = null
	pause_layer = null
	_clock = null
	_abort_armed = false
	_retry_armed = false

func _finish_route() -> void:
	if not is_instance_valid(active_room):
		return
	var report := {} if _trial else _completed_trial_report()
	# 只在玩家确认离开已完成的最后工段后结算，不保存中途重试或放弃。
	var progress := {}
	var milliseconds := roundi(elapsed_trial_seconds() * 1000.0)
	var time_trial_result := TimeTrial.Result.UNCHANGED
	var finished := _trial
	if _trial:
		time_trial_result = _trial.save()
	elif _run_mode == RunMode.STATION:
		var route_id := String(Station.DispatchRoute.keys()[_dispatch_route]).to_lower()
		progress = Progress.record_completion(milliseconds, retry_count, route_id, station_progress_path)
		_add_station_report_context(report, progress)
	_dispose_room()
	room_index = -1
	_run_driver = null
	_show_menu()
	if _run_mode == RunMode.TIME_TRIAL:
		menu.set_time_trial_result(milliseconds, time_trial_result, finished.course)
		if finished.sprint:
			menu.add_child(SprintReview.new(finished, time_trial_result, menu.sprint_button))
	elif _run_mode == RunMode.STATION:
		menu.set_station_complete(progress)
		menu.set_station_report(report)
	else:
		menu.set_completion_message(completed_rooms, elapsed_trial_seconds(), retry_count)
		menu.set_trial_report(_room_results)
		menu.set_playtest_report(report)
	_transition_pending = false
	route_completed.emit()

# 销毁整轮装配前捕获实验室报告，保留原四房间的数据格式。
func _completed_trial_report() -> Dictionary:
	var wall_seconds := maxf(0.0, float(Time.get_ticks_msec() - _trial_wall_start) / 1000.0)
	var module_ids: Array[String] = []
	for module in _run_driver.modules:
		module_ids.append(String(module.module_id))
	var report := Report.snapshot(_room_results, _selection, _run_driver.snapshot(), elapsed_trial_seconds(), wall_seconds, float(_paused_wall_msec) / 1000.0, retry_count)
	report["module_ids"] = module_ids
	return report

# 在清除本轮状态前附加实际完成路线；报告不参与进度或战斗结算。
func _add_station_report_context(report: Dictionary, progress: Dictionary) -> void:
	report["kind"] = "station"
	report["seed"] = _reward_seed
	report["dispatch_route"] = String(Station.DispatchRoute.keys()[_dispatch_route]).to_lower()
	report["freight_encounter"] = String(Station.FreightEncounter.keys()[_freight_encounter]).to_lower() if _dispatch_route == Station.DispatchRoute.FREIGHT else null
	report["upgrades"] = [String(Driver.Upgrade.keys()[_upgrade]).to_lower(), String(Driver.Upgrade.keys()[_followup_upgrade]).to_lower()]
	report["final_driver"] = _run_driver.snapshot(_upgrade, _followup_upgrade)
	report["contract"] = ("fulfilled" if _risk_eligible else "failed") if _risk_contract else "disabled"
	report["progress_saved"] = bool(progress.get("ok", false))
