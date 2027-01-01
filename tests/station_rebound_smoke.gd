extends "res://tests/assembly_station_smoke.gd"
## 反弹舱验证真实碰撞回流、未经反弹的开关拒绝、布局复现及通关。
const Station = preload("res://scripts/world/assembly_station.gd")
const Route = preload("res://scripts/world/laboratory_route.gd")
const Rewards = preload("res://scripts/equipment/station_rewards.gd")
const Layout = preload("res://scripts/world/rebound_layout.gd")
const UpgradeUI = preload("res://scripts/ui/station_upgrade_menu.gd")
var _contract_run := false

func _run() -> void:
	var rendered := OS.get_cmdline_user_args().has("--rendered")
	if rendered and not _check(DisplayServer.get_name() != "headless", "实际窗口专项不得使用无头后端"):
		return
	if not _check_layouts():
		return
	if not rendered:
		if not await _check_direct_bypass():
			return
		if not await _check_matrix():
			return
	var game := MAIN.instantiate()
	var path := "user://station-rebound-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	game.station_progress_path = path
	game.station_seed_override = _generated_seed()
	game.route_completed.connect(func(): completion_count += 1)
	var observed: Array[Dictionary] = []
	game.room_entered.connect(func(index):
		if index == 1 and game.active_room.has_meta("rebound_layout"):
			observed.append(game.active_room.get_meta("rebound_layout").duplicate()))
	root.add_child(game)
	await _ui_frames(4)
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base: Dictionary = game.menu.preview_stats.duplicate()
	if not await _open_upgrade_menu(game, base):
		return
	if not await _choose_rebound(game.upgrade_menu):
		return
	if not await _check_dispatch(game, Driver.Upgrade.IMPULSE, base):
		return
	var expected := Layout.generate(game.station_seed_override)
	if not _check(observed == [expected, expected] and game._dispatch_route == Station.DispatchRoute.REBOUND and _fresh_bay(game.active_room), "首次进入和重试复现布局且开关状态重置"):
		return
	if not await _finish_dispatch(game, base, Driver.Upgrade.IMPULSE, Driver.Upgrade.CAPACITY):
		return
	if not rendered and not await _check_contract_run(game, base):
		return
	var saved := ProgressStore.load_record(path)
	var clears := 1 if rendered else 2
	if not _check(saved.ok and saved.record.completed_runs == clears and saved.record.routes.rebound.completed_runs == clears and completion_count == clears and game._dispatch_route == Station.DispatchRoute.FREIGHT and not game._risk_contract, "回流舱更新独立路线统计并在结束后重置"):
		return
	if not rendered:
		game.station_seed_override = 0
		if not await _open_upgrade_menu(game, base):
			return
		if not await _choose_rebound(game.upgrade_menu):
			return
		if not await _check_dispatch(game, Driver.Upgrade.RANGE, base):
			return
		if not await _abandon_dispatch(game, selection):
			return
		if not _check(game._dispatch_route == Station.DispatchRoute.FREIGHT, "放弃清除回流舱分支"):
			return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(_room_matches(game, 0, base) and not game.active_room.has_meta("rebound_layout") and not game.active_room.has_node("ReboundRail"), "实验室保持隔离"):
		return
	game.queue_free()
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("REBOUND BAY ", clears, " complete station routes; retry, rewards and persistence passed")
	quit(0)

# 非基线种子必须提供所需首项和普通第二项。
func _generated_seed() -> int:
	for value in range(4, 4096):
		if Rewards.draw(value).has(Driver.Upgrade.IMPULSE) and Rewards.draw(value, Driver.Upgrade.IMPULSE).has(Driver.Upgrade.CAPACITY):
			return value
	return -1

func _check_contract_run(game: Node, base: Dictionary) -> bool:
	_contract_run = true
	if not await _open_upgrade_menu(game, base):
		return false
	var source: Node = game.upgrade_menu
	if not await _choose_rebound(source):
		return false
	_click(source.risk_toggle.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(source.selected_risk_contract(), "回流舱支持独立启用超载契约"):
		return false
	_click(source.buttons[Driver.Upgrade.IMPULSE].get_global_rect().get_center())
	await _frames(4)
	var vector: Node = game.active_room.get_node("VectorSystem")
	if not _check(game._risk_eligible and is_equal_approx(vector.control_energy, float(vector.get_driver_stats().max_energy) * 0.5), "契约初始能量减半"):
		return false
	var bonus := Rewards.draw(game._reward_seed, Driver.Upgrade.IMPULSE, true)
	if not await _finish_dispatch(game, base, Driver.Upgrade.IMPULSE, bonus[2]):
		return false
	_contract_run = false
	return true

func _choose_rebound(source: Control) -> bool:
	var selector: OptionButton = source.route_selector
	if not _check(selector.item_count == 4 and selector.get_item_id(2) == Station.DispatchRoute.REBOUND and selector.selected == 0, "第三路线明确可选且默认仍为货运线"):
		return false
	if OS.get_cmdline_user_args().has("--rendered") and not await _check_localized_selector(source):
		return false
	selector.grab_focus()
	_key(KEY_ENTER)
	await _ui_frames()
	if not _check(selector.get_popup().visible, "路线选择使用正常键盘输入"):
		return false
	for i in range(2):
		_key(KEY_DOWN)
		await _ui_frames()
	_key(KEY_ENTER)
	await _ui_frames(4)
	return _check(source.selected_dispatch_route() == Station.DispatchRoute.REBOUND and not selector.get_popup().visible, "必须选中弹性回流舱")

func _check_layouts() -> bool:
	var seen := {}
	for value in range(512):
		var layout := Layout.generate(value)
		if not _check(Layout.is_valid(layout) and Layout.generate(value) == layout, "回流舱布局确定且满足间距"):
			return false
		seen[JSON.stringify(layout)] = true
		layout.puck_x = -1000
		if not _check(Layout.generate(value).puck_x >= 395, "调用方不能污染生成器"):
			return false
	var bad := Layout.generate(0)
	bad.rail_x = bad.puck_x
	if not _check(not Layout.is_valid(bad) and Layout.generate(-2).is_empty() and Layout.generate(Layout.MAX_SEED + 1).is_empty() and Layout.is_valid(Layout.generate(Layout.MAX_SEED)), "非法布局及种子拒绝"):
		return false
	if not _check(Route.create(1, Driver.new(), false, Station.DispatchRoute.REBOUND) == null, "实验室拒绝新分支注入"):
		return false
	for spec in [[0, Station.DispatchRoute.REBOUND], [1, Station.DispatchRoute.FREIGHT], [1, Station.DispatchRoute.RELAY], [2, Station.DispatchRoute.REBOUND]]:
		var room := Route.create(spec[0], Driver.new(), true, spec[1], Station.FreightEncounter.STANDARD, 0)
		var isolated := room != null and not room.has_node("ReboundRail") and not room.has_meta("rebound_layout")
		if room != null:
			room.free()
		if not _check(isolated, "其他分支与工段不得生成反弹机关"):
			return false
	print("REBOUND GEOMETRY 512 seeds; distinct layouts ", seen.size())
	return _check(seen.size() >= 40, "生成布局应具有实际多样性")

func _matches_layout(room: Node, expected: Dictionary) -> bool:
	return room != null and room.get_meta("rebound_layout", {}) == expected \
		and room.get_node("ElasticPuck").position == Vector2(expected.puck_x, 575) \
		and room.get_node("ReboundRail").position == Vector2(expected.rail_x, 542) \
		and room.get_node("MomentumSwitch").position == Vector2(expected.switch_x, 552) \
		and room.get_node("EnemyA").position == Vector2(expected.guard_x, 575)

func _fresh_bay(room: Node) -> bool:
	var receiver: Node = room.get_node("MomentumSwitch")
	var objective: Node = room.get_node("CombatRoom")
	var puck: RigidBody2D = room.get_node("ElasticPuck")
	var gantry := room.get_child(0) as AssemblyStation
	return objective.room_name == Station.REBOUND_BAY and objective.require_momentum_switch and not objective.room_is_cleared and objective.active_enemy_count == 1 and receiver.require_rebound and not receiver.is_activated and not room.get_node("ReboundRail").has_rebounded(puck) and puck.linear_velocity.length() < 1.0 and gantry._route_stage_state == Vector4i.ZERO

# 用正常点击产生冲量，必须先发生真正静态碰撞和反向速度，再激活开关并清场。
func _clear_bay(room: Node) -> bool:
	if not _check(_fresh_bay(room), "新回流舱不能自动完成"):
		return false
	var puck: RigidBody2D = room.get_node("ElasticPuck")
	var guard: RigidBody2D = room.get_node("EnemyA")
	var rail: Node = room.get_node("ReboundRail")
	var receiver: Node = room.get_node("MomentumSwitch")
	var objective: Node = room.get_node("CombatRoom")
	var rebounds: Array[Dictionary] = []
	var activations: Array[Dictionary] = []
	var impacts: Array[float] = []
	var puck_id := puck.get_instance_id()
	var guard_id := guard.get_instance_id()
	rail.rebound_confirmed.connect(func(body, before, after):
		rebounds.append({"id": body.get_instance_id(), "before": before, "after": after}))
	receiver.activated.connect(func(body, momentum):
		activations.append({"id": body.get_instance_id(), "momentum": momentum, "rebound_count": rebounds.size()}))
	room.get_node("CombatSystem").enemy_impact.connect(func(source, enemy, damage):
		if source.get_instance_id() == puck_id and enemy.get_instance_id() == guard_id:
			impacts.append(damage))
	_click(puck.position)
	for i in range(180):
		if objective.room_is_cleared:
			break
		await physics_frame
	if not _check(rebounds.size() >= 1 and rebounds[0].id == puck_id and rebounds[0].before.x >= 80.0 and rebounds[0].after.x <= -80.0, "必须测得实体反弹板碰撞前后的反向速度"):
		return false
	if not _check(activations.size() == 1 and activations[0].id == puck_id and activations[0].rebound_count >= 1 and float(activations[0].momentum) >= receiver.required_momentum, "开关只能在真实反弹之后激活一次"):
		return false
	await _ui_frames()
	var gantry := room.get_child(0) as AssemblyStation
	return _check(not is_instance_valid(guard) and not impacts.is_empty() and objective.room_is_cleared and not room.get_node("Player").is_disabled and gantry._route_stage_state == Vector4i(1, 1, 1, 0), "反弹刚体碰撞击败守卫并完成开关目标后，面板显示全部完成")

# 从刚体右侧正常施加左向冲量；直接击杀敌人也不能替代反弹。
func _check_direct_bypass() -> bool:
	var room := Route.create(1, Driver.new(), true, Station.DispatchRoute.REBOUND)
	root.add_child(room)
	await _frames(4)
	var puck: RigidBody2D = room.get_node("ElasticPuck")
	var receiver: Node = room.get_node("MomentumSwitch")
	var objective: Node = room.get_node("CombatRoom")
	var rail: Node = room.get_node("ReboundRail")
	var entries: Array[int] = []
	receiver.body_entered.connect(func(body): entries.append(body.get_instance_id()))
	# 跳过左侧守卫，落到刚体右侧再施加冲量。
	Input.action_press("move_right")
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	await _frames(70)
	Input.action_release("move_right")
	await _frames(15)
	if not _check(room.get_node("Player").position.x > puck.position.x, "绕过验证必须使用正常移动到刚体右侧"):
		return false
	_click(puck.position)
	for i in range(70):
		if objective.active_enemy_count == 0:
			break
		await physics_frame
	var gantry := room.get_child(0) as AssemblyStation
	if not _check(entries.has(puck.get_instance_id()) and objective.active_enemy_count == 0 and not receiver.is_activated and not rail.has_rebounded(puck) and not objective.room_is_cleared and gantry._route_stage_state == Vector4i.ZERO, "未经反弹的接触及清敌均不得推进回流舱进度"):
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
					var room := Route.create(1, Catalog.build(indices), true, Station.DispatchRoute.REBOUND, encounter, seed_value)
					if not _check(_matches_layout(room, Layout.generate(seed_value)), "生成坐标必须实际应用"):
						return false
					room.get_node("VectorSystem").upgrade = Rewards.POOL[count % Rewards.POOL.size()]
					root.add_child(room)
					await _frames(4)
					if not await _clear_bay(room):
						print("REBOUND MATRIX FAILED ", indices, " seed=", seed_value)
						return false
					room.queue_free()
					await _ui_frames(3)
					count += 1
	print("REBOUND MATRIX ", count, "/36 actual physics paths")
	return _check(count == 36, "全部装配覆盖")

func _open_second_reward(game: Node, first: Driver.Upgrade) -> bool:
	var bay: Node = game.active_room
	if not await _clear_bay(bay):
		return false
	if not _check(game.completed_rooms == 2 and game.return_button != null, "反弹舱必须真实清场后才能领取奖励"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	var menu: Node = game.upgrade_menu
	return _check(not is_instance_valid(bay) and menu != null and menu.contract_earned == _contract_run and menu.offered_upgrades == Rewards.draw(game._reward_seed, first, _contract_run) and menu.route_selector == null, "沿用第二奖励及风险奖励规则且清理旧场景")

# 实际窗口检查原生路线选择控件在两种语言下均可完整显示。
func _check_localized_selector(source: Control) -> bool:
	var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	if not _check(bounds.encloses(source.route_selector.get_global_rect()) and source.route_selector.get_combined_minimum_size().x <= source.route_selector.size.x, "英文路线选择器不得越界"):
		return false
	var previous := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	var localized := UpgradeUI.new()
	localized.driver = source.driver
	localized.run_seed = source.run_seed
	localized.freight_encounter = source.freight_encounter
	localized.offered_upgrades.assign(source.offered_upgrades)
	root.add_child(localized)
	await _ui_frames(4)
	var selector: OptionButton = localized.route_selector
	var fit := bounds.encloses(selector.get_global_rect()) and selector.get_combined_minimum_size().x <= selector.size.x and tr(selector.get_item_text(2)).contains("弹性回流舱")
	localized.queue_free()
	await _ui_frames(4)
	TranslationServer.set_locale(previous)
	await _ui_frames(4)
	return _check(fit, "中文第三路线文字和控件应完整显示")
