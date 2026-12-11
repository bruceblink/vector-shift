extends SceneTree
## 固定物理夹具验证真实接触前速度采样、双向事件去重和动量传递。

var impact_events := 0
var total_damage := 0.0

func _init() -> void:
	call_deferred("_run")

func _frames(count: int) -> void:
	for i in range(count):
		await physics_frame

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

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition

func _fixture(mode: String) -> Node:
	var lab := (load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene).instantiate()
	var player := lab.get_node("Player") as CharacterBody2D
	player.position = Vector2(200, 540)
	var a := lab.get_node("MassA") as RigidBody2D
	var b := lab.get_node("MassB") as RigidBody2D
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	a.position = Vector2(350, 540)
	enemy.position = Vector2(510, 540)
	b.position = Vector2(1800, 300)
	for body in [a, b, enemy]:
		body.gravity_scale = 0.0
		body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
		body.linear_damp = 0.0
		body.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	for node_name in ["EnemyB", "EnemyProjectile"]:
		var body := lab.get_node(node_name) as RigidBody2D
		body.freeze = true
		body.position = Vector2(1800, 100) if node_name == "EnemyB" else Vector2(2000, 100)
	if mode == "slow":
		a.position = Vector2(440, 540)
		enemy.position = Vector2(510, 540)
		a.linear_velocity = Vector2(50, 0)
	elif mode == "redirect":
		enemy.position = Vector2(420, 350)
		b.freeze = true
	elif mode == "chain":
		b.position = Vector2(470, 540)
		enemy.position = Vector2(575, 540)
	else:
		b.freeze = true
	impact_events = 0
	total_damage = 0.0
	root.add_child(lab)
	lab.get_node("CombatSystem").collision_resolved.connect(func(_enemy, damage, _remaining):
		impact_events += 1
		total_damage += damage
	)
	return lab

func _run() -> void:
	if not await _check_fast_impact():
		return
	if not await _check_slow_impact():
		return
	if not await _check_transmission():
		return
	if not await _check_redirect_impact():
		return
	if not await _check_projectile_impact():
		return
	if not await _check_enemy_player_impact():
		return
	print("Vector Shift P2 impact physics checks passed")
	quit(0)

func _check_fast_impact() -> bool:
	var lab := _fixture("fast")
	var a := lab.get_node("MassA") as RigidBody2D
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	var combat := lab.get_node("CombatSystem")
	await _frames(2)
	_click(a.position)
	await _frames(26)
	var valid := _check(is_instance_valid(enemy) and absf(total_damage - 38.4) < 0.5 and impact_events == 1 and combat.chain_count == 1, "420 px/s 冲击必须按碰撞前速度结算一次约 38.4 点伤害")
	if not valid:
		return false
	if not _check(enemy.linear_velocity.length() > 100.0 and a.linear_velocity.distance_to(enemy.linear_velocity) < 30.0, "真实碰撞必须传递动量；碰撞后相对速度应明显降低"):
		return false
	print("FAST impact=", total_damage, " chain=", combat.chain_count)
	lab.queue_free()
	await _frames(2)
	return true

func _check_slow_impact() -> bool:
	var lab := _fixture("slow")
	var a := lab.get_node("MassA") as RigidBody2D
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	var combat := lab.get_node("CombatSystem")
	await _frames(65)
	if not _check(enemy.linear_velocity.length() > 10.0 and a.linear_velocity.length() < 40.0, "低速样本必须发生真实动量传递"):
		return false
	if not _check(is_equal_approx(enemy.health, enemy.max_health) and impact_events == 0 and combat.chain_count == 0, "低于阈值的真实碰撞不得产生伤害或连锁"):
		return false
	print("SLOW impact=", total_damage, " chain=", combat.chain_count)
	lab.queue_free()
	await _frames(2)
	return true

func _check_transmission() -> bool:
	var lab := _fixture("chain")
	var a := lab.get_node("MassA") as RigidBody2D
	var b := lab.get_node("MassB") as RigidBody2D
	var combat := lab.get_node("CombatSystem")
	await _frames(2)
	_click(a.position)
	await _frames(2)
	_click(a.position)
	await _frames(65)
	if not _check(b.linear_velocity.length() > 80.0 and impact_events >= 1 and total_damage > 5.0 and combat.chain_count >= 2, "正常输入必须通过 A 到 B 的动量传递造成真实敌人伤害"):
		return false
	print("TRANSMISSION impact=", total_damage, " chain=", combat.chain_count)
	lab.queue_free()
	await _frames(2)
	return true


func _check_redirect_impact() -> bool:
	var lab := _fixture("redirect")
	var a := lab.get_node("MassA") as RigidBody2D
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	var vector := lab.get_node("VectorSystem")
	var combat := lab.get_node("CombatSystem")
	await _frames(2)
	_click(a.position)
	await _frames(3)
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "折轨攻击必须先锁定仍在运动的刚体"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, false, enemy.position)
	await _frames(2)
	if not _check(vector.feedback == "REDIRECT APPLIED" and vector.control_energy < vector.MAX_ENERGY and a.linear_velocity.y < -300.0, "正常折轨应改变方向并消耗能量"):
		return false
	await _frames(35)
	if not _check(impact_events == 1 and total_damage > 37.0 and combat.chain_count == 1, "折轨后必须由真实碰撞产生敌人伤害"):
		return false
	print("REDIRECT impact=", total_damage, " energy=", vector.control_energy, " chain=", combat.chain_count)
	lab.queue_free()
	await _frames(2)
	return true

# 验证敌方弹体与 Combat System 并存时不会对玩家重复结算。
func _check_projectile_impact() -> bool:
	var lab := (load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene).instantiate()
	var player := lab.get_node("Player") as CharacterBody2D
	var projectile := lab.get_node("EnemyProjectile") as RigidBody2D
	player.position = Vector2(200, 575)
	projectile.position = Vector2(310, 575)
	projectile.gravity_scale = 0.0
	projectile.linear_velocity = Vector2(-280, 0)
	projectile.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	projectile.linear_damp = 0.0
	for node_name in ["MassA", "MassB", "EnemyA", "EnemyB"]:
		var body := lab.get_node(node_name) as RigidBody2D
		body.freeze = true
		body.position = Vector2(1600 + 80 * body.get_index(), 300)
	root.add_child(lab)
	await _frames(30)
	if not _check(not is_instance_valid(projectile) and is_equal_approx(player.health, 82.0), "真实弹体命中必须只扣除一次 18 点生命"):
		return false
	print("PROJECTILE player hull=", player.health)
	lab.queue_free()
	await _frames(2)
	return true

func _check_enemy_player_impact() -> bool:
	var lab := (load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene).instantiate()
	var player := lab.get_node("Player") as CharacterBody2D
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	player.position = Vector2(200, 575)
	enemy.position = Vector2(340, 575)
	enemy.gravity_scale = 0.0
	enemy.linear_velocity = Vector2(-300, 0)
	enemy.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	enemy.linear_damp = 0.0
	for node_name in ["MassA", "MassB", "EnemyProjectile", "EnemyB"]:
		var body := lab.get_node(node_name) as RigidBody2D
		body.freeze = true
		body.position = Vector2(1600 + 80 * body.get_index(), 300)
	root.add_child(lab)
	var damage_events: Array[float] = []
	player.health_changed.connect(func(hull, _maximum): damage_events.append(hull))
	await _frames(35)
	# CharacterBody2D 的 move_and_slide 会影响接触时的相对速度，因此检查实际伤害范围。
	if not _check(player.health > 80.0 and player.health < 95.0 and damage_events.size() == 1 and is_equal_approx(enemy.health, enemy.max_health), "高速敌人接触必须仅伤害玩家一次且不误伤敌人"):
		return false
	print("ENEMY CONTACT player hull=", player.health)
	lab.queue_free()
	await _frames(2)
	return true
