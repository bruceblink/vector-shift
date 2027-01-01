extends "res://tests/assembly_station_smoke.gd"
## 校准舱：实际减速、重新冲击、动量开关、真实碰撞清场和完整路线。
const Station = preload("res://scripts/world/assembly_station.gd")
const Route = preload("res://scripts/world/laboratory_route.gd")
const Rewards = preload("res://scripts/equipment/station_rewards.gd")
const Reports = preload("res://scripts/core/playtest_report.gd")
var _contract_run := false

func _run() -> void:
	var rendered := OS.get_cmdline_user_args().has("--rendered")
	if rendered and not _check(DisplayServer.get_name() != "headless", "窗口专项必须实际渲染"):
		return
	if not rendered:
		if not await _check_precharge_bypass():
			return
		if not await _check_matrix():
			return
	var game := MAIN.instantiate()
	var path := "user://station-calibration-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	game.station_progress_path = path
	game.station_seed_override = _generated_seed()
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base: Dictionary = game.menu.preview_stats.duplicate()
	if not await _open_upgrade_menu(game, base) or not await _choose_calibration(game.upgrade_menu):
		return
	if not await _check_dispatch(game, Driver.Upgrade.IMPULSE, base):
		return
	if not _fresh(game.active_room):
		return
	# 在真实减速之后重试，必须清除校准资格且复现同一坐标。
	var old: Node = game.active_room
	var layout: Dictionary = old.get_meta("calibration_layout").duplicate()
	if not await _observe_brake(old):
		return
	for i in range(2):
		_click(game.retry_button.get_global_rect().get_center())
		await _frames(4)
	if not _check(not is_instance_valid(old) and game.retry_count == 2 and game.active_room.get_meta("calibration_layout") == layout, "重试后复现布局"):
		return
	if not _fresh(game.active_room) or not await _finish_dispatch(game, base, Driver.Upgrade.IMPULSE, Driver.Upgrade.CAPACITY):
		return
	if not await _check_report(game, "disabled"):
		return
	if not rendered:
		_contract_run = true
		if not await _open_upgrade_menu(game, base) or not await _choose_calibration(game.upgrade_menu):
			return
		var source: Node = game.upgrade_menu
		_click(source.risk_toggle.get_global_rect().get_center())
		await _ui_frames(4)
		_click(source.buttons[Driver.Upgrade.IMPULSE].get_global_rect().get_center())
		await _frames(4)
		var vector: Node = game.active_room.get_node("VectorSystem")
		if not _check(game._risk_eligible and is_equal_approx(vector.control_energy, float(vector.get_driver_stats().max_energy) * 0.5), "校准路线沿用契约半能量"):
			return
		var choice: Driver.Upgrade = Rewards.draw(game._reward_seed, Driver.Upgrade.IMPULSE, true)[2]
		if not await _finish_dispatch(game, base, Driver.Upgrade.IMPULSE, choice):
			return
		if not await _check_report(game, "fulfilled"):
			return
		_contract_run = false
		if not await _open_upgrade_menu(game, base) or not await _choose_calibration(game.upgrade_menu):
			return
		if not await _check_dispatch(game, Driver.Upgrade.IMPULSE, base) or not await _abandon_dispatch(game, selection):
			return
	var saved := ProgressStore.load_record(path)
	var clears := 1 if rendered else 2
	if not _check(saved.ok and saved.record.completed_runs == clears and saved.record.routes.calibration.completed_runs == clears and completion_count == clears and game._dispatch_route == Station.DispatchRoute.FREIGHT, "校准路线应更新独立统计且清除本轮路线"):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(_room_matches(game, 0, base) and not game.active_room.has_meta("calibration_layout"), "实验室保持隔离"):
		return
	game.queue_free()
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("CALIBRATION BAY ", clears, " full routes; retry, contract, report and persistence passed")
	quit(0)

func _generated_seed() -> int:
	for seed_value in range(4, 4096):
		if Rewards.draw(seed_value).has(Driver.Upgrade.IMPULSE) and Rewards.draw(seed_value, Driver.Upgrade.IMPULSE).has(Driver.Upgrade.CAPACITY):
			return seed_value
	return -1

func _choose_calibration(source: Control) -> bool:
	var selector: OptionButton = source.route_selector
	var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	if not _check(selector.item_count == 4 and selector.get_item_id(3) == Station.DispatchRoute.CALIBRATION and selector.selected == 0 and bounds.encloses(selector.get_global_rect()), "第四路线默认未选且完整显示"):
		return false
	# 验证实际本地化提示；中文窗口不能退回未翻译的英文。
	var chinese := TranslationServer.get_locale().begins_with("zh")
	var label := "制动校准舱 / 再加速" if chinese else "Brake calibration bay / Re-accelerate"
	var tip := "使货物减速，再次冲击，通过开关并击败守卫。" if chinese else "Brake the cargo, impulse it again, pass the switch and defeat the guard."
	if not _check(tr(selector.get_item_text(3)) == label and selector.get_popup().get_item_tooltip(3) == tip, "校准路线双语名称及提示"):
		return false
	selector.grab_focus()
	_key(KEY_ENTER)
	await _ui_frames()
	for i in range(3):
		_key(KEY_DOWN)
		await _ui_frames()
	_key(KEY_ENTER)
	await _ui_frames(4)
	return _check(source.selected_dispatch_route() == Station.DispatchRoute.CALIBRATION and not selector.get_popup().visible and selector.get_combined_minimum_size().x <= selector.size.x, "正常键盘选择制动校准舱")

func _fresh(room: Node) -> bool:
	var receiver: Node = room.get_node("MomentumSwitch")
	var objective: Node = room.get_node("CombatRoom")
	var gantry := room.get_child(0) as AssemblyStation
	return _check(objective.room_name == Station.CALIBRATION_BAY and objective.require_momentum_switch and not objective.room_is_cleared and objective.active_enemy_count == 1 and receiver.require_brake_recovery and not receiver.brake_observed and not receiver.recovery_observed and not receiver.is_activated and gantry._route_stage_state == Vector4i.ZERO, "新校准舱没有旧资格，面板显示初始状态")

func _observe_brake(room: Node) -> bool:
	var cargo: RigidBody2D = room.get_node("MassA")
	var receiver: Node = room.get_node("MomentumSwitch")
	var events: Array[Dictionary] = []
	room.get_node("BrakingField").braked.connect(func(body, before, after):
		if body == cargo:
			events.append({"before": before, "after": after}))
	_click(cargo.position)
	for i in range(50):
		if receiver.brake_observed:
			break
		await physics_frame
	await _ui_frames()
	var gantry := room.get_child(0) as AssemblyStation
	return _check(events.size() == 1 and is_equal_approx(events[0].after.length(), events[0].before.length() * 0.45) and not receiver.recovery_observed and not receiver.is_activated and gantry._route_stage_state == Vector4i(1, 0, 0, 0), "真实制动减速 55%，面板只标记减速")

func _clear_bay(room: Node) -> bool:
	if not _fresh(room) or not await _observe_brake(room):
		return false
	var cargo: RigidBody2D = room.get_node("MassA")
	var receiver: Node = room.get_node("MomentumSwitch")
	var objective: Node = room.get_node("CombatRoom")
	var guard_id: int = room.get_node("EnemyA").get_instance_id()
	var cargo_id := cargo.get_instance_id()
	var hits: Array[float] = []
	var activations: Array[Dictionary] = []
	receiver.activated.connect(func(body, momentum):
		activations.append({"id": body.get_instance_id(), "momentum": momentum, "boosted": receiver.recovery_observed}))
	room.get_node("CombatSystem").enemy_impact.connect(func(source, enemy, damage):
		if source.get_instance_id() == cargo_id and enemy.get_instance_id() == guard_id:
			hits.append(damage))
	_click(cargo.position)
	for i in range(120):
		if objective.room_is_cleared:
			break
		await physics_frame
	if not _check(activations.size() == 1 and activations[0].id == cargo_id and activations[0].boosted and activations[0].momentum >= 350.0, "指定货物再冲击并满足动量阈值"):
		return false
	await _ui_frames()
	var gantry := room.get_child(0) as AssemblyStation
	return _check(not hits.is_empty() and objective.room_is_cleared and not room.get_node("Player").is_disabled and gantry._route_stage_state == Vector4i.ONE, "联锁通过且真实碰撞清场，面板显示全部完成")

# 制动前预先叠加冲量，即使真实经过开关并击杀守卫，也不可替代制动后的冲击。
func _check_precharge_bypass() -> bool:
	var room := Route.create(1, Driver.new(), true, Station.DispatchRoute.CALIBRATION, Station.FreightEncounter.STANDARD, 0)
	root.add_child(room)
	await _frames(4)
	var cargo: RigidBody2D = room.get_node("MassA")
	var receiver: Node = room.get_node("MomentumSwitch")
	var objective: Node = room.get_node("CombatRoom")
	var entries: Array[float] = []
	receiver.body_entered.connect(func(body):
		if body == cargo:
			entries.append(body.linear_velocity.x))
	for i in range(4):
		_click(cargo.position)
	await _frames(120)
	var gantry := room.get_child(0) as AssemblyStation
	if not _check(entries.size() > 0 and entries[0] >= 350.0 and receiver.brake_observed and not receiver.recovery_observed and not receiver.is_activated and objective.active_enemy_count == 0 and not objective.room_is_cleared and gantry._route_stage_state == Vector4i(1, 0, 0, 0), "跳过再冲击时，足够速度与清敌均不能推进进度"):
		print("CALIBRATION BYPASS DEBUG entries=", entries, " brake=", receiver.brake_observed, " enemies=", objective.active_enemy_count)
		return false
	room.queue_free()
	await _ui_frames(3)
	return true

func _check_matrix() -> bool:
	var count := 0
	for drive in range(2):
		for vector_slot in range(3):
			for reaction in range(2):
				for power in range(3):
					var indices: Array[int] = [drive, vector_slot, reaction, power]
					var seed_value := 4 + count * 31
					var encounter := Station.encounter_for_seed(seed_value)
					var room := Route.create(1, Catalog.build(indices), true, Station.DispatchRoute.CALIBRATION, encounter, seed_value)
					var expected := Station.FreightLayout.generate(seed_value, false, true)
					if not _check(room != null and room.get_meta("calibration_layout") == expected and room.get_node("MomentumSwitch").position.x == expected.cargo_x + 220, "校准布局由种子确定"):
						return false
					room.get_node("VectorSystem").upgrade = Rewards.POOL[count % Rewards.POOL.size()]
					root.add_child(room)
					await _frames(4)
					if not await _clear_bay(room):
						print("CALIBRATION MATRIX FAILED ", indices, " seed=", seed_value)
						return false
					room.queue_free()
					await _ui_frames(3)
					count += 1
	print("CALIBRATION MATRIX ", count, "/36 actual physics paths")
	return _check(count == 36, "全部装备覆盖")

func _open_second_reward(game: Node, first: Driver.Upgrade) -> bool:
	var bay: Node = game.active_room
	if not await _clear_bay(bay):
		return false
	if not _check(game.completed_rooms == 2 and game.return_button != null, "联锁清场后才能领奖"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	var menu: Node = game.upgrade_menu
	return _check(not is_instance_valid(bay) and menu != null and menu.contract_earned == _contract_run and menu.offered_upgrades == Rewards.draw(game._reward_seed, first, _contract_run) and menu.route_selector == null, "沿用第二奖励及契约规则")

func _check_report(game: Node, contract: String) -> bool:
	var report: Dictionary = game.menu.get_station_report()
	if not _check(report.dispatch_route == "calibration" and report.freight_encounter == null and report.rooms[1].name == Station.CALIBRATION_BAY and report.contract == contract and report.progress_saved, "报告记录校准分支与契约"):
		return false
	var saved := Reports.save_station_local(report)
	if not _check(saved.ok, "校准分支报告可显式保存"):
		return false
	DirAccess.remove_absolute(saved.path)
	return true
