extends "res://tests/assembly_station_smoke.gd"
## 混合巡逻：真实地面碰撞、敌方射击与付费折轨，确认两敌均清除才允许推进。
const Station = preload("res://scripts/world/assembly_station.gd")
const Route = preload("res://scripts/world/laboratory_route.gd")
const Rewards = preload("res://scripts/equipment/station_rewards.gd")

func _run() -> void:
	var rendered := OS.get_cmdline_user_args().has("--rendered")
	if rendered and not _check(DisplayServer.get_name() != "headless", "窗口专项不得使用无头后端"):
		return
	if not _check_mapping():
		return
	if not rendered and not await _check_patrol_matrix():
		return
	var game := MAIN.instantiate()
	var path := "user://station-patrol-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	game.station_progress_path = path
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	var selection: Array[int] = [1, 2, 0, 1]
	for slot in range(selection.size()):
		if not await _choose(game.menu, slot, selection[slot]):
			return
	var base: Dictionary = game.menu.preview_stats.duplicate()
	var seeds := [3] if rendered else [2, 3]
	for seed_value in seeds:
		game.station_seed_override = seed_value
		if not await _open_upgrade_menu(game, base):
			return
		var encounter := Station.encounter_for_seed(seed_value)
		if not _check(game._freight_encounter == encounter and game.upgrade_menu.route_selector.get_tab_title(0) == Station.freight_route_label(encounter), "领取首项强化前显示混合巡逻变体"):
			return
		if not await _check_dispatch(game, Driver.Upgrade.EFFICIENCY, base):
			return
		if not _check(_fresh_patrol(game.active_room, encounter), "重试后两名守卫均须恢复"):
			return
		# 清除地面守卫后重试：悬空敌人与已清除敌人均必须重新生成。
		if not rendered:
			var old: Node = game.active_room
			if not await _clear_ground(old, encounter):
				return
			for i in range(2):
				_click(game.retry_button.get_global_rect().get_center())
				await _frames(4)
			if not _check(not is_instance_valid(old) and _fresh_patrol(game.active_room, encounter) and game.retry_count == 2 and game._reward_seed == seed_value, "部分清场重试保留种子并重建整个房间"):
				return
		if not await _finish_dispatch(game, base, Driver.Upgrade.EFFICIENCY, Driver.Upgrade.RANGE):
			return
		if not _check(game._freight_encounter == Station.FreightEncounter.STANDARD and game._reward_seed == -1, "通关后重置遭遇和种子"):
			return
	var saved := ProgressStore.load_record(path)
	if not _check(saved.ok and saved.record.completed_runs == seeds.size() and completion_count == seeds.size() and saved.record.last_retries == (2 if rendered else 3) and saved.record.routes.freight.completed_runs == seeds.size(), "巡逻遭遇计入货运线并保留重试统计"):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(4)
	if not _check(_room_matches(game, 0, base) and game._freight_encounter == Station.FreightEncounter.STANDARD, "实验室不继承混合巡逻"):
		return
	game.queue_free()
	await _ui_frames(4)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("MIXED PATROL ", seeds.size(), " complete station routes; reward, retry and persistence passed")
	quit(0)

func _check_mapping() -> bool:
	for value in range(256):
		var encounter := Station.encounter_for_seed(value)
		if not _check(int(encounter) == value % 4 and Station.has_brake(encounter) == ((value & 1) != 0) and Station.has_patrol(encounter) == ((value & 2) != 0), "低两位的种子布局映射"):
			return false
	for encounter in [Station.FreightEncounter.MIXED_PATROL, Station.FreightEncounter.MIXED_BRAKE]:
		if not _check(Route.create(1, Driver.new(), false, Station.DispatchRoute.FREIGHT, encounter) == null, "实验室拒绝巡逻事件注入"):
			return false
		for spec in [[0, Station.DispatchRoute.FREIGHT], [1, Station.DispatchRoute.RELAY], [2, Station.DispatchRoute.FREIGHT]]:
			var room := Route.create(spec[0], Driver.new(), true, spec[1], encounter)
			var isolated := room != null and not room.has_node("EnemyB") and not room.has_node("BrakingField")
			if room != null:
				room.free()
			if not _check(isolated, "巡逻及制动场仅影响货运线第二工段"):
				return false
	return true

func _fresh_patrol(room: Node, encounter: int) -> bool:
	var objective: Node = room.get_node("CombatRoom")
	var air: RigidBody2D = room.get_node_or_null("EnemyB")
	var ground: RigidBody2D = room.get_node_or_null("EnemyA")
	return air != null and ground != null and air.behavior == air.Behavior.AIR_SHOOTER and ground.behavior == ground.Behavior.GROUND_CHARGER and air.health == 24.0 and ground.health == 28.0 and air.position.is_equal_approx(Vector2(room.get_meta("freight_layout").air_x, room.get_meta("freight_layout").air_y)) and objective.active_enemy_count == 2 and not objective.room_is_cleared and room.has_node("BrakingField") == Station.has_brake(encounter) and get_nodes_in_group("guard_projectiles").is_empty()

# 地面清场来自实际刚体接触。即使第一敌人死亡，也不允许提前推进。
func _clear_ground(room: Node, encounter: int) -> bool:
	var cargo: RigidBody2D = room.get_node("MassA")
	var ground: RigidBody2D = room.get_node("EnemyA")
	var air: RigidBody2D = room.get_node("EnemyB")
	var objective: Node = room.get_node("CombatRoom")
	var hits: Array[float] = []
	var brakes: Array[Dictionary] = []
	# 事件监听跨越敌人销毁边界，只捕获稳定实例 ID，不持有已释放对象。
	var cargo_id := cargo.get_instance_id()
	var ground_id := ground.get_instance_id()
	room.get_node("CombatSystem").enemy_impact.connect(func(source, enemy, damage):
		if source.get_instance_id() == cargo_id and enemy.get_instance_id() == ground_id:
			hits.append(damage))
	if Station.has_brake(encounter):
		room.get_node("BrakingField").braked.connect(func(body, before, after):
			if body.get_instance_id() == cargo_id:
				brakes.append({"before": before, "after": after}))
	_click(cargo.position)
	if Station.has_brake(encounter):
		for i in range(45):
			if not brakes.is_empty():
				break
			await physics_frame
		if not _check(brakes.size() == 1 and is_equal_approx(brakes[0].after.length(), brakes[0].before.length() * 0.45) and ground.health == 28.0, "混合制动场须真实减速"):
			return false
	else:
		await _frames(3)
	_click(cargo.position)
	await _frames(100)
	return _check(not is_instance_valid(ground) and not hits.is_empty() and is_instance_valid(air) and air.health == 24.0 and objective.active_enemy_count == 1 and not objective.room_is_cleared, "地面守卫死亡后仍需处理悬空守卫")

# 移动进入射程，等敌人真实发射，通过普通右键输入支付折轨成本并回击。
func _clear_air(room: Node, approach_frames: int = 55) -> bool:
	if not await _return_guard_shot(room, room.get_node("EnemyB"), approach_frames):
		return false
	return _check(room.get_node("CombatRoom").room_is_cleared, "两类敌人均须由真实物理伤害清除")

# 中继舱允许先清空中守卫，回击本身与整房清场分开检查。
func _return_guard_shot(room: Node, air: RigidBody2D, approach_frames: int) -> bool:
	var player: CharacterBody2D = room.get_node("Player")
	var vector: Node = room.get_node("VectorSystem")
	var hits: Array[Dictionary] = []
	var air_id := air.get_instance_id()
	room.get_node("CombatSystem").enemy_impact.connect(func(source, enemy, damage):
		if enemy.get_instance_id() == air_id:
			hits.append({"id": source.get_instance_id(), "damage": damage}))
	if approach_frames > 0:
		await _move(approach_frames)
	await _frames(10)
	var shot: RigidBody2D
	for i in range(200):
		for child in room.get_children():
			if child is RigidBody2D and child.is_in_group("guard_projectiles") and not child.player_controlled:
				var distance: float = player.position.distance_to(child.position)
				if distance >= 200.0 and distance <= 280.0:
					shot = child
					break
		if is_instance_valid(shot):
			break
		await physics_frame
	if not _check(is_instance_valid(shot) and air.attacks_launched >= 1 and vector._can_control(shot), "须捕获悬空守卫实际发射的可控弹体"):
		return false
	var shot_id := shot.get_instance_id()
	_mouse(MOUSE_BUTTON_RIGHT, true, shot.position)
	await _frames(2)
	if not _check(vector.locked_target == shot, "真实输入锁定敌方弹体"):
		return false
	var quote: Dictionary = vector.quote_redirect(shot, air.position)
	var energy: float = vector.control_energy
	if not _check(quote.reason == "READY" and float(quote.cost) > 0.0, "须有真实付费折轨报价"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, false, air.position)
	await _frames(2)
	if not _check(vector.feedback == "REDIRECT APPLIED" and shot.player_controlled and is_equal_approx(energy - vector.control_energy, float(quote.cost)), "折轨真实扣费且转为玩家弹体"):
		return false
	await _frames(100)
	return _check(not is_instance_valid(air) and hits.size() == 1 and hits[0].id == shot_id and is_equal_approx(float(hits[0].damage), 24.0) and not player.is_disabled, "空中守卫应被折回的真实弹体击败")

func _clear_patrol(room: Node, encounter: int) -> bool:
	if not _check(_fresh_patrol(room, encounter), "新巡逻房间的敌人及布局必须正确"):
		return false
	if not await _clear_ground(room, encounter):
		return false
	return await _clear_air(room)

func _open_second_reward(game: Node, first: Driver.Upgrade) -> bool:
	var bay: Node = game.active_room
	var encounter: int = game._freight_encounter
	var seed_value: int = game._reward_seed
	if not await _clear_patrol(bay, encounter):
		return false
	if not _check(game.return_button != null and game.completed_rooms == 2, "全部守卫清除才提供第二奖励"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	var source: Node = game.upgrade_menu
	return _check(not is_instance_valid(bay) and source != null and source.route_selector == null and source.buttons.size() == 2 and source.offered_upgrades == Rewards.draw(seed_value, first) and game._freight_encounter == encounter and game._reward_seed == seed_value and get_nodes_in_group("guard_projectiles").is_empty(), "切换后清除旧场景弹体，保持本轮种子和抽样")

# 72 个实际输入样本：全部 36 套装备在两种混合布局中各运行一次，轮换四类首项奖励。
func _check_patrol_matrix() -> bool:
	var count := 0
	for drive in range(2):
		for vector in range(3):
			for reaction in range(2):
				for power in range(3):
					var indices: Array[int] = [drive, vector, reaction, power]
					var first: Driver.Upgrade = Rewards.POOL[(count >> 1) % Rewards.POOL.size()]
					for encounter in [Station.FreightEncounter.MIXED_PATROL, Station.FreightEncounter.MIXED_BRAKE]:
						var room := Route.create(1, Catalog.build(indices), true, Station.DispatchRoute.FREIGHT, encounter)
						room.get_node("VectorSystem").upgrade = first
						root.add_child(room)
						await _frames(4)
						if not await _clear_patrol(room, encounter):
							print("PATROL MATRIX FAILED ", indices, " first=", first, " encounter=", encounter)
							return false
						room.queue_free()
						await _ui_frames(3)
						count += 1
	print("PATROL MATRIX ", count, "/72 actual input paths")
	return _check(count == 72, "完整布局与装备覆盖")
