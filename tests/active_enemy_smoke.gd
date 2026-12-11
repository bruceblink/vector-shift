extends SceneTree
## P4-S2B-2B：通过实际物理和玩家输入验收两种主动敌人，不模拟击杀。
const Route = preload("res://scripts/world/laboratory_route.gd")
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Catalog = preload("res://scripts/equipment/equipment_catalog.gd")

var warnings: Array[Dictionary] = []
var launches: Array[int] = []
var interrupts := 0
var player_hits := 0
var enemy_hits: Array[Dictionary] = []

func _init() -> void:
	call_deferred("_run")

func _frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition

func _fixture(air: bool, config: Driver = null) -> Node:
	# 仅在入树前调整隔离夹具，敌人采用正常路线配置的真实行为。
	var lab := Route.create(3 if air else 1, config if config != null else Driver.new())
	var player := lab.get_node("Player") as CharacterBody2D
	var enemy := lab.get_node("EnemyB" if air else "EnemyA") as RigidBody2D
	player.position = Vector2(650, 575) if air else Vector2(200, 575)
	enemy.position = Vector2(950, 450) if air else Vector2(340, 575)
	for name in ["MassA", "MassB", "EnemyA" if air else "EnemyB", "EnemyProjectile"]:
		var body := lab.get_node(name) as RigidBody2D
		body.freeze = true
		body.position = Vector2(1800 + body.get_index() * 80, 200)
	return lab

func _start_fixture(lab: Node, air: bool) -> void:
	warnings.clear()
	launches.clear()
	interrupts = 0
	player_hits = 0
	enemy_hits.clear()
	var enemy := lab.get_node("EnemyB" if air else "EnemyA")
	enemy.attack_warning.connect(func(direction, duration):
		warnings.append({"frame": Engine.get_physics_frames(), "direction": direction, "duration": duration})
	)
	enemy.attack_launched.connect(func(): launches.append(Engine.get_physics_frames()))
	enemy.attack_interrupted.connect(func(): interrupts += 1)
	root.add_child(lab)
	lab.get_node("Player").health_changed.connect(func(hull, _maximum):
		if hull < 100.0:
			player_hits += 1
	)
	lab.get_node("CombatSystem").enemy_impact.connect(func(source, target, damage):
		enemy_hits.append({"source": source.name, "target": target.name, "damage": damage})
	)

func _wait_warning(limit: int = 60) -> bool:
	for i in range(limit):
		await physics_frame
		if not warnings.is_empty():
			return true
	return false

func _mouse(button: MouseButton, pressed: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = point
	event.global_position = point
	root.push_input(event, true)

func _click(point: Vector2) -> void:
	_mouse(MOUSE_BUTTON_LEFT, true, point)
	_mouse(MOUSE_BUTTON_LEFT, false, point)

func _dispose(lab: Node) -> void:
	lab.queue_free()
	await _frames(2)

func _run() -> void:
	if not await _ground_charge():
		return
	if not await _ground_interrupted():
		return
	if not await _ground_evade():
		return
	if not await _air_shot():
		return
	if not await _air_evade():
		return
	if not await _redirect_shot():
		return
	if not await _air_blocked_and_disabled():
		return
	if not await _air_capacity_and_lifetime():
		return
	print("Vector Shift P4 active enemy behavior checks passed")
	quit(0)

func _ground_charge() -> bool:
	var lab := _fixture(false)
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	var player := lab.get_node("Player")
	_start_fixture(lab, false)
	if not _check(await _wait_warning(), "落地地面守卫必须进入蓄力"):
		return false
	if not _check(warnings[0].direction.is_equal_approx(Vector2.LEFT) and is_equal_approx(warnings[0].duration, 0.6) and launches.is_empty(), "冲撞方向和 0.6 秒预警必须明确"):
		return false
	var origin := enemy.position
	await _frames(25)
	if not _check(launches.is_empty() and enemy.position.distance_to(origin) < 1.0 and player.health == 100.0, "预警期间不得提前移动或伤害"):
		return false
	await _frames(85)
	if not _check(launches.size() == 1 and launches[0] - int(warnings[0].frame) >= 36 and interrupts == 0 and enemy.position.x < origin.x - 80.0, "地面守卫必须完成真实冲撞并进入冷却"):
		return false
	if not _check(player.health > 70.0 and player.health < 95.0 and player_hits == 1, "冲撞真实接触须恰好伤害一次"):
		return false
	print("GROUND warning_frames=", launches[0] - int(warnings[0].frame), " hull=", player.health)
	await _dispose(lab)
	return true

func _ground_interrupted() -> bool:
	var lab := _fixture(false)
	var a := lab.get_node("MassA") as RigidBody2D
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	a.freeze = false
	a.position = Vector2(250, 575)
	a.gravity_scale = 0.0
	a.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	a.linear_damp = 0.0
	_start_fixture(lab, false)
	if not _check(await _wait_warning(), "受击打断测试需要已蓄力的守卫"):
		return false
	_click(a.position)
	await _frames(60)
	if not _check(is_instance_valid(enemy) and enemy.health < enemy.max_health and enemy.health > 0.0 and interrupts == 1 and launches.is_empty() and enemy_hits.size() == 1, "真实刚体损伤必须取消蓄力，不覆写撞击速度"):
		return false
	print("INTERRUPT actual_damage=", enemy_hits[0].damage)
	await _dispose(lab)
	return true

func _ground_evade() -> bool:
	var lab := _fixture(false)
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	var player := lab.get_node("Player")
	_start_fixture(lab, false)
	if not _check(await _wait_warning(), "闪避测试需要真实预警"):
		return false
	# 在预警后段正常跳跃，避开固定水平方向的冲撞。
	await _frames(26)
	Input.action_press("jump")
	await _frames(1)
	Input.action_release("jump")
	await _frames(70)
	if not _check(launches.size() == 1 and enemy.position.x < 300.0 and player.health == 100.0 and player_hits == 0, "正常跳跃必须能躲开冲撞"):
		return false
	print("GROUND evade hull=", player.health)
	await _dispose(lab)
	return true

func _air_shot() -> bool:
	var lab := _fixture(true)
	var enemy := lab.get_node("EnemyB")
	var player := lab.get_node("Player")
	_start_fixture(lab, true)
	if not _check(await _wait_warning(), "悬空守卫必须正常锁定射击方向"):
		return false
	if not _check(is_equal_approx(warnings[0].duration, 0.75) and get_nodes_in_group("guard_projectiles").is_empty(), "射击必须先预警"):
		return false
	await _frames(38)
	if not _check(launches.is_empty() and player.health == 100.0, "预警结束前不得生成弹体或伤害玩家"):
		return false
	await _frames(80)
	if not _check(launches.size() == 1 and launches[0] - int(warnings[0].frame) >= 45 and player.health == 82.0 and player_hits == 1 and enemy.health == enemy.max_health and get_nodes_in_group("guard_projectiles").is_empty(), "实体弹体必须命中一次且不得误伤发射者"):
		return false
	print("AIR warning_frames=", launches[0] - int(warnings[0].frame), " hull=", player.health)
	await _dispose(lab)
	return true

func _air_evade() -> bool:
	var lab := _fixture(true)
	var enemy := lab.get_node("EnemyB")
	var player := lab.get_node("Player")
	_start_fixture(lab, true)
	if not _check(await _wait_warning(), "射击闪避需要预警"):
		return false
	var direction: Vector2 = warnings[0].direction
	Input.action_press("move_left")
	await _frames(40)
	Input.action_release("move_left")
	await _frames(80)
	if not _check(launches.size() == 1 and enemy.attack_direction.is_equal_approx(direction) and player.health == 100.0 and player_hits == 0, "预警锁定方向不得自动跟踪，移动应可避开"):
		return false
	print("AIR evade hull=", player.health)
	await _dispose(lab)
	return true

func _redirect_shot() -> bool:
	var lab := _fixture(true, Catalog.build([0, 0, 1, 0]))
	var enemy := lab.get_node("EnemyB") as RigidBody2D
	var player := lab.get_node("Player")
	var vector := lab.get_node("VectorSystem")
	var combat := lab.get_node("CombatSystem")
	_start_fixture(lab, true)
	var shot: RigidBody2D
	for i in range(110):
		await physics_frame
		var shots := get_nodes_in_group("guard_projectiles")
		if not shots.is_empty() and shots[0].position.x < 880.0:
			shot = shots[0] as RigidBody2D
			break
	if not _check(is_instance_valid(shot) and vector._can_control(shot) and not shot.player_controlled and shot.get_collision_exceptions().has(enemy) and combat.velocity_samples.has(shot.get_instance_id()), "动态弹体必须接入真实碰撞采样与矢量目标"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, true, shot.position)
	await _frames(2)
	if not _check(vector.locked_target == shot, "动态弹体必须可通过真实输入锁定"):
		return false
	var cost: float = vector.quote_redirect(shot, enemy.position).cost
	_mouse(MOUSE_BUTTON_RIGHT, false, enemy.position)
	await _frames(2)
	if not _check(vector.feedback == "REDIRECT APPLIED" and shot.player_controlled and not shot.get_collision_exceptions().has(enemy) and absf(vector.control_energy - (100.0 - cost)) < 0.05, "折轨后解除阵营豁免并支付真实成本"):
		return false
	await _frames(35)
	if not _check(not is_instance_valid(enemy) and player.health == 100.0 and player_hits == 0 and enemy_hits.size() == 1 and String(enemy_hits[0].source).begins_with("GuardProjectile") and absf(enemy_hits[0].damage - 24.0) < 0.01, "反射弹体须真实击败守卫，不能模拟击杀或误伤玩家"):
		return false
	if not _check(absf(vector.control_energy - (100.0 - cost * 0.75)) < 0.05, "动态弹体真实伤害须兼容已有一次性反应回收"):
		return false
	print("REFLECT cost=", cost, " actual_damage=", enemy_hits[0].damage, " remaining_energy=", vector.control_energy)
	await _dispose(lab)
	return true

func _air_blocked_and_disabled() -> bool:
	var lab := _fixture(true)
	var player := lab.get_node("Player")
	var enemy := lab.get_node("EnemyB")
	var wall := StaticBody2D.new()
	wall.position = Vector2(800, 512)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(30, 180)
	var collider := CollisionShape2D.new()
	collider.shape = shape
	wall.add_child(collider)
	lab.add_child(wall)
	_start_fixture(lab, true)
	await _frames(70)
	if not _check(warnings.is_empty() and launches.is_empty(), "遮挡必须阻止射击蓄力"):
		return false
	wall.queue_free()
	if not _check(await _wait_warning(), "遮挡移除后必须恢复正常预警"):
		return false
	# 隔离测试直接设置玩家失效，验证预警取消，不用此路径模拟战斗结果。
	player.apply_damage(100.0)
	await _frames(65)
	if not _check(interrupts == 1 and launches.is_empty() and enemy.attacks_launched == 0 and get_nodes_in_group("guard_projectiles").is_empty(), "失效玩家不得收到尚未释放的攻击"):
		return false
	print("AIR obstruction and disabled interruption passed")
	await _dispose(lab)
	return true

func _air_capacity_and_lifetime() -> bool:
	var lab := _fixture(true)
	var enemy := lab.get_node("EnemyB")
	var projectile_scene := preload("res://scenes/physics/guard_projectile.tscn")
	# 预置同房三枚受限弹体用于容量与生存期边界，另由其他测试验证实际发射。
	for i in range(3):
		var shot := projectile_scene.instantiate() as RigidBody2D
		shot.position = Vector2(100 + i * 40, 350)
		shot.freeze = true
		lab.add_child(shot, true)
	_start_fixture(lab, true)
	await _frames(90)
	if not _check(warnings.is_empty() and launches.is_empty() and get_nodes_in_group("guard_projectiles").size() == 3, "满容量不得新增射击预警或弹体"):
		return false
	await _frames(155)
	if not _check(get_nodes_in_group("guard_projectiles").is_empty(), "超出生存期的动态弹体必须全部回收"):
		return false
	if not _check(await _wait_warning() and enemy.attacks_launched == 0, "容量释放后恢复正常预警而非立即发射"):
		return false
	await _dispose(lab)
	print("AIR room capacity and projectile lifetime passed")
	return true
