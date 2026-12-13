extends "res://tests/assembly_station_smoke.gd"
## 种子驱动货运线制动场事件：真实减速、再次冲击、清场、重试及跨场景隔离。
const Station = preload("res://scripts/world/assembly_station.gd")
const Route = preload("res://scripts/world/laboratory_route.gd")

func _run() -> void:
	var rendered := OS.get_cmdline_user_args().has("--rendered")
	if rendered and not _check(DisplayServer.get_name() != "headless", "实际窗口专项必须使用显示后端"):
		return
	if not _check_seed_mapping():
		return
	if not rendered and not await _check_brake_matrix():
		return
	var game := MAIN.instantiate()
	var path := "user://station-encounter-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	game.station_progress_path = path
	game.station_seed_override = 1
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base: Dictionary = game.menu.preview_stats.duplicate()
	if not await _open_upgrade_menu(game, base):
		return
	if not _check(game._freight_encounter == Station.FreightEncounter.BRAKE_FIELD and game.upgrade_menu.freight_encounter == Station.FreightEncounter.BRAKE_FIELD and game.upgrade_menu.route_selector.get_item_text(0) == "Freight line / Braking field", "第一奖励应提前显示本轮货运线事件"):
		return
	if not await _check_dispatch(game, Driver.Upgrade.EFFICIENCY, base):
		return
	if not _check(game.retry_count == 1 and _fresh_brake_room(game.active_room) and game._reward_seed == 1, "重试应保持种子、制动场事件和强化"):
		return
	if not await _finish_dispatch(game, base, Driver.Upgrade.EFFICIENCY, Driver.Upgrade.CAPACITY):
		return
	var saved := ProgressStore.load_record(path)
	if not _check(saved.ok and saved.record.completed_runs == 1 and completion_count == 1 and game._freight_encounter == Station.FreightEncounter.STANDARD and game._reward_seed == -1, "完成后仅保存通关记录，清除遭遇状态"):
		return
	game.station_seed_override = 0
	if not await _open_upgrade_menu(game, base):
		return
	if not _check(game.upgrade_menu.freight_encounter == Station.FreightEncounter.STANDARD and game.upgrade_menu.route_selector.get_item_text(0) == "Freight line / Direct impact", "下一轮偶数种子恢复普通货运线"):
		return
	if not await _abandon_upgrade_menu(game, selection):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(_room_matches(game, 0, base) and game._freight_encounter == Station.FreightEncounter.STANDARD and game._reward_seed == -1, "实验室不继承区域事件"):
		return
	game.queue_free()
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Seeded braking encounter, full physical route, retry, reset and persistence passed")
	quit(0)

func _check_seed_mapping() -> bool:
	for seed_value in range(256):
		if not _check(Station.encounter_for_seed(seed_value) == (Station.FreightEncounter.BRAKE_FIELD if seed_value % 2 == 1 else Station.FreightEncounter.STANDARD), "种子到遭遇映射必须确定"):
			return false
	if not _check(Route.create(1, Driver.new(), true, Station.DispatchRoute.FREIGHT, 99) == null and Route.create(1, Driver.new(), false, Station.DispatchRoute.FREIGHT, Station.FreightEncounter.BRAKE_FIELD) == null, "非法事件和实验室事件注入应拒绝"):
		return false
	# 制动场只属于第二工段的货运线，不能污染检修区或首领。
	for spec in [[0, Station.DispatchRoute.FREIGHT], [1, Station.DispatchRoute.RELAY], [2, Station.DispatchRoute.FREIGHT]]:
		var room := Route.create(spec[0], Driver.new(), true, spec[1], Station.FreightEncounter.BRAKE_FIELD)
		var isolated := room != null and not room.has_node("BrakingField")
		if room != null:
			room.free()
		if not _check(isolated, "制动场仅作用于货运线"):
			return false
	return true

func _fresh_brake_room(room: Node) -> bool:
	var objective: Node = room.get_node("CombatRoom")
	var field: Node = room.get_node_or_null("BrakingField")
	return field != null and is_equal_approx(field.brake_ratio, 0.55) and objective.room_name == Station.BRAKE_BAY and not objective.room_is_cleared and objective.active_enemy_count == 1 and room.get_node("EnemyA").health == 28.0

# 首次冲击必须实际触发制动，第二次恢复速度并产生 Combat System 真实伤害。
func _clear_braked(room: Node) -> bool:
	var cargo: RigidBody2D = room.get_node("MassA")
	var guard: RigidBody2D = room.get_node("EnemyA")
	var field: Node = room.get_node("BrakingField")
	var objective: Node = room.get_node("CombatRoom")
	var vector: Node = room.get_node("VectorSystem")
	var brakes: Array[Dictionary] = []
	var impacts: Array[float] = []
	field.braked.connect(func(body, before, after):
		if body == cargo:
			brakes.append({"before": before, "after": after}))
	room.get_node("CombatSystem").enemy_impact.connect(func(source, enemy, damage):
		if source == cargo and enemy == guard:
			impacts.append(damage))
	if not _check(_fresh_brake_room(room), "制动场初始状态必须未清场"):
		return false
	_click(cargo.position)
	for i in range(45):
		if not brakes.is_empty():
			break
		await physics_frame
	if not _check(brakes.size() == 1 and is_equal_approx(brakes[0].after.length(), brakes[0].before.length() * 0.45) and guard.health == 28.0 and not objective.room_is_cleared, "第一次冲击必须先经历真实55%减速，不能提前清场"):
		return false
	if not _check(vector._can_control(cargo), "制动后货物必须仍在合法操控范围"):
		return false
	_click(cargo.position)
	await _frames(110)
	return _check(objective.room_is_cleared and not is_instance_valid(guard) and not room.get_node("Player").is_disabled and not impacts.is_empty() and is_equal_approx(impacts.reduce(func(total, damage): return total + damage, 0.0), 28.0), "再次冲击必须经真实碰撞伤害击败守卫")

func _open_second_reward(game: Node, first: Driver.Upgrade) -> bool:
	var bay: Node = game.active_room
	if not await _clear_braked(bay):
		return false
	if not _check(game.return_button != null and game.completed_rooms == 2, "清场后才提供第二奖励"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	var source: Node = game.upgrade_menu
	return _check(not is_instance_valid(bay) and source != null and source.route_selector == null and source.buttons.size() == 2 and not source.buttons.has(first) and game._reward_seed == 1 and game._freight_encounter == Station.FreightEncounter.BRAKE_FIELD, "第二奖励不能刷新事件或切换路线")

func _check_brake_matrix() -> bool:
	var count := 0
	for drive in range(2):
		for vector in range(3):
			for reaction in range(2):
				for power in range(3):
					var indices: Array[int] = [drive, vector, reaction, power]
					for first in [Driver.Upgrade.IMPULSE, Driver.Upgrade.RANGE, Driver.Upgrade.CAPACITY, Driver.Upgrade.EFFICIENCY]:
						var room := Route.create(1, Catalog.build(indices), true, Station.DispatchRoute.FREIGHT, Station.FreightEncounter.BRAKE_FIELD)
						room.get_node("VectorSystem").upgrade = first
						root.add_child(room)
						await _frames(4)
						if not await _clear_braked(room):
							print("BRAKE MATRIX FAILED ", indices, " first=", first)
							return false
						room.queue_free()
						await _ui_frames(3)
						count += 1
	print("BRAKE ENCOUNTER MATRIX ", count, "/144 actual input paths")
	return _check(count == 144, "完整制动场矩阵")
