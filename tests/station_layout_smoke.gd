extends "res://tests/station_patrol_smoke.gd"
## 有界程序化布局：验证确定性、约束拒绝、真实物理路径和整轮重试。
const Layout = preload("res://scripts/world/freight_layout.gd")

func _run() -> void:
	var rendered := OS.get_cmdline_user_args().has("--rendered")
	if rendered and not _check(DisplayServer.get_name() != "headless", "实际窗口专项不得使用无头后端"):
		return
	if not _check_layouts():
		return
	if not rendered and not await _check_generated_matrix():
		return
	var game := MAIN.instantiate()
	var path := "user://station-layout-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	game.station_progress_path = path
	game.route_completed.connect(func(): completion_count += 1)
	var observed: Array[Dictionary] = []
	game.room_entered.connect(func(index):
		if index == 1 and game.active_room.has_meta("freight_layout"):
			observed.append(game.active_room.get_meta("freight_layout").duplicate()))
	root.add_child(game)
	await _ui_frames(4)
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base: Dictionary = game.menu.preview_stats.duplicate()
	var encounters := [3] if rendered else [0, 1, 2, 3]
	for encounter in encounters:
		var seed_value := _seed_for_encounter(encounter)
		if not _check(seed_value >= 4, "新布局完整路线须使用非基线种子"):
			return
		game.station_seed_override = seed_value
		observed.clear()
		if not await _open_upgrade_menu(game, base):
			return
		if not _check(game.upgrade_menu.run_seed == seed_value and game.upgrade_menu.freight_encounter == encounter, "菜单须显示本轮真实种子与遭遇"):
			return
		if not await _check_dispatch(game, Driver.Upgrade.EFFICIENCY, base):
			return
		var expected := Station.freight_layout(seed_value, encounter)
		if not _check(observed == [expected, expected] and game.active_room.get_meta("freight_layout") == expected and game._reward_seed == seed_value, "首次进入与整房重试必须使用相同生成布局"):
			return
		if not await _finish_dispatch(game, base, Driver.Upgrade.EFFICIENCY, Driver.Upgrade.RANGE):
			return
		if not _check(game._reward_seed == -1 and game._freight_encounter == Station.FreightEncounter.STANDARD, "整轮完成后清除布局种子"):
			return
	var saved := ProgressStore.load_record(path)
	if not _check(saved.ok and saved.record.completed_runs == encounters.size() and saved.record.routes.freight.completed_runs == encounters.size() and completion_count == encounters.size(), "程序化布局统一计入货运线路线统计"):
		return
	# 结束后实验室仍使用固定旧布局，不继承程序化坐标。
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(_room_matches(game, 0, base) and not game.active_room.has_meta("freight_layout"), "实验室保持隔离"):
		return
	game.queue_free()
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("GENERATED LAYOUT ", encounters.size(), " complete station routes; seed, retry and persistence passed")
	quit(0)

func _seed_for_encounter(encounter: int) -> int:
	for value in range(4 + encounter, 4096, 4):
		if Rewards.draw(value).has(Driver.Upgrade.EFFICIENCY) and Rewards.draw(value, Driver.Upgrade.EFFICIENCY).has(Driver.Upgrade.RANGE):
			return value
	return -1

# 独立核对固定基线、生成多样性、所有种子边界及非法布局拒绝。
func _check_layouts() -> bool:
	var baselines := [
		{"cargo_x": 415, "guard_x": 745, "brake_x": 0, "air_x": 0, "air_y": 0},
		{"cargo_x": 415, "guard_x": 745, "brake_x": 525, "air_x": 0, "air_y": 0},
		{"cargo_x": 395, "guard_x": 705, "brake_x": 0, "air_x": 820, "air_y": 410},
		{"cargo_x": 395, "guard_x": 705, "brake_x": 505, "air_x": 820, "air_y": 410},
	]
	var seen := [{}, {}, {}, {}]
	for value in range(1024):
		var encounter := Station.encounter_for_seed(value)
		var layout := Station.freight_layout(value, encounter)
		if not _check(Layout.is_valid(layout, Station.has_patrol(encounter), Station.has_brake(encounter)), "每个样本应满足布局门禁"):
			return false
		if value < 4 and not _check(layout == baselines[value] and Station.freight_layout(-1, encounter) == layout, "四种原始布局必须精确保留"):
			return false
		var signature := JSON.stringify(layout)
		seen[encounter][signature] = true
		# 奖励抽取和外部数组修改均不得改变相同种子的布局。
		Rewards.draw(value)
		layout.cargo_x = -1000
		if not _check(JSON.stringify(Station.freight_layout(value, encounter)) == signature, "布局不得受调用顺序或返回值修改影响"):
			return false
	for group in seen:
		if not _check(group.size() > 30, "每种遭遇必须产生实际坐标多样性"):
			return false
	for value in [Layout.MAX_SEED - 3, Layout.MAX_SEED - 2, Layout.MAX_SEED - 1, Layout.MAX_SEED]:
		var encounter := Station.encounter_for_seed(value)
		if not _check(not Station.freight_layout(value, encounter).is_empty(), "31 位种子上界"):
			return false
	var bad: Dictionary = baselines[3].duplicate()
	bad.cargo_x = 900
	if not _check(not Layout.is_valid(bad, true, true), "拒绝不可达货物"):
		return false
	bad = baselines[3].duplicate()
	bad.brake_x = bad.guard_x
	if not _check(not Layout.is_valid(bad, true, true), "拒绝与守卫重叠的制动场"):
		return false
	bad = baselines[3].duplicate()
	bad.air_y = 575
	if not _check(not Layout.is_valid(bad, true, true), "拒绝阻塞地面通道的悬空守卫"):
		return false
	if not _check(Layout.generate(-2, false, false).is_empty() and Layout.generate(Layout.MAX_SEED + 1, true, true).is_empty(), "拒绝非法种子"):
		return false
	if not _check(Route.create(1, Driver.new(), true, Station.DispatchRoute.FREIGHT, 0, 7) == null and Route.create(1, Driver.new(), false, Station.DispatchRoute.FREIGHT, 0, 4) == null, "拒绝种子与遭遇不匹配及实验室注入"):
		return false
	for spec in [[0, Station.DispatchRoute.FREIGHT], [1, Station.DispatchRoute.RELAY], [2, Station.DispatchRoute.FREIGHT]]:
		var room := Route.create(spec[0], Driver.new(), true, spec[1], 3, 7)
		var isolated := room != null and not room.has_meta("freight_layout")
		if room != null:
			room.free()
		if not _check(isolated, "非货运线工段不生成布局"):
			return false
	print("LAYOUT GEOMETRY 1024 seeds; distinct layouts per encounter ", [seen[0].size(), seen[1].size(), seen[2].size(), seen[3].size()])
	return true

# 入树前独立核对真实场景节点与生成快照，避免仅验证数据而未应用坐标。
func _matches_layout(room: Node, expected: Dictionary, encounter: int) -> bool:
	if room == null or room.get_meta("freight_layout", {}) != expected:
		return false
	if room.get_node("MassA").position != Vector2(expected.cargo_x, 575) or room.get_node("EnemyA").position != Vector2(expected.guard_x, 575):
		return false
	if room.has_node("EnemyB") != Station.has_patrol(encounter) or room.has_node("BrakingField") != Station.has_brake(encounter):
		return false
	if Station.has_patrol(encounter) and room.get_node("EnemyB").position != Vector2(expected.air_x, expected.air_y):
		return false
	return not Station.has_brake(encounter) or room.get_node("BrakingField").position == Vector2(expected.brake_x, 525)

# 单守卫布局同样通过实际冲击、减速和碰撞伤害验收。
func _clear_single(room: Node, encounter: int) -> bool:
	var cargo: RigidBody2D = room.get_node("MassA")
	var guard: RigidBody2D = room.get_node("EnemyA")
	var objective: Node = room.get_node("CombatRoom")
	var cargo_id := cargo.get_instance_id()
	var guard_id := guard.get_instance_id()
	var impacts: Array[float] = []
	var brakes: Array[Dictionary] = []
	room.get_node("CombatSystem").enemy_impact.connect(func(source, enemy, damage):
		if source.get_instance_id() == cargo_id and enemy.get_instance_id() == guard_id:
			impacts.append(damage))
	if Station.has_brake(encounter):
		room.get_node("BrakingField").braked.connect(func(body, before, after):
			if body.get_instance_id() == cargo_id:
				brakes.append({"before": before, "after": after}))
	if not _check(objective.active_enemy_count == 1 and not objective.room_is_cleared, "单守卫布局初始不得清场"):
		return false
	_click(cargo.position)
	if Station.has_brake(encounter):
		for i in range(45):
			if not brakes.is_empty():
				break
			await physics_frame
		if not _check(brakes.size() == 1 and is_equal_approx(brakes[0].after.length(), brakes[0].before.length() * 0.45) and guard.health == 28.0 and room.get_node("VectorSystem")._can_control(cargo), "真实减速后仍须可控"):
			return false
	else:
		await _frames(3)
	_click(cargo.position)
	await _frames(110)
	return _check(not is_instance_valid(guard) and not impacts.is_empty() and objective.room_is_cleared and not room.get_node("Player").is_disabled, "单守卫必须由真实货物碰撞清除")

func _clear_generated(room: Node, encounter: int) -> bool:
	if Station.has_patrol(encounter):
		return await _clear_patrol(room, encounter)
	return await _clear_single(room, encounter)

func _open_second_reward(game: Node, first: Driver.Upgrade) -> bool:
	var bay: Node = game.active_room
	var encounter: int = game._freight_encounter
	var seed_value: int = game._reward_seed
	if not await _clear_generated(bay, encounter):
		return false
	if not _check(game.return_button != null and game.completed_rooms == 2, "生成布局实际清场后才提供第二奖励"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	return _check(not is_instance_valid(bay) and game.upgrade_menu != null and game.upgrade_menu.route_selector == null and game.upgrade_menu.offered_upgrades == Rewards.draw(seed_value, first) and game._reward_seed == seed_value and get_nodes_in_group("guard_projectiles").is_empty(), "奖励抽取保持独立且清理旧场景")

# 36 套装备 × 4 种遭遇，分散选择实际生成种子并轮换首项强化。
func _check_generated_matrix() -> bool:
	var count := 0
	for drive in range(2):
		for vector in range(3):
			for reaction in range(2):
				for power in range(3):
					var indices: Array[int] = [drive, vector, reaction, power]
					var config := Catalog.build(indices)
					if not _check(config.snapshot().max_distance >= Layout.MIN_CONTROL_RANGE, "生成约束须覆盖所有合法装备"):
						return false
					for encounter in range(4):
						var seed_value := 4 + (count >> 2) * 28 + encounter
						var layout := Station.freight_layout(seed_value, encounter)
						var room := Route.create(1, config, true, Station.DispatchRoute.FREIGHT, encounter, seed_value)
						if not _check(_matches_layout(room, layout, encounter), "生成坐标必须在入树前实际应用"):
							return false
						room.get_node("VectorSystem").upgrade = Rewards.POOL[((count >> 2) + encounter) % Rewards.POOL.size()]
						root.add_child(room)
						await _frames(4)
						if not await _clear_generated(room, encounter):
							print("GENERATED MATRIX FAILED ", indices, " seed=", seed_value, " layout=", layout)
							return false
						room.queue_free()
						await _ui_frames(3)
						count += 1
	print("GENERATED MATRIX ", count, "/144 real input paths")
	return _check(count == 144, "生成布局矩阵覆盖")
