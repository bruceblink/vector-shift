extends SceneTree
## P4-S2C-1：真实鼠标输入、同帧冲量累积、速度边界与连续碰撞检测。
const Route = preload("res://scripts/world/laboratory_route.gd")
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Catalog = preload("res://scripts/equipment/equipment_catalog.gd")
const SHOT = preload("res://scenes/physics/guard_projectile.tscn")

func _init() -> void:
	call_deferred("_run")

func _frames(n: int) -> void:
	for i in range(n):
		await physics_frame

func _check(ok: bool, message: String) -> bool:
	if not ok:
		push_error(message)
		quit(1)
	return ok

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

func _training(config: Driver = null, initial: Vector2 = Vector2.ZERO) -> Node:
	var lab := Route.create(0, config if config != null else Driver.new())
	lab.get_node("Player").position = Vector2(250, 575)
	var body := lab.get_node("MassA") as RigidBody2D
	body.position = Vector2(340, 575)
	body.linear_velocity = initial
	# 隔离可选教学物体，保留真实房间墙体与物理系统。
	lab.get_node("ElasticPuck").position = Vector2(1100, 300)
	root.add_child(lab)
	return lab

func _run() -> void:
	if not await _burst_and_wall():
		return
	if not await _same_frame_redirect():
		return
	if not await _angled_impulse():
		return
	if not await _external_speed():
		return
	if not await _high_speed_enemy():
		return
	if not await _lightweight_shot():
		return
	print("Vector Shift P4 physics stability checks passed")
	quit(0)

func _burst_and_wall() -> bool:
	var lab := _training()
	var body := lab.get_node("MassA") as RigidBody2D
	var vector := lab.get_node("VectorSystem")
	var accepted: Array[float] = []
	var wall_hits := [0]
	vector.impulse_applied.connect(func(target, impulse):
		if target == body:
			accepted.append(impulse.length())
	)
	body.body_entered.connect(func(other):
		if other.name == &"RightBoundary":
			wall_hits[0] += 1
	)
	await _frames(2)
	var origin := body.position
	for i in range(24):
		_click(origin)
	await _frames(2)
	if not _check(accepted.size() == 4 and absf(accepted[3] - 140.0) < 0.05 and absf(body.linear_velocity.length() - 1400.0) < 0.05 and vector.feedback == "SPEED LIMIT" and vector.control_energy == 100.0, "同帧 24 次冲击只允许三次完整及一次限幅冲量"):
		return false
	if not _check(absf(accepted[0] - 420.0) < 0.01 and absf(accepted[1] - 420.0) < 0.01 and absf(accepted[2] - 420.0) < 0.01, "未触及速度限制的冲量不能缩水"):
		return false
	var max_x := body.position.x
	for i in range(85):
		await physics_frame
		max_x = maxf(max_x, body.position.x)
		if not _check(body.position.is_finite() and body.linear_velocity.is_finite() and body.position.x <= 1280.1, "高速物体必须保持在路线墙体内"):
			return false
	if not _check(wall_hits[0] >= 1 and body.position.x < 1280.0 and body.continuous_cd == RigidBody2D.CCD_MODE_CAST_SHAPE, "必须实际接触墙体，不能仅凭位置判定"):
		return false
	print("BURST 24 -> ", accepted.size(), " impulses=", accepted, " maximum_x=", max_x, " wall_contacts=", wall_hits[0])
	await _dispose(lab)
	return true

func _same_frame_redirect() -> bool:
	var lab := _training()
	var body := lab.get_node("MassA") as RigidBody2D
	var vector := lab.get_node("VectorSystem")
	var paid: Array[float] = []
	vector.redirect_committed.connect(func(_target, before, after, cost):
		paid.append(cost)
		paid.append(before.length())
		paid.append(after.length())
	)
	await _frames(2)
	var point := body.position
	_click(point)
	_mouse(MOUSE_BUTTON_RIGHT, true, point)
	_mouse(MOUSE_BUTTON_RIGHT, false, point + Vector2(0, -160))
	await _frames(2)
	var expected := 420.0 * sqrt(2.0) * 0.12
	if not _check(paid.size() == 3 and absf(paid[0] - expected) < 0.05 and absf(paid[1] - 420.0) < 0.05 and absf(paid[2] - 420.0) < 0.05 and absf(body.linear_velocity.length() - 420.0) < 0.05 and body.linear_velocity.y < -419.0 and absf(vector.control_energy - (100.0 - expected)) < 0.05, "同一物理步的冲击与折轨必须使用即时物理速度及实际扣费"):
		return false
	print("SAME FRAME redirect_cost=", paid[0], " speed=", paid[2])
	await _dispose(lab)
	return true

func _angled_impulse() -> bool:
	# 初始速度与请求方向不共线：按真实矢量和限幅，不能按速率差简单截断。
	var lab := _training(Catalog.build([1, 0, 0, 0]), Vector2(0, -1300))
	var body := lab.get_node("MassA") as RigidBody2D
	var vector := lab.get_node("VectorSystem")
	await _frames(2)
	var before: Vector2 = PhysicsServer2D.body_get_state(body.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY)
	var perpendicular: Dictionary = vector.quote_impulse(body, Vector2.RIGHT)
	var expected := sqrt(1400.0 * 1400.0 - 1300.0 * 1300.0)
	if not _check(perpendicular.reason == "READY" and perpendicular.limited and absf(perpendicular.impulse.length() - expected) < 0.05, "垂直方向必须按矢量和计算剩余冲量"):
		return false
	if not _check(vector.quote_impulse(body, Vector2.DOWN).impulse.length() == 525.0 and body.linear_velocity.is_equal_approx(before), "反向冲击允许降低速率，报价不可改变状态"):
		return false
	var accepted: Array[Vector2] = []
	vector.impulse_applied.connect(func(_target, impulse): accepted.append(impulse))
	_click(body.position)
	await _frames(2)
	if not _check(accepted.size() == 1 and accepted[0].length() < 525.0 and absf(body.linear_velocity.length() - 1400.0) < 0.1 and body.linear_velocity.is_equal_approx(before + accepted[0] / body.mass), "斜向实际冲量必须保持施加方向并满足速度上限"):
		return false
	print("ANGLE perpendicular_budget=", expected, " actual_impulse=", accepted[0].length())
	await _dispose(lab)
	return true

func _external_speed() -> bool:
	# 入树前设置外部高速样本，验证限幅不会强制抹掉既有动量。
	var lab := _training(Driver.new(), Vector2(1500, 0))
	var body := lab.get_node("MassA") as RigidBody2D
	var vector := lab.get_node("VectorSystem")
	var applied := [0]
	vector.impulse_applied.connect(func(_target, _impulse): applied[0] += 1)
	await _frames(2)
	_click(body.position)
	await _frames(1)
	if not _check(applied[0] == 0 and vector.feedback == "SPEED LIMIT" and absf(body.linear_velocity.length() - 1500.0) < 0.05 and vector.control_energy == 100.0, "外部高速状态只能拒绝额外冲量，不能修改既有速度"):
		return false
	var point := body.position
	_mouse(MOUSE_BUTTON_RIGHT, true, point)
	_mouse(MOUSE_BUTTON_RIGHT, false, point + Vector2(180, -20))
	await _frames(2)
	if not _check(vector.feedback == "REDIRECT APPLIED" and absf(body.linear_velocity.length() - 1500.0) < 0.05 and vector.control_energy < 100.0, "外部高速物体仍可按原成本折轨且保持速率"):
		return false
	print("EXTERNAL motion_speed=", body.linear_velocity.length(), " remaining_energy=", vector.control_energy)
	await _dispose(lab)
	return true

func _high_speed_enemy() -> bool:
	var lab := Route.create(1, Driver.new())
	var player := lab.get_node("Player") as CharacterBody2D
	var body := lab.get_node("MassA") as RigidBody2D
	var target := lab.get_node("EnemyA") as RigidBody2D
	player.position = Vector2(200, 575)
	body.position = Vector2(310, 575)
	target.position = Vector2(650, 575)
	for node in [body, target]:
		node.gravity_scale = 0.0
		node.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
		node.linear_damp = 0.0
	target.behavior = target.Behavior.PASSIVE
	for name in ["MassB", "EnemyB", "EnemyProjectile"]:
		var other := lab.get_node(name) as RigidBody2D
		other.freeze = true
		other.position = Vector2(1800 + other.get_index() * 80, 200)
	var hit_events: Array[float] = []
	lab.get_node("CombatSystem").enemy_impact.connect(func(source, enemy, damage):
		if source == body and enemy == target:
			hit_events.append(damage)
	)
	root.add_child(lab)
	await _frames(2)
	for i in range(24):
		_click(body.position)
	await _frames(30)
	if not _check(not is_instance_valid(target) and hit_events.size() == 1 and absf(hit_events[0] - 40.0) < 0.01 and player.health == 100.0, "限幅后的高速物体必须真实击中敌人，且不得重复结算伤害"):
		return false
	print("HIGH SPEED hit_damage=", hit_events[0])
	await _dispose(lab)
	return true

func _lightweight_shot() -> bool:
	var lab := Route.create(0, Catalog.build([1, 0, 0, 0]))
	var player := lab.get_node("Player") as CharacterBody2D
	player.position = Vector2(200, 575)
	lab.get_node("MassA").position = Vector2(700, 300)
	var shot := SHOT.instantiate() as RigidBody2D
	shot.position = Vector2(310, 575)
	shot.linear_velocity = Vector2(360, 0)
	lab.add_child(shot, true)
	root.add_child(lab)
	var vector := lab.get_node("VectorSystem")
	var accepted: Array[float] = []
	vector.impulse_applied.connect(func(target, impulse):
		if target == shot:
			accepted.append(impulse.length())
	)
	await _frames(2)
	for i in range(12):
		_click(shot.position)
	await _frames(2)
	if not _check(accepted.size() == 1 and absf(accepted[0] - 416.0) < 0.05 and absf(shot.linear_velocity.length() - 1400.0) < 0.05 and shot.player_controlled and vector.control_energy == 100.0, "驱动增幅器与轻质动态弹体必须使用真实质量限幅"):
		return false
	var id := shot.get_instance_id()
	await _frames(70)
	if not _check(not is_instance_valid(shot) and not lab.get_node("CombatSystem").velocity_samples.has(id) and not lab.get_node("MotionFeedback")._trails.has(id), "高速动态弹体撞墙后必须回收并清理采样与轨迹"):
		return false
	print("SHOT limited_impulse=", accepted[0], " retired=true")
	await _dispose(lab)
	return true
