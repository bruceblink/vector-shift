extends "res://tests/loadout_menu_smoke.gd"
## 用正常输入检查工段间强化、重试、放弃、完成和实验室隔离。
const Driver = preload("res://scripts/equipment/vector_driver.gd")
# 种子 0 保留旧三项的全部六条路径，随机池另有完整专项。
const LEGACY_REWARD_SEED := 0

func _run() -> void:
	var game := MAIN.instantiate()
	game.station_seed_override = LEGACY_REWARD_SEED
	var progress_path := "user://station-route-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	game.station_progress_path = progress_path
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	# 增幅器、重载耦合器和扩容电芯都改变基准值，可检测模块和强化的结算顺序。
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base: Dictionary = game.menu.preview_stats.duplicate()
	if not await _open_upgrade_menu(game, base):
		return
	if not await _abandon_upgrade_menu(game, selection):
		return
	if not _check(not FileAccess.file_exists(progress_path), "强化菜单放弃不得创建通关记录"):
		return
	if not await _check_reward_abandons(game, base, selection):
		return
	var choices := [Driver.Upgrade.IMPULSE, Driver.Upgrade.RANGE, Driver.Upgrade.CAPACITY]
	for choice in choices:
		for followup in choices:
			if choice == followup:
				continue
			if not await _open_upgrade_menu(game, base):
				return
			if not await _check_dispatch(game, choice, base):
				return
			if not await _finish_dispatch(game, base, choice, followup):
				return
	if not _check(completion_count == 6, "六条有序奖励路径应各产生一次完成信号"):
		return
	var saved := ProgressStore.load_record(progress_path)
	if not _check(saved.ok and saved.record.completed_runs == 6 and saved.record.last_retries == 2 and saved.record.best_simulation_ms > 0, "六次首领通关应只保存六次，记录真实重试和用时"):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(_room_matches(game, 0, base) and game.active_room.get_node("CombatRoom").require_training, "实验室应以原装配进入四房间教学"):
		return
	game.queue_free()
	await _ui_frames()
	var restarted := MAIN.instantiate()
	restarted.station_progress_path = progress_path
	root.add_child(restarted)
	await _ui_frames(4)
	if not _check(restarted.menu._station_progress.ok and restarted.menu._station_progress.record == saved.record and restarted.menu.preview_stats == Catalog.build([0, 0, 0, 0]).snapshot(), "重新启动应读取记录但不保留本轮强化或旧装配"):
		return
	var previous_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	restarted.menu.set_station_progress(saved)
	if not _check(restarted.menu._station_progress_label.text.contains("通关 6 次"), "本地进度需支持中文界面"):
		return
	TranslationServer.set_locale(previous_locale)
	restarted.queue_free()
	await _ui_frames()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(progress_path))
	print("Assembly station six ordered reward paths, retry, abandon, completion and lab isolation passed")
	quit(0)

# 每轮从装配菜单恢复供电，核对前一轮强化已清除且开关无法绕过。
func _open_upgrade_menu(game: Node, base: Dictionary) -> bool:
	_click(game.menu.station_button.get_global_rect().get_center())
	await _frames(4)
	var receiving: Node = game.active_room
	if not _check(_room_matches_station(game, 0, base), "收料区必须使用未强化的原装配"):
		return false
	_click(receiving.get_node("MassA").position)
	await _frames(100)
	if not _check(receiving.get_node("MomentumSwitch").is_activated and game.return_button != null, "配重必须经真实物理接触恢复供电"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(not is_instance_valid(receiving) and game.active_room == null and game.upgrade_menu != null, "强化选择期间应释放收料区"):
		return false
	return _check(game.upgrade_menu.buttons.size() == 3 and game.completed_rooms == 1 and game._upgrade == Driver.Upgrade.NONE and game._followup_upgrade == Driver.Upgrade.NONE, "通电后应提供三个强化选项且不得继承上一轮奖励")

# 装配站有三个工段，每次进入和重试都应从当前容量满能量开始。
func _room_matches_station(game: Node, index: int, expected: Dictionary) -> bool:
	if not is_instance_valid(game.active_room) or game.room_index != index or game.return_button != null:
		return false
	var vector: Node = game.active_room.get_node("VectorSystem")
	var objective: Node = game.active_room.get_node("CombatRoom")
	return objective.room_number == index + 1 and objective.room_total == 3 and game.completed_rooms == index and vector.get_driver_stats() == expected and is_equal_approx(vector.control_energy, expected.max_energy)

# 选择时不计入物理耗时，连续两次点击才放弃本轮。
func _abandon_upgrade_menu(game: Node, selection: Array[int]) -> bool:
	var upgrade_menu: Node = game.upgrade_menu
	var elapsed: float = game.elapsed_trial_seconds()
	await _frames(90)
	if not _check(is_equal_approx(game.elapsed_trial_seconds(), elapsed), "等待强化选择时应暂停计时"):
		return false
	_click(upgrade_menu.abandon_button.get_global_rect().get_center())
	await _ui_frames()
	if not _check(game.upgrade_menu == upgrade_menu and game.menu == null, "第一次点击放弃应等待确认"):
		return false
	_click(upgrade_menu.abandon_button.get_global_rect().get_center())
	await _ui_frames(4)
	return _check(game.upgrade_menu == null and game.menu != null and game.menu.selected_indices() == selection and game.completed_rooms == 0, "放弃应清除进度并保留装配")

# 用所选模块对应的已知数值检查每种强化，重试后仍只应用一次。
func _check_dispatch(game: Node, choice: Driver.Upgrade, base: Dictionary) -> bool:
	var expected := base.duplicate()
	match choice:
		Driver.Upgrade.IMPULSE:
			expected.impulse_strength = 656.25
		Driver.Upgrade.RANGE:
			expected.max_distance = 436.0
		Driver.Upgrade.CAPACITY:
			expected.max_energy = 180.0
		Driver.Upgrade.EFFICIENCY:
			expected.redirect_cost_scale *= 0.8
	var source: Node = game.upgrade_menu
	source.upgrade_selected.emit(Driver.Upgrade.NONE)
	if not _check(game.upgrade_menu == source and not game._transition_pending, "首项拒绝空奖励"):
		return false
	var button: Button = source.buttons[choice]
	_click(button.get_global_rect().get_center())
	source.upgrade_selected.emit(choice)
	await _frames(4)
	if not _check(game.upgrade_menu == null and _room_matches_station(game, 1, expected), "装运区只能应用所选强化"):
		return false
	var dispatch: Node = game.active_room
	for i in range(2):
		_click(game.retry_button.get_global_rect().get_center())
		await _frames(4)
	if not _check(not is_instance_valid(dispatch) and game.retry_count == 1 and game.completed_rooms == 1, "重试只重建装运区"):
		return false
	return _check(_room_matches_station(game, 1, expected), "重试应保留强化且不得叠加")

# 从强化后的装运区放弃，下一轮重新检查收料区参数。
func _abandon_dispatch(game: Node, selection: Array[int]) -> bool:
	for i in range(2):
		_click(game.abort_button.get_global_rect().get_center())
		await _ui_frames(4)
	if not _check(game.active_room == null and game.menu != null and game.menu.selected_indices() == selection, "放弃应回到原装配"):
		return false
	var loaded := ProgressStore.load_record(game.station_progress_path)
	return _check(game.completed_rooms == 0 and game.retry_count == 0 and game._upgrade == Driver.Upgrade.NONE and game._followup_upgrade == Driver.Upgrade.NONE and loaded.ok and loaded.record.completed_runs == completion_count, "放弃应清除工段进度、重试和两项奖励，不改变已完成记录")

# 保留第一项奖励后放弃、第二奖励菜单放弃及进入首领房后的放弃路径。
func _check_reward_abandons(game: Node, base: Dictionary, selection: Array[int]) -> bool:
	if not await _open_upgrade_menu(game, base) or not await _check_dispatch(game, Driver.Upgrade.RANGE, base):
		return false
	if not await _abandon_dispatch(game, selection):
		return false
	if not await _open_upgrade_menu(game, base) or not await _check_dispatch(game, Driver.Upgrade.CAPACITY, base):
		return false
	if not await _open_second_reward(game, Driver.Upgrade.CAPACITY):
		return false
	if not await _abandon_upgrade_menu(game, selection):
		return false
	if not _check(game._upgrade == Driver.Upgrade.NONE and game._followup_upgrade == Driver.Upgrade.NONE and not FileAccess.file_exists(game.station_progress_path), "第二奖励菜单放弃不得保存或保留强化"):
		return false
	if not await _open_upgrade_menu(game, base) or not await _check_dispatch(game, Driver.Upgrade.RANGE, base):
		return false
	var expected: Dictionary = game.active_room.get_node("VectorSystem").get_driver_stats()
	if not await _open_second_reward(game, Driver.Upgrade.RANGE):
		return false
	if not await _choose_second_reward(game, Driver.Upgrade.RANGE, Driver.Upgrade.IMPULSE, expected):
		return false
	return await _abandon_dispatch(game, selection)

# 清场必须来自实际货物碰撞；奖励菜单不保留战斗房间或计入模拟时间。
func _open_second_reward(game: Node, first: Driver.Upgrade) -> bool:
	var dispatch: Node = game.active_room
	var freight := dispatch.get_node("MassA") as RigidBody2D
	_click(freight.position)
	await _frames(3)
	_click(freight.position)
	await _frames(90)
	if not _check(game.return_button != null and game.completed_rooms == 2, "装运区必须由碰撞清场"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	var source: Node = game.upgrade_menu
	if not _check(not is_instance_valid(dispatch) and game.active_room == null and source != null and source.buttons.size() == 2 and not source.buttons.has(first) and source.first_upgrade == first, "第二奖励只提供未选择的两项"):
		return false
	var elapsed: float = game.elapsed_trial_seconds()
	await _frames(90)
	source.upgrade_selected.emit(first)
	source.upgrade_selected.emit(Driver.Upgrade.NONE)
	await _ui_frames(4)
	return _check(game.upgrade_menu == source and not game._transition_pending and game._followup_upgrade == Driver.Upgrade.NONE and is_equal_approx(game.elapsed_trial_seconds(), elapsed) and ProgressStore.load_record(game.station_progress_path).record.completed_runs == completion_count, "第二奖励禁止重复、空选择和提前结算，等待不计时")

# 独立计算新增参数并核对真实按钮预览，快速重复输入只结算一次。
func _choose_second_reward(game: Node, first: Driver.Upgrade, choice: Driver.Upgrade, expected: Dictionary) -> bool:
	var source: Node = game.upgrade_menu
	var key := ""
	match choice:
		Driver.Upgrade.IMPULSE:
			key = "impulse_strength"
		Driver.Upgrade.RANGE:
			key = "max_distance"
		Driver.Upgrade.CAPACITY:
			key = "max_energy"
		Driver.Upgrade.EFFICIENCY:
			key = "redirect_cost_scale"
	var before := float(expected[key])
	match choice:
		Driver.Upgrade.IMPULSE:
			expected[key] *= 1.25
		Driver.Upgrade.RANGE:
			expected[key] += 100.0
		Driver.Upgrade.CAPACITY:
			expected[key] += 40.0
		Driver.Upgrade.EFFICIENCY:
			expected[key] *= 0.8
	var decimals := 5 if choice == Driver.Upgrade.EFFICIENCY else 2
	var preview := "%s  →  %s" % [String.num(before, decimals), String.num(expected[key], decimals)]
	if choice == Driver.Upgrade.RANGE:
		preview += " px"
	if not _check(source.previews[choice].text == preview, "第二奖励预览必须反映已选强化"):
		return false
	_click(source.buttons[choice].get_global_rect().get_center())
	source.upgrade_selected.emit(choice)
	await _ui_frames(4)
	return _check(not is_instance_valid(source) and game.upgrade_menu == null and game._upgrade == first and game._followup_upgrade == choice and _room_matches_station(game, 2, expected), "两项强化必须在首领房各生效一次")

# 通过实际奖励选择和真实折轨击败起重机守卫。
func _finish_dispatch(game: Node, base: Dictionary, first: Driver.Upgrade, followup: Driver.Upgrade) -> bool:
	var expected: Dictionary = game.active_room.get_node("VectorSystem").get_driver_stats()
	if not await _open_second_reward(game, first):
		return false
	if not await _choose_second_reward(game, first, followup, expected):
		return false
	if not await _check_warden_room(game, 2, expected):
		return false
	if not await _damage_warden_and_retry(game, expected):
		return false
	if not await _defeat_warden(game):
		return false
	var final_room: Node = game.active_room
	var player: Node = final_room.get_node("Player")
	if not _check(final_room.get_node("CombatRoom").room_is_cleared and game.completed_rooms == 3 and game.return_button != null and not player.is_disabled and get_nodes_in_group("guard_projectiles").is_empty(), "核心被真实回击击败后应存活、清理余弹并完成第三工段"):
		return false
	var before := ProgressStore.load_record(game.station_progress_path)
	if not _check(before.ok and before.record.completed_runs == completion_count, "仅击败首领但未确认结束不写入记录"):
		return false
	var seed_before: int = game._reward_seed
	var route_before: int = game._dispatch_route
	var room_name: String = game._room_results[1].name
	var finish_point: Vector2 = game.return_button.get_global_rect().get_center()
	_click(finish_point)
	_click(finish_point)
	await _ui_frames(4)
	var after := ProgressStore.load_record(game.station_progress_path)
	if not _check(after.ok and after.record.completed_runs == before.record.completed_runs + 1, "重复完成输入也只能结算一次"):
		return false
	# 所有继承本流程的路线回归均检查独立报告来自真实完成房间。
	var station_report: Dictionary = game.menu.get_station_report()
	if not _check(station_report.kind == "station" and station_report.seed == seed_before and station_report.dispatch_route == String(AssemblyStation.DispatchRoute.keys()[route_before]).to_lower() and station_report.rooms.size() == 3 and station_report.rooms[1].name == room_name and station_report.progress_saved and game.menu.station_report_button.visible, "三条分支完成报告必须记录真实路线"):
		return false
	# 同一结算更新实际路线的次数和最佳用时，其他路线保持原值。
	var route_id: String = station_report.dispatch_route
	var previous_route: Dictionary = before.record.routes[route_id]
	var current_route: Dictionary = after.record.routes[route_id]
	var elapsed_ms := roundi(float(station_report.simulation_seconds) * 1000.0)
	var expected_best := elapsed_ms if previous_route.completed_runs == 0 else mini(previous_route.best_simulation_ms, elapsed_ms)
	if not _check(current_route.completed_runs == previous_route.completed_runs + 1 and current_route.best_simulation_ms == expected_best, "真实结算更新当前路线一次"):
		return false
	for other in after.record.routes:
		if other != route_id and not _check(after.record.routes[other] == before.record.routes[other], "结算不能修改其他路线统计"):
			return false
	# 实际首领通关后，新菜单立即反映本轮解锁，不必重启。
	var precision: Array[int] = [0, 1, 0, 0]
	var reaction: Array[int] = [0, 0, 1, 0]
	var reserve: Array[int] = [0, 0, 0, 2]
	var unlocks = preload("res://scripts/equipment/station_unlocks.gd")
	if not _check(game.menu._station_progress.record.completed_runs == after.record.completed_runs and unlocks.allows(precision, game.menu._station_progress) and unlocks.allows(reaction, game.menu._station_progress) == (after.record.completed_runs >= 2) and unlocks.allows(reserve, game.menu._station_progress) == (after.record.completed_runs >= 3), "实际通关只能按已保存里程碑解锁"):
		return false
	var newly_unlocked := ["Precision Lens", "Kinetic Reclaimer", "Reserve Cell"]
	var clears: int = after.record.completed_runs
	if not _check(game.menu._recent_unlocks == PackedStringArray([newly_unlocked[clears - 1]]) if clears <= 3 else game.menu._recent_unlocks.is_empty(), "真实结算只在跨过里程碑时标记新模块"):
		return false
	if not _check(not is_instance_valid(final_room) and game.active_room == null and game.menu != null and game.menu._run_note.text.contains("STATION ONLINE") and get_nodes_in_group("guard_projectiles").is_empty(), "第三工段完成后应清理房间并返回装配菜单"):
		return false
	return _check(game._upgrade == Driver.Upgrade.NONE and game._followup_upgrade == Driver.Upgrade.NONE and game.menu.preview_stats == base and game.menu.get_playtest_report().is_empty() and not game.menu.report_button.visible, "通关应恢复原装配、清除双强化并隐藏实验室报告")

# 首领房固定在桁架上，同时使用两项奖励形成的强化快照。
func _check_warden_room(game: Node, index: int, expected: Dictionary) -> bool:
	if not _check(_room_matches_station(game, index, expected), "清场装运区后必须进入第三工段并保留强化"):
		return false
	var room: Node = game.active_room
	var warden := room.get_node_or_null("GantryWarden") as RigidBody2D
	if not _check(warden != null and warden.get_parent() == room and warden.freeze and warden.position.is_equal_approx(Vector2(740, 410)) and warden.max_health == 40.0 and is_equal_approx(warden.health, warden.max_health), "第三工段应放置满血固定首领"):
		return false
	return _check(get_nodes_in_group("guard_projectiles").is_empty(), "首领房间不得保留旧弹体")

# 先打掉一层，再验证第二阶段连发预警可暂停，最后确认重试不丢进度。
func _damage_warden_and_retry(game: Node, expected: Dictionary) -> bool:
	var room: Node = game.active_room
	var warden: RigidBody2D = room.get_node("GantryWarden")
	var impacts := _observe_warden_impacts(room, warden)
	for i in range(30):
		if warden.attack_state == warden.AttackState.WINDUP:
			break
		await physics_frame
	if not _check(warden.attack_state == warden.AttackState.WINDUP, "首领必须先发出瞄准预警"):
		return false
	_key(KEY_P)
	await _ui_frames()
	var warning: float = warden.attack_remaining
	await _frames(70)
	if not _check(paused and is_equal_approx(warden.attack_remaining, warning) and warden.attacks_launched == 0, "暂停必须冻结首领预警和发射计数"):
		return false
	_key(KEY_P)
	await _ui_frames()
	if not await _wait_warden_launch(warden, 1):
		return false
	var orb := await _find_warden_orb(room.get_node("Player"))
	if not _check(orb != null and is_equal_approx(orb.mass, 0.4) and is_equal_approx(orb.linear_velocity.length(), 260.0), "首领必须发射质量 0.4、初速 260 的能量球"):
		return false
	if not await _return_warden_orb(game, warden, impacts):
		return false
	for i in range(300):
		if warden.attacks_launched == 2 and warden.attack_state == warden.AttackState.WINDUP:
			break
		await physics_frame
	if not _check(impacts.size() == 1 and is_equal_approx(float(impacts[0].damage), 20.0) and warden.attacks_launched == 2 and warden.attack_state == warden.AttackState.WINDUP, "首领受一次真实 20 点伤害后必须进入半血双发预警"):
		return false
	return await _pause_double_shot_and_retry(game, warden, expected)

# 在追发预警中暂停并核对冻结，再重试并检查前两房进度、强化和首领状态。
func _pause_double_shot_and_retry(game: Node, warden: RigidBody2D, expected: Dictionary) -> bool:
	var warning: float = warden.attack_remaining
	var shots_before: int = get_nodes_in_group("guard_projectiles").size()
	_key(KEY_P)
	await _ui_frames()
	await _frames(70)
	if not _check(paused and is_equal_approx(warden.attack_remaining, warning) and warden.attacks_launched == 2 and get_nodes_in_group("guard_projectiles").size() == shots_before, "第二阶段追发预警暂停后不得推进或生成弹体"):
		return false
	_key(KEY_P)
	await _ui_frames()
	if not await _wait_warden_launch(warden, 3):
		return false
	if not _check(get_nodes_in_group("guard_projectiles").size() == 2, "第二阶段必须实际发出第二枚弹体"):
		return false
	var old_room: Node = game.active_room
	var old_warden := warden
	var retries_before: int = game.retry_count
	for i in range(2):
		_click(game.retry_button.get_global_rect().get_center())
		await _ui_frames(4)
	await _ui_frames(4)
	if not _check(not is_instance_valid(old_room) and game.retry_count == retries_before + 1 and game.completed_rooms == 2 and game.room_index == 2 and _room_matches_station(game, 2, expected), "首领受损后重试必须保留前两房、重试记录和强化"):
		return false
	var fresh := game.active_room.get_node("GantryWarden") as RigidBody2D
	return _check(not is_instance_valid(old_warden) and fresh.health == fresh.max_health and fresh.attacks_launched == 0 and get_nodes_in_group("guard_projectiles").is_empty(), "重试必须重置首领并清除上一房弹体")

# 返回原路上的弹体，核对实际折轨扣费和 Combat System 碰撞事件。
func _return_warden_orb(game: Node, warden: RigidBody2D, impacts: Array[Dictionary]) -> bool:
	var player: CharacterBody2D = game.active_room.get_node("Player")
	var orb := await _find_warden_orb(player)
	if not _check(orb != null and player.global_position.distance_to(orb.global_position) >= 200.0 and player.global_position.distance_to(orb.global_position) <= 290.0, "玩家原地应能在 200 到 290 像素距离锁定飞来的能量球"):
		return false
	var vector: Node = game.active_room.get_node("VectorSystem")
	var quote: Dictionary = vector.quote_redirect(orb, warden.global_position)
	if not _check(quote.reason == "READY" and float(quote.cost) > 0.0, "首领能量球必须有可支付的折轨报价"):
		return false
	var energy_before: float = vector.control_energy
	var orb_id: int = orb.get_instance_id()
	var previous_impacts := impacts.size()
	_mouse(MOUSE_BUTTON_RIGHT, true, orb.global_position)
	await _frames(2)
	if not _check(vector.lock_active and vector.locked_target == orb, "右键按住两帧必须锁定真实能量球"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, false, warden.global_position)
	await _frames(2)
	if not _check(vector.feedback == "REDIRECT APPLIED" and orb.player_controlled and is_equal_approx(energy_before - vector.control_energy, float(quote.cost)), "右键释放必须付费折返真实能量球"):
		return false
	for i in range(120):
		if impacts.size() > previous_impacts:
			break
		await physics_frame
	if not _check(impacts.size() == previous_impacts + 1, "折返的能量球必须真实命中首领"):
		return false
	var hit: Dictionary = impacts.back()
	return _check(int(hit.source_id) == orb_id and is_equal_approx(float(hit.damage), 20.0), "Combat System 必须记录该能量球造成的一层 20 点伤害")

# 只记录 Combat System 的真实首领碰撞，避免命中后再读取可能失效的首领。
func _observe_warden_impacts(room: Node, warden: RigidBody2D) -> Array[Dictionary]:
	var impacts: Array[Dictionary] = []
	room.get_node("CombatSystem").enemy_impact.connect(func(source, enemy, damage):
		if enemy == warden:
			impacts.append({"source_id": source.get_instance_id(), "damage": damage})
	)
	return impacts

# 等待实际弹体进入玩家可操作距离，不改写其位置或速度。
func _find_warden_orb(player: CharacterBody2D) -> RigidBody2D:
	for i in range(180):
		for node in get_nodes_in_group("guard_projectiles"):
			var orb := node as RigidBody2D
			var distance := player.global_position.distance_to(orb.global_position)
			if distance >= 200.0 and distance <= 290.0:
				return orb
		await physics_frame
	return null

# 等待首领的真实发射计数推进到指定数量。
func _wait_warden_launch(warden: RigidBody2D, count: int) -> bool:
	for i in range(360):
		if warden.attacks_launched >= count:
			return true
		await physics_frame
	return _check(false, "首领未在时限内发射预期能量球")

# 重试后的首领通过两次真实折轨受击，第二次命中应回收同房余弹。
func _defeat_warden(game: Node) -> bool:
	var warden: RigidBody2D = game.active_room.get_node("GantryWarden")
	var impacts := _observe_warden_impacts(game.active_room, warden)
	if not await _wait_warden_launch(warden, 1):
		return false
	if not await _return_warden_orb(game, warden, impacts):
		return false
	if not await _wait_warden_launch(warden, 2):
		return false
	if not await _impulse_returning_warden_orb(game, impacts):
		return false
	await _frames(3)
	return _check(not is_instance_valid(warden) and impacts.size() == 2 and is_equal_approx(float(impacts[1].damage), 20.0), "第二次真实碰撞应由左键冲击送回的能量球击败核心")

# 左键冲击后，以真实命中事件确认能量球击败核心。
func _impulse_returning_warden_orb(game: Node, impacts: Array[Dictionary]) -> bool:
	var player: CharacterBody2D = game.active_room.get_node("Player")
	var orb := await _find_warden_orb(player)
	if not _check(orb != null and player.global_position.distance_to(orb.global_position) >= 200.0 and player.global_position.distance_to(orb.global_position) <= 290.0, "第二阶段能量球应进入原地玩家的冲击距离"):
		return false
	var vector: Node = game.active_room.get_node("VectorSystem")
	var orb_id: int = orb.get_instance_id()
	var previous_impacts := impacts.size()
	_click(orb.global_position)
	await _frames(2)
	if not _check(vector.feedback == "IMPULSE APPLIED", "左键输入必须真实冲击能量球"):
		return false
	for i in range(90):
		if impacts.size() > previous_impacts:
			break
		await physics_frame
	if not _check(impacts.size() == previous_impacts + 1, "冲击弹体必须真实命中首领"):
		return false
	var hit: Dictionary = impacts.back()
	return _check(int(hit.source_id) == orb_id and is_equal_approx(float(hit.damage), 20.0), "冲击弹体必须造成最后一层 20 点伤害")
