extends SceneTree
## P3：实际鼠标输入验证组合参数、能量预算和无效配置关闭。

const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Module = preload("res://scripts/equipment/vector_module.gd")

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

func _fixture(config: Driver) -> Node:
	var lab := (load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene).instantiate()
	lab.get_node("VectorSystem").driver_config = config
	var player := lab.get_node("Player") as CharacterBody2D
	player.position = Vector2(200, 350)
	var a := lab.get_node("MassA") as RigidBody2D
	var b := lab.get_node("MassB") as RigidBody2D
	a.position = Vector2(655, 350)
	b.position = Vector2(410, 280)
	b.mass = 2.6
	for body in [a, b]:
		body.gravity_scale = 0.0
		body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
		body.linear_damp = 0.0
		body.linear_velocity = Vector2.ZERO
	for node_name in ["EnemyA", "EnemyB", "EnemyProjectile"]:
		var body := lab.get_node(node_name) as RigidBody2D
		body.freeze = true
		body.position = Vector2(1800 + 80 * body.get_index(), 100)
	root.add_child(lab)
	return lab

func _run() -> void:
	if not await _check_combo():
		return
	if not await _check_invalid():
		return
	print("Vector Shift P3 equipment input checks passed")
	quit(0)

func _check_combo() -> bool:
	var resource := load("res://resources/equipment/laboratory_combo.tres") as Driver
	var config := Driver.new()
	config.driver_name = resource.driver_name
	for item in resource.modules:
		config.modules.append(item.duplicate() as Module)
	var lab := _fixture(config)
	var vector := lab.get_node("VectorSystem")
	var player := lab.get_node("Player") as CharacterBody2D
	var a := lab.get_node("MassA") as RigidBody2D
	var b := lab.get_node("MassB") as RigidBody2D
	await _frames(2)
	if not _check(vector.control_energy == 140.0 and vector._can_control(a) and not vector._can_control(b), "组合配置必须扩展距离、提高容量并降低质量上限"):
		return false
	# 修改源资源与返回的快照均不得改变当前房间的运行参数。
	config.modules[0].impulse_scale = 0.5
	var snapshot: Dictionary = vector.get_driver_stats()
	snapshot.max_energy = 999.0
	if not _check(vector.get_driver_stats().impulse_strength == 525.0 and vector.get_driver_stats().max_energy == 140.0, "运行中驱动器快照不得被外部修改"):
		return false
	_click(b.position)
	await _frames(2)
	if not _check(vector.feedback == "NO TARGET" and b.linear_velocity.is_zero_approx(), "超过装备质量上限的真实输入应拒绝"):
		return false
	_click(a.position)
	await _frames(2)
	if not _check(absf(a.linear_velocity.length() - 525.0) < 0.01, "真实冲击应使用装备后的强度"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "组合配置应允许超出基准距离的运动目标锁定"):
		return false
	var before := a.linear_velocity
	_mouse(MOUSE_BUTTON_RIGHT, false, a.position + Vector2(0, -160))
	await _frames(2)
	var after := a.linear_velocity
	var expected_cost := a.mass * before.distance_to(after) * 0.096
	if not _check(vector.feedback == "REDIRECT APPLIED" and after.y < -500.0 and absf(before.length() - after.length()) < 0.01 and absf(vector.control_energy - (140.0 - expected_cost)) < 0.01, "折轨必须保速并使用装备后成本"):
		return false
	var remaining: float = vector.control_energy
	# 仪表按装备容量显示本次实际扣费，不用固定的 100 作为上限。
	var energy_meter: ProgressBar = lab.get_node("Interface/RoomResources/Energy/Meter")
	if not _check(energy_meter.max_value == 140.0 and is_equal_approx(energy_meter.value, remaining), "能量条应显示实际折轨扣费和装备容量"):
		return false
	# 在同一固定夹具内将刚体放回可控区域，保留折轨后的实际速度。
	await process_frame
	PhysicsServer2D.body_set_state(a.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, Vector2(580, 350)))
	PhysicsServer2D.body_set_state(a.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, after)
	await _frames(2)
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "能量拒绝测试前必须成功锁定"):
		return false
	var previous := a.linear_velocity
	_mouse(MOUSE_BUTTON_RIGHT, false, a.position - previous.normalized() * 160.0)
	await _frames(2)
	if not _check(vector.feedback == "ENERGY LOW" and vector.locked_target == null and a.linear_velocity.is_equal_approx(previous) and is_equal_approx(vector.control_energy, remaining), "组合配置下能量不足不得改变速度或扣除能量"):
		return false
	# 普通玩家失效/重启不能重新充满驱动器。
	player.apply_damage(100.0)
	await _frames(2)
	var hull_meter: ProgressBar = lab.get_node("Interface/RoomResources/Hull/Meter")
	if not _check(hull_meter.value == 0.0, "玩家失效后耐久条应清空"):
		return false
	player.respawn()
	await _frames(2)
	if not _check(hull_meter.value == hull_meter.max_value and is_equal_approx(vector.control_energy, remaining), "玩家重启应恢复耐久条并保留房间能量预算"):
		return false
	print("COMBO impulse=", before.length(), " redirect_cost=", expected_cost, " energy=", remaining)
	lab.queue_free()
	await _frames(2)
	return true

func _check_invalid() -> bool:
	var config := Driver.new()
	var invalid := Module.new()
	config.modules.assign([invalid])
	var lab := _fixture(config)
	var vector := lab.get_node("VectorSystem")
	var body := lab.get_node("MassA") as RigidBody2D
	await _frames(2)
	_click(body.position)
	await _frames(2)
	if not _check(vector.get_driver_stats().is_empty() and vector.control_energy == 0.0 and vector.feedback == "INVALID DRIVER" and body.linear_velocity.is_zero_approx(), "非法装备不得恢复默认权限或执行冲击"):
		return false
	if not _check(not lab.get_node("Interface/RoomResources").visible, "非法装备不得显示有效的资源仪表"):
		return false
	lab.queue_free()
	await _frames(2)
	return true
