extends "res://tests/station_layout_smoke.gd"
## 超载契约：真实输入、初始能量限制、清场后额外候选及失败不可恢复。
const RiskUI = preload("res://scripts/ui/station_upgrade_menu.gd")
enum Trial { SUCCESS, RETRY, DAMAGE, NORMAL, RELAY_SUCCESS }
var _scenario := Trial.SUCCESS

func _run() -> void:
	var rendered := OS.get_cmdline_user_args().has("--rendered")
	if rendered and not _check(DisplayServer.get_name() != "headless", "实际窗口专项不得使用无头后端"):
		return
	if not _check_offer_extension():
		return
	if not rendered and not await _check_half_energy_matrix():
		return
	var game := MAIN.instantiate()
	var path := "user://station-risk-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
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
	var normal := Rewards.draw(seed_value, first)
	var bonus := Rewards.draw(seed_value, first, true)
	var scenarios := [Trial.SUCCESS] if rendered else [Trial.SUCCESS, Trial.RETRY, Trial.DAMAGE, Trial.NORMAL, Trial.RELAY_SUCCESS]
	for scenario in scenarios:
		_scenario = scenario
		if not await _start_contract(game, base, seed_value, scenario != Trial.NORMAL, scenario == Trial.RELAY_SUCCESS):
			return
		if scenario == Trial.RETRY:
			if not await _retry_contract(game, base):
				return
		# 成功时故意选原普通抽样未提供的第三项；失败时不能领取它。
		var choice: Driver.Upgrade = bonus[2] if scenario in [Trial.SUCCESS, Trial.RELAY_SUCCESS] else normal[0]
		if not await _finish_dispatch(game, base, first, choice):
			return
		if not _check(not game._risk_contract and not game._risk_eligible and game._reward_seed == -1, "整轮完成后清空契约状态"):
			return
	if not rendered:
		if not await _start_contract(game, base, seed_value, true):
			return
		if not await _abandon_dispatch(game, selection):
			return
		if not _check(not game._risk_contract and not game._risk_eligible, "放弃后清除契约且不发放奖励"):
			return
	var saved := ProgressStore.load_record(path)
	if not _check(saved.ok and saved.record.completed_runs == scenarios.size() and completion_count == scenarios.size() and saved.record.routes.freight.completed_runs == (1 if rendered else 4) and saved.record.routes.relay.completed_runs == (0 if rendered else 1), "超载结果不改变实际路线计数"):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(_room_matches(game, 0, base) and not game._risk_contract and not game._risk_eligible, "实验室保持满能量与独立参数"):
		return
	game.queue_free()
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("OVERLOAD CONTRACT ", scenarios.size(), " complete station routes; half energy, eligibility, reward and persistence passed")
	quit(0)

# 额外候选扩展相同的有序抽样，不替换普通奖励；首项不得凭空获得契约奖励。
func _check_offer_extension() -> bool:
	if not _check(Rewards.draw(0, Driver.Upgrade.NONE, true).is_empty(), "首阶段不能结算契约奖励"):
		return false
	for value in range(256):
		for first in Rewards.POOL:
			var normal := Rewards.draw(value, first)
			var bonus := Rewards.draw(value, first, true)
			if not _check(bonus.size() == 3 and bonus.slice(0, 2) == normal and not bonus.has(first) and bonus[0] != bonus[2] and bonus[1] != bonus[2], "成功奖励只补齐原候选序列"):
				return false
	return true

func _start_contract(game: Node, base: Dictionary, seed_value: int, enabled: bool, relay: bool = false) -> bool:
	game.station_seed_override = seed_value
	if not await _open_upgrade_menu(game, base):
		return false
	var source: Node = game.upgrade_menu
	if not _check(source.risk_toggle != null and not source.selected_risk_contract() and source.buttons.size() == 3 and not game._risk_contract, "每轮默认不启用风险契约"):
		return false
	if enabled:
		_click(source.risk_toggle.get_global_rect().get_center())
		await _ui_frames(4)
	if not _check(source.selected_risk_contract() == enabled and not game._risk_contract, "通过实际按钮主动选择契约，尚未提交"):
		return false
	if relay:
		source.route_selector.grab_focus()
		_key(KEY_ENTER)
		await _ui_frames()
		if not _check(source.route_selector.get_popup().visible, "中继路线必须可正常选择"):
			return false
		_key(KEY_DOWN)
		await _ui_frames()
		_key(KEY_ENTER)
		await _ui_frames()
		if not _check(source.selected_dispatch_route() == Station.DispatchRoute.RELAY, "契约与路线是独立选择"):
			return false
	if OS.get_cmdline_user_args().has("--rendered") and not await _check_localized_contract(source):
		return false
	var first := Driver.Upgrade.EFFICIENCY
	_click(source.buttons[first].get_global_rect().get_center())
	await _frames(4)
	var expected := base.duplicate()
	expected.redirect_cost_scale *= 0.8
	return _check_start(game, expected, enabled, enabled)

func _check_start(game: Node, expected: Dictionary, enabled: bool, eligible: bool) -> bool:
	if not _check(game.room_index == 1 and game.completed_rooms == 1 and game.upgrade_menu == null and game.active_room != null, "契约只能作用于第二工段"):
		return false
	var vector: Node = game.active_room.get_node("VectorSystem")
	var player: Node = game.active_room.get_node("Player")
	var fraction := 0.5 if enabled else 1.0
	var footer: Label = game.active_room.get_node("Interface/Footer")
	if enabled and not _check(footer.text.contains(tr("CONTRACT ACTIVE" if eligible else "CONTRACT FAILED")), "契约 HUD 状态应与资格一致"):
		return false
	var energy_meter: ProgressBar = game.active_room.get_node("Interface/RoomResources/Energy/Meter")
	if not _check(is_equal_approx(energy_meter.ratio, fraction), "第二工段的能量条应显示当前进入比例"):
		return false
	return _check(game._risk_contract == enabled and game._risk_eligible == eligible and vector.get_driver_stats() == expected and is_equal_approx(vector.control_energy, float(expected.max_energy) * fraction) and is_equal_approx(vector.reserve_remaining, float(expected.reserve_energy)) and player.health == 100.0, "仅初始能量减半，容量、储备、生命和强化不变")

func _retry_contract(game: Node, base: Dictionary) -> bool:
	var old: Node = game.active_room
	var layout: Dictionary = old.get_meta("freight_layout").duplicate()
	for i in range(2):
		_click(game.retry_button.get_global_rect().get_center())
		await _frames(4)
	var expected := base.duplicate()
	expected.redirect_cost_scale *= 0.8
	return _check(not is_instance_valid(old) and game.retry_count == 1 and game.active_room.get_meta("freight_layout") == layout, "重试保留生成布局") and _check_start(game, expected, true, false)

# 失败路径必须受到真实敌方射击伤害，随后仍能按正常规则清场。
func _take_damage_and_clear(room: Node, encounter: int) -> bool:
	if not await _clear_ground(room, encounter):
		return false
	var player: Node = room.get_node("Player")
	await _move(55)
	await _frames(10)
	for i in range(200):
		if player.health < 100.0:
			break
		await physics_frame
	if not _check(player.health == 82.0 and not player.is_disabled, "风险失败须来自真实弹体命中"):
		return false
	return await _clear_air(room, 0)

func _open_second_reward(game: Node, first: Driver.Upgrade) -> bool:
	var bay: Node = game.active_room
	var encounter: int = game._freight_encounter
	var seed_value: int = game._reward_seed
	if _scenario == Trial.DAMAGE:
		if not await _take_damage_and_clear(bay, encounter):
			return false
	elif _scenario == Trial.RELAY_SUCCESS:
		relay_hit = false
		if not _check(game._dispatch_route == Station.DispatchRoute.RELAY and not bay.has_meta("freight_layout") and bay.has_node("MomentumSwitch"), "契约不能改变中继布局"):
			return false
		if not await _relay(bay):
			return false
	elif not await _clear_generated(bay, encounter):
		return false
	var earned := _scenario in [Trial.SUCCESS, Trial.RELAY_SUCCESS]
	if not _check(game.return_button != null and game.completed_rooms == 2 and game._risk_eligible == earned, "真实清场与契约资格必须一致"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	var source: Node = game.upgrade_menu
	var expected := Rewards.draw(seed_value, first, earned)
	if not _check(not is_instance_valid(bay) and source != null and source.contract_selected == (_scenario != Trial.NORMAL) and source.contract_earned == earned and source.risk_toggle == null and source.offered_upgrades == expected and source.buttons.size() == expected.size(), "确认清场后才结算额外候选"):
		return false
	# 主场景拒绝未提供的候选，包括失败后尝试伪造契约成功。
	if not earned:
		var withheld: Driver.Upgrade = Rewards.draw(seed_value, first, true)[2]
		source.contract_earned = true
		source.offered_upgrades.append(withheld)
		source.upgrade_selected.emit(withheld)
		source.offered_upgrades.pop_back()
		source.contract_earned = false
		await _ui_frames(4)
		if not _check(game.upgrade_menu == source and not game._transition_pending and game._followup_upgrade == Driver.Upgrade.NONE and game._reward_offer == expected, "不得借菜单伪造契约奖励"):
			return false
	if OS.get_cmdline_user_args().has("--rendered"):
		return await _check_localized_contract(source)
	return true

# 真实窗口中英文首项风险选择及成功三张奖励卡片不得越界。
func _check_localized_contract(source: Control) -> bool:
	if not _check(_contract_controls_fit(source), "英文契约界面不得越界"):
		return false
	var previous := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	var localized := RiskUI.new()
	localized.driver = source.driver
	localized.first_upgrade = source.first_upgrade
	localized.offered_upgrades.assign(source.offered_upgrades)
	localized.run_seed = source.run_seed
	localized.freight_encounter = source.freight_encounter
	localized.contract_selected = source.contract_selected
	localized.contract_earned = source.contract_earned
	root.add_child(localized)
	await _ui_frames(4)
	var localized_text := false
	for child in localized.get_children():
		if child is Label and (tr(child.text).contains("契约：") or tr(child.text).contains("契约完成")):
			localized_text = true
	var fit := _contract_controls_fit(localized)
	localized.queue_free()
	await _ui_frames(4)
	TranslationServer.set_locale(previous)
	await _ui_frames(4)
	return _check(localized_text and fit, "中文契约说明及三张奖励卡片须完整显示")

func _contract_controls_fit(source: Control) -> bool:
	var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	for child in source.get_children():
		if child is Control and not bounds.encloses(child.get_global_rect()):
			return false
	for card in source.buttons.values():
		for child in card.get_children():
			if child is Label and (not card.get_global_rect().encloses(child.get_global_rect()) or child.get_minimum_size().x > child.size.x):
				return false
	return true


# 覆盖全部 36 套装配的半能量真实战斗；储备和原始属性保持不变。
func _check_half_energy_matrix() -> bool:
	var count := 0
	for drive in range(2):
		for vector_slot in range(3):
			for reaction in range(2):
				for power in range(3):
					var indices: Array[int] = [drive, vector_slot, reaction, power]
					var config := Catalog.build(indices)
					var first: Driver.Upgrade = Rewards.POOL[count % Rewards.POOL.size()]
					var seed_value := 7 + count * 28
					var encounter := Station.FreightEncounter.MIXED_BRAKE
					var room := Route.create(1, config, true, Station.DispatchRoute.FREIGHT, encounter, seed_value)
					var vector: Node = room.get_node("VectorSystem")
					vector.upgrade = first
					vector.initial_energy_fraction = Rewards.CONTRACT_ENERGY_FRACTION
					root.add_child(room)
					var expected := config.snapshot(first)
					if not _check(vector.get_driver_stats() == expected and is_equal_approx(vector.control_energy, float(expected.max_energy) * 0.5) and is_equal_approx(vector.reserve_remaining, float(expected.reserve_energy)), "半能量不得改变装备或储备"):
						return false
					await _frames(4)
					if not await _clear_generated(room, encounter):
						print("OVERLOAD MATRIX FAILED ", indices, " seed=", seed_value, " first=", first)
						return false
					if not _check(room.get_node("Player").health == 100.0, "样本应存在无伤清场路径"):
						return false
					room.queue_free()
					await _ui_frames(3)
					count += 1
	print("OVERLOAD MATRIX ", count, "/36 actual half-energy input paths")
	return _check(count == 36, "半能量装备覆盖")
