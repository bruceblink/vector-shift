extends SceneTree
## 通过 Viewport 正常输入和物理帧检查冲击、折轨与拒绝路径。

func _init() -> void:
	call_deferred("_run_check")

func _step() -> void:
	await physics_frame
	await physics_frame

# 测试夹具重置通过 PhysicsServer2D 更新刚体状态，避免物理同步覆盖节点坐标。
func _reset_body(body: RigidBody2D, point: Vector2, velocity: Vector2) -> void:
	await process_frame
	PhysicsServer2D.body_set_state(body.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, point))
	PhysicsServer2D.body_set_state(body.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, velocity)
	await _step()

func _mouse(button: MouseButton, pressed: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = point
	event.global_position = point
	root.push_input(event, true)

func _escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	root.push_input(event, true)

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition

func _run_check() -> void:
	var scene := load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene
	var lab := scene.instantiate()
	var vector := lab.get_node("VectorSystem")
	var player := lab.get_node("Player") as CharacterBody2D
	var mass_a := lab.get_node("MassA") as RigidBody2D
	var mass_b := lab.get_node("MassB") as RigidBody2D
	# 固定实验布局以隔离外部碰撞。目标仍由真实刚体 API 和鼠标事件驱动。
	player.global_position = Vector2(650, 280)
	mass_a.global_position = Vector2(920, 280)
	mass_a.gravity_scale = 0.0
	mass_a.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	mass_a.linear_damp = 0.0
	mass_a.linear_velocity = Vector2.ZERO
	mass_a.sleeping = false
	mass_b.global_position = Vector2(1600, 500)
	for name in ["EnemyA", "EnemyB", "EnemyProjectile"]:
		var body := lab.get_node(name) as RigidBody2D
		body.freeze = true
		body.global_position = Vector2(1800, 300)
	root.add_child(lab)
	await _step()
	if not _check(vector._can_control(mass_a), "MassA 应可操控"):
		return
	if not _check(not vector._can_control(mass_b), "超距目标应拒绝"):
		return
	mass_a.mass = 4.0
	if not _check(not vector._can_control(mass_a), "超质量目标应拒绝"):
		return
	mass_a.mass = 1.0
	_mouse(MOUSE_BUTTON_RIGHT, true, mass_a.global_position)
	await _step()
	if not _check(vector.feedback == "IMPULSE FIRST" and vector.locked_target == null, "静止目标不能折轨"):
		return
	_mouse(MOUSE_BUTTON_RIGHT, false, mass_a.global_position)
	await _step()
	_mouse(MOUSE_BUTTON_LEFT, true, mass_a.global_position)
	await _step()
	_mouse(MOUSE_BUTTON_LEFT, false, mass_a.global_position)
	if not _check(mass_a.linear_velocity.length() > vector.MIN_REDIRECT_SPEED, "HUD 范围内的真实左键应产生冲量"):
		return
	_mouse(MOUSE_BUTTON_RIGHT, true, mass_a.global_position)
	await _step()
	if not _check(vector.locked_target == mass_a, "真实右键应锁定运动目标"):
		return
	var before := mass_a.linear_velocity
	var energy_before: float = vector.control_energy
	_mouse(MOUSE_BUTTON_RIGHT, false, mass_a.global_position + Vector2(0, -160))
	await _step()
	var after := mass_a.linear_velocity
	var expected_cost: float = mass_a.mass * before.distance_to(after) * vector.REDIRECT_COST_SCALE
	if not _check(vector.feedback == "REDIRECT APPLIED" and after.y < -300.0, "右键释放应改变实际方向"):
		return
	if not _check(is_equal_approx(before.length(), after.length()), "折轨应保持释放时速率"):
		return
	if not _check(absf(energy_before - vector.control_energy - expected_cost) < 0.01, "成本应等于质量乘以速度矢量变化与系数"):
		return
	# 取消锁定后松开右键不得消耗能量或改变速度。
	await _reset_body(mass_a, Vector2(880, 280), Vector2(80, 0))
	_mouse(MOUSE_BUTTON_RIGHT, true, mass_a.global_position)
	await _step()
	if not _check(vector.locked_target == mass_a, "取消前应已锁定"):
		return
	energy_before = vector.control_energy
	_escape()
	await _step()
	_mouse(MOUSE_BUTTON_RIGHT, false, mass_a.global_position + Vector2(0, -100))
	await _step()
	if not _check(vector.locked_target == null and vector.feedback == "CANCELLED" and is_equal_approx(vector.control_energy, energy_before), "Esc 应无成本取消"):
		return
	# 锁定后超出距离必须自动释放，不得改变速度或消耗能量。
	_mouse(MOUSE_BUTTON_RIGHT, true, mass_a.global_position)
	await _step()
	if not _check(vector.locked_target == mass_a, "超距前应已锁定"):
		return
	await _reset_body(mass_a, Vector2(1600, 300), Vector2(80, 0))
	_mouse(MOUSE_BUTTON_RIGHT, false, Vector2(1700, 200))
	await _step()
	if not _check(vector.locked_target == null and vector.feedback == "TARGET LOST" and is_equal_approx(vector.control_energy, energy_before), "锁定后超距应无成本取消"):
		return
	await _check_rejections(lab, vector, player, mass_a)

func _check_rejections(lab: Node, vector: Node, player: CharacterBody2D, mass_a: RigidBody2D) -> void:
	# 能量不足必须保持当前速度和能量。
	await _reset_body(mass_a, Vector2(880, 280), Vector2(80, 0))
	vector.control_energy = 1.0
	_mouse(MOUSE_BUTTON_RIGHT, true, mass_a.global_position)
	await _step()
	if not _check(vector.locked_target == mass_a, "能量不足测试前应已锁定"):
		return
	var before := mass_a.linear_velocity
	_mouse(MOUSE_BUTTON_RIGHT, false, mass_a.global_position + Vector2(0, -100))
	await _step()
	if not _check(vector.feedback == "ENERGY LOW" and vector.locked_target == null and is_equal_approx(vector.control_energy, 1.0) and mass_a.linear_velocity.is_equal_approx(before), "能量不足时不得改变目标速度或能量"):
		return
	# 玩家失效应立即释放锁定，且禁用期间不接受新的冲击请求。
	_mouse(MOUSE_BUTTON_RIGHT, true, mass_a.global_position)
	await _step()
	if not _check(vector.locked_target == mass_a, "失效测试前应已锁定"):
		return
	player.apply_damage(100.0)
	_mouse(MOUSE_BUTTON_LEFT, true, mass_a.global_position)
	_mouse(MOUSE_BUTTON_LEFT, false, mass_a.global_position)
	await _step()
	if not _check(vector.feedback == "PLAYER DISABLED" and vector.locked_target == null and mass_a.linear_velocity.is_equal_approx(before), "失效玩家不得继续操控"):
		return
	player.respawn()
	await _step()
	# 被锁定刚体删除时，不能访问失效实例。
	_mouse(MOUSE_BUTTON_RIGHT, true, mass_a.global_position)
	await _step()
	if not _check(vector.locked_target == mass_a, "删除测试前应已锁定"):
		return
	mass_a.queue_free()
	await _step()
	_mouse(MOUSE_BUTTON_RIGHT, false, Vector2(900, 180))
	await _step()
	if not _check(vector.feedback == "TARGET LOST" and vector.locked_target == null and is_equal_approx(vector.control_energy, 1.0), "失效目标应安全取消"):
		return
	lab.queue_free()
	print("Vector Shift P1/P2 normal-input vector checks passed")
	quit(0)
