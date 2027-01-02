extends "res://tests/assembly_station_smoke.gd"
## 实际输入验证检修分支的物理目标、全部装备参数组合、路线生命周期与首领衔接。
const Station = preload("res://scripts/world/assembly_station.gd")
const Route = preload("res://scripts/world/laboratory_route.gd")

func _run() -> void:
	var initial_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	if not _check(TranslationServer.translate("CONTACT") == "接触" and TranslationServer.translate("SWITCH") == "开关" and TranslationServer.translate("CLEAR") == "清场", "中继阶段名称必须提供简体中文翻译"):
		TranslationServer.set_locale(initial_locale)
		return
	TranslationServer.set_locale("en")
	if not _check(TranslationServer.translate("CONTACT") == "CONTACT" and TranslationServer.translate("SWITCH") == "SWITCH" and TranslationServer.translate("CLEAR") == "CLEAR", "中继阶段名称必须保留英文原文"):
		TranslationServer.set_locale(initial_locale)
		return
	TranslationServer.set_locale(initial_locale)
	var rendered := OS.get_cmdline_user_args().has("--rendered")
	if rendered and not _check(DisplayServer.get_name() != "headless", "实际窗口专项不得使用无头显示"):
		return
	if not rendered and not await _check_relay_matrix():
		return
	var game := MAIN.instantiate()
	game.station_seed_override = LEGACY_REWARD_SEED
	var path := "user://station-branch-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	game.station_progress_path = path
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base: Dictionary = game.menu.preview_stats.duplicate()
	if not rendered:
		if not await _begin_relay(game, base, Driver.Upgrade.RANGE):
			return
		if not await _abandon_dispatch(game, selection):
			return
		if not _check(game._dispatch_route == Station.DispatchRoute.FREIGHT and not FileAccess.file_exists(path), "放弃分支必须清除路线且不写入通关记录"):
			return
		if not await _begin_relay(game, base, Driver.Upgrade.CAPACITY):
			return
		if not await _open_second_reward(game, Driver.Upgrade.CAPACITY):
			return
		if not await _abandon_upgrade_menu(game, selection):
			return
		if not _check(game._dispatch_route == Station.DispatchRoute.FREIGHT and not FileAccess.file_exists(path), "第二奖励放弃不得保留分支"):
			return
	var choices := [Driver.Upgrade.IMPULSE, Driver.Upgrade.RANGE, Driver.Upgrade.CAPACITY]
	for first in choices:
		for second in choices:
			if first == second:
				continue
			if not await _begin_relay(game, base, first):
				return
			if not await _finish_dispatch(game, base, first, second):
				return
			if not _check(game._dispatch_route == Station.DispatchRoute.FREIGHT, "整轮结束必须清除路线"):
				return
			if rendered:
				break
		if rendered:
			break
	var saved := ProgressStore.load_record(path)
	var expected_clears := 1 if rendered else 6
	if not _check(saved.ok and saved.record.completed_runs == expected_clears and completion_count == expected_clears and saved.record.routes.relay.completed_runs == expected_clears, "中继分支通关应更新独立路线统计"):
		return
	# 新一轮默认货运线；旧分支与强化不得泄漏至实验室。
	if not await _open_upgrade_menu(game, base):
		return
	if not _check(game.upgrade_menu.selected_dispatch_route() == Station.DispatchRoute.FREIGHT, "新一轮应恢复默认货运线"):
		return
	if not await _abandon_upgrade_menu(game, selection):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(_room_matches(game, 0, base) and game.active_room.get_node("CombatRoom").require_training and game._dispatch_route == Station.DispatchRoute.FREIGHT, "检修分支不得影响实验室"):
		return
	game.queue_free()
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Station relay branch passed: ", expected_clears, " complete reward routes; route selection, retry, abandon and persistence")
	quit(0)

# 经键盘和鼠标切换路线。领取奖励才锁定本轮分支，重试保留该分支。
func _begin_relay(game: Node, base: Dictionary, first: Driver.Upgrade) -> bool:
	if not await _open_upgrade_menu(game, base):
		return false
	var menu: Node = game.upgrade_menu
	var selector: TabBar = menu.route_selector
	if not _check(selector != null and selector.tab_count == ProgressStore.ROUTE_IDS.size() and selector.has_focus() and menu.selected_dispatch_route() == Station.DispatchRoute.FREIGHT and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(selector.get_global_rect()), "第一奖励应显示全部路线并聚焦默认货运线"):
		return false
	if not _check(menu.route_thumbnail.texture.resource_path.get_file() == "station-wall.png" and menu.route_instruction.text == Station.freight_instruction(menu.freight_encounter), "初始预览显示本轮货运线"):
		return false
	_key(KEY_RIGHT)
	await _ui_frames()
	if not _check(menu.selected_dispatch_route() == Station.DispatchRoute.RELAY and game.active_room == null, "右方向键选择中继路线，领取强化前不进入工段"):
		return false
	var relay_preview: Texture2D = menu.route_thumbnail.texture
	if not _check(relay_preview.resource_path.get_file() == "station-relay-wall.png" and menu.route_instruction.text == "Transfer momentum, activate the switch and defeat the guard.", "选择路线后更新墙面和目标"):
		return false
	_key(KEY_LEFT)
	await _ui_frames()
	if not _check(menu.selected_dispatch_route() == Station.DispatchRoute.FREIGHT and menu.route_thumbnail.texture.resource_path.get_file() == "station-wall.png", "左方向键返回货运线并恢复预览"):
		return false
	_click(selector.get_global_transform() * selector.get_tab_rect(1).get_center())
	await _ui_frames()
	if not _check(menu.selected_dispatch_route() == Station.DispatchRoute.RELAY and menu.route_thumbnail.texture == relay_preview, "鼠标也能切换至中继路线"):
		return false
	if not await _check_dispatch(game, first, base):
		return false
	return _check(game._dispatch_route == Station.DispatchRoute.RELAY and game.active_room.wall_texture == relay_preview and _fresh_relay(game.active_room), "检修分支使用预览墙面并保留全部初始目标")

func _fresh_relay(room: Node) -> bool:
	var objective: Node = room.get_node("CombatRoom")
	var switch: Node = room.get_node("MomentumSwitch")
	var gantry := room.get_child(0) as AssemblyStation
	return objective.room_name == Station.RELAY_BAY and objective.require_relay and objective.require_momentum_switch and not objective.relayed and not objective.switch_activated and not objective.room_is_cleared and room.has_node("MassB") and not switch.is_activated and switch.activation_count == 0 and gantry._route_stage_state == Vector4i.ZERO

# 以真实动量传递激活开关并用第二个刚体击败守卫，再进入现有奖励流程。
func _clear_relay(room: Node) -> bool:
	var objective: Node = room.get_node("CombatRoom")
	var receiver: Node = room.get_node("MomentumSwitch")
	var b: RigidBody2D = room.get_node("MassB")
	var activations: Array[Dictionary] = []
	receiver.activated.connect(func(body, momentum): activations.append({"id": body.get_instance_id(), "momentum": momentum}))
	relay_hit = false
	if not _check(_fresh_relay(room), "检修区进入后不可自动清场"):
		return false
	if not await _relay(room):
		return false
	var gantry := room.get_child(0) as AssemblyStation
	return _check(receiver.activation_count == 1 and activations.size() == 1 and activations[0].id == b.get_instance_id() and float(activations[0].momentum) >= receiver.required_momentum and not room.get_node("Player").is_disabled and objective.active_enemy_count == 0 and gantry._route_stage_state == Vector4i(1, 1, 1, 0), "检修区必须由真实中继刚体激活开关并造成伤害，进度显示同步完成")

func _open_second_reward(game: Node, first: Driver.Upgrade) -> bool:
	var bay: Node = game.active_room
	if not await _clear_relay(bay):
		return false
	if not _check(game.return_button != null and game.completed_rooms == 2, "只有满足全部物理目标才允许领取奖励"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	var source: Node = game.upgrade_menu
	if not _check(not is_instance_valid(bay) and game.active_room == null and source != null and source.route_selector == null and source.route_thumbnail == null and source.route_instruction == null and source.buttons.size() == 2 and not source.buttons.has(first), "第二奖励不显示路线预览，且不得改变已经确定的分支"):
		return false
	var elapsed: float = game.elapsed_trial_seconds()
	source.upgrade_selected.emit(first)
	await _frames(90)
	return _check(game.upgrade_menu == source and game._followup_upgrade == Driver.Upgrade.NONE and game._dispatch_route == Station.DispatchRoute.RELAY and is_equal_approx(game.elapsed_trial_seconds(), elapsed), "第二奖励不得重复选择或计入等待时间")

# 直接创建真实房间夹具；遍历全部36种装备和四种第一奖励的合法清场路径。
func _check_relay_matrix() -> bool:
	if not _check(Route.create(1, Driver.new(), true, 99) == null and Route.create(1, Driver.new(), false, Station.DispatchRoute.RELAY) == null, "非法分支及实验室分支注入必须拒绝"):
		return false
	var count := 0
	for drive in range(2):
		for vector in range(3):
			for reaction in range(2):
				for power in range(3):
					var indices: Array[int] = [drive, vector, reaction, power]
					for first in [Driver.Upgrade.IMPULSE, Driver.Upgrade.RANGE, Driver.Upgrade.CAPACITY, Driver.Upgrade.EFFICIENCY]:
						var config := Catalog.build(indices)
						var room := Route.create(1, config, true, Station.DispatchRoute.RELAY)
						room.get_node("VectorSystem").upgrade = first
						root.add_child(room)
						await _frames(4)
						if not await _clear_relay(room):
							print("RELAY MATRIX FAILED ", indices, " first=", first)
							return false
						room.queue_free()
						await _ui_frames(3)
						count += 1
	print("RELAY MATRIX ", count, "/144 actual input paths")
	return _check(count == 144, "完整中继分支装备矩阵")
