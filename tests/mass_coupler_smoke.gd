extends SceneTree
## 重载耦合器的实际操控验证：超基准质量可控、缩短距离、折轨成本仍按真实速度变化计算。

const Catalog = preload("res://scripts/equipment/equipment_catalog.gd")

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

func _run() -> void:
	var lab := (load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene).instantiate()
	var vector := lab.get_node("VectorSystem")
	vector.driver_config = Catalog.build([0, 2, 0, 0])
	var player := lab.get_node("Player") as CharacterBody2D
	player.position = Vector2(200, 350)
	var heavy := lab.get_node("MassA") as RigidBody2D
	var distant := lab.get_node("MassB") as RigidBody2D
	heavy.position = Vector2(430, 350)
	heavy.mass = 3.8
	distant.position = Vector2(580, 350)
	for body in [heavy, distant]:
		body.gravity_scale = 0.0
		body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
		body.linear_damp = 0.0
		body.linear_velocity = Vector2.ZERO
	for name in ["EnemyA", "EnemyB", "EnemyProjectile"]:
		var body := lab.get_node(name) as RigidBody2D
		body.freeze = true
		body.position = Vector2(1800 + 80 * body.get_index(), 100)
	root.add_child(lab)
	await _frames(2)
	_click(distant.position)
	await _frames(2)
	if not _check(vector.feedback == "NO TARGET" and distant.linear_velocity.is_zero_approx(), "缩短后的控制距离必须实际拒绝原基准范围内远目标"):
		return
	_click(heavy.position)
	await _frames(2)
	var expected_speed := 420.0 / 3.8
	if not _check(vector.feedback == "IMPULSE APPLIED" and absf(heavy.linear_velocity.length() - expected_speed) < 0.01, "超过基准质量的重载物体必须能获得真实冲量"):
		return
	_mouse(MOUSE_BUTTON_RIGHT, true, heavy.position)
	await _frames(2)
	if not _check(vector.locked_target == heavy, "重载物体必须可锁定"):
		return
	var before := heavy.linear_velocity
	_mouse(MOUSE_BUTTON_RIGHT, false, heavy.position + Vector2(0, -160))
	await _frames(2)
	var after := heavy.linear_velocity
	var expected_cost := heavy.mass * before.distance_to(after) * 0.138
	if not _check(vector.feedback == "REDIRECT APPLIED" and after.y < -100.0 and absf(before.length() - after.length()) < 0.01 and absf(vector.control_energy - (100.0 - expected_cost)) < 0.01, "重载折轨必须使用新成本且保持速率"):
		return
	print("MASS COUPLER mass=", heavy.mass, " speed=", before.length(), " cost=", expected_cost, " remaining=", vector.control_energy)
	print("Vector Shift P3 mass coupler input checks passed")
	lab.queue_free()
	await process_frame
	quit(0)
