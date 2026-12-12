extends SceneTree
## P4-S2B-2A：验证轻质弹性刚体、有限减速冲量与动量开关的真实物理行为。
const Route = preload("res://scripts/world/laboratory_route.gd")
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const SWITCH = preload("res://scenes/world/momentum_switch.tscn")
var brakes: Array[Dictionary] = []
var activations: Array[Dictionary] = []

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

func _click(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = point
	event.global_position = point
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)

func _run() -> void:
	if not await _training_puck():
		return
	if not await _relay_switch():
		return
	if not await _switch_gate():
		return
	if not await _switch_rejections():
		return
	print("Vector Shift P4 object and environment interaction checks passed")
	quit(0)

func _training_puck() -> bool:
	var lab := Route.create(0, Driver.new())
	var puck := lab.get_node("ElasticPuck") as RigidBody2D
	var field := lab.get_node("BrakingField")
	var player := lab.get_node("Player") as CharacterBody2D
	var vector := lab.get_node("VectorSystem")
	if not _check(is_equal_approx(puck.mass, 0.75) and is_equal_approx(puck.physics_material_override.bounce, 0.85) and puck.is_in_group("kinetic_objects"), "轻质弹性刚体必须使用真实物理材质"):
		return false
	brakes.clear()
	field.braked.connect(func(body, before, after):
		brakes.append({"id":body.get_instance_id(), "before":before, "after":after})
	)
	root.add_child(lab)
	await _frames(2)
	if not _check(not vector._can_control(puck), "初始远处弹性刚体不可直接操控"):
		return false
	Input.action_press("move_right")
	await _frames(100)
	Input.action_release("move_right")
	await _frames(20)
	if not _check(vector._can_control(puck) and brakes.is_empty(), "必须实际接近且静止物体不被减速"):
		return false
	_click(puck.position)
	await _frames(2)
	var launch_speed := puck.linear_velocity.length()
	if not _check(absf(launch_speed - 420.0 / 0.75) < 0.05, "轻质刚体速度必须符合冲量除以质量"):
		return false
	var bounced := false
	for i in range(180):
		await physics_frame
		if puck.linear_velocity.x < -30.0:
			bounced = true
		if brakes.size() >= 2:
			break
	if not _check(brakes.size() == 2 and bounced, "真实减速区进入、墙体回弹及再次进入必须发生"):
		return false
	for sample in brakes:
		var before: Vector2 = sample.before
		var after: Vector2 = sample.after
		if not _check(sample.id == puck.get_instance_id() and before.length() > 0.0 and (after - before * 0.55).length() < 0.05, "减速冲量必须只减少 45% 速度并保持方向"):
			return false
	var found_brake_feedback := false
	for effect in lab.get_node("MotionFeedback")._effects:
		if String(effect.text).begins_with(tr("BRAKE  -%.0f%%").get_slice("%", 0)):
			found_brake_feedback = true
	if not _check(found_brake_feedback, "机关实际减速应产生视觉反馈"):
		return false
	var incoming: Vector2 = brakes[0].after
	var returned: Vector2 = brakes[1].before
	if not _check(returned.x < 0.0 and absf(returned.x) / incoming.x > 0.65 and absf(returned.x) / incoming.x < 0.95, "真实弹性壁面碰撞必须反向且不凭空增加速度"):
		return false
	if not _check(player.health == 100.0 and vector.control_energy == 100.0 and not lab.get_node("CombatRoom").room_is_cleared, "减速场不得改变玩家生命、能量或替代教学目标"):
		return false
	print("PUCK launch=", launch_speed, " brake1=", brakes[0].before.length(), "->", brakes[0].after.length(), " bounce_ratio=", absf(returned.x)/incoming.x, " brake2=", brakes[1].before.length(), "->", brakes[1].after.length())
	lab.queue_free()
	await _frames(2)
	return true

func _relay_switch() -> bool:
	var lab := Route.create(2, Driver.new())
	var switch := lab.get_node("MomentumSwitch")
	var objective := lab.get_node("CombatRoom")
	var a := lab.get_node("MassA") as RigidBody2D
	var b := lab.get_node("MassB") as RigidBody2D
	var vector := lab.get_node("VectorSystem")
	activations.clear()
	switch.activated.connect(func(body, momentum):
		activations.append({"id":body.get_instance_id(), "momentum":momentum})
	)
	root.add_child(lab)
	await _frames(120)
	if not _check(not switch.is_activated and not objective.switch_activated and not objective.room_is_cleared, "开关不能在初始静止时自动激活"):
		return false
	_click(a.position)
	await _frames(2)
	_click(a.position)
	await _frames(65)
	if not _check(switch.is_activated and switch.activation_count == 1 and activations.size() == 1 and activations[0].id == b.get_instance_id() and float(activations[0].momentum) >= switch.required_momentum, "中继物体必须通过真实线动量一次性激活开关"):
		return false
	if not _check(objective.switch_activated and objective.relayed and objective.room_is_cleared and objective.active_enemy_count == 0 and vector.control_energy == 100.0, "中继、开关、敌人清除须同时满足且不奖励控制能量"):
		return false
	print("SWITCH activated momentum=", switch.last_momentum, " count=", switch.activation_count)
	lab.queue_free()
	await _frames(2)
	var fresh := Route.create(2, Driver.new())
	root.add_child(fresh)
	await _frames(2)
	if not _check(not fresh.get_node("MomentumSwitch").is_activated and not fresh.get_node("CombatRoom").switch_activated, "新房间不得继承开关状态"):
		return false
	fresh.queue_free()
	await _frames(2)
	return true

func _switch_gate() -> bool:
	# 固定夹具将感应区移至其他位置。以真实冲击击败敌人，验证未激活开关时仍不允许推进。
	var lab := Route.create(2, Driver.new())
	lab.get_node("MomentumSwitch").position = Vector2(1100, 200)
	var a := lab.get_node("MassA") as RigidBody2D
	var objective := lab.get_node("CombatRoom")
	root.add_child(lab)
	await _frames(120)
	_click(a.position)
	await _frames(2)
	_click(a.position)
	await _frames(65)
	if not _check(objective.active_enemy_count == 0 and objective.relayed and not objective.switch_activated and not objective.room_is_cleared, "敌人全部失效不能绕过动量开关"):
		return false
	lab.queue_free()
	await _frames(2)
	print("SWITCH required objective gate passed")
	return true

func _switch_rejections() -> bool:
	# 独立物理夹具：不同位置的低速实验刚体、快速非实验刚体依次通过同一感应区域。
	var world := Node2D.new()
	var switch := SWITCH.instantiate() as Area2D
	switch.position = Vector2(450, 400)
	world.add_child(switch)
	var slow := _make_body(Vector2(370, 380), Vector2(40, 0), 1.0, true)
	var unrelated := _make_body(Vector2(320, 420), Vector2(360, 0), 1.0, false)
	world.add_child(slow)
	world.add_child(unrelated)
	root.add_child(world)
	await _frames(140)
	if not _check(slow.position.x > 450.0 and unrelated.position.x > 450.0 and not switch.is_activated, "真实低动量或非实验刚体穿越均不得激活"):
		return false
	# 合格的重物体穿越，之后另一个合格物体穿越不能重复触发。
	var eligible := _make_body(Vector2(340, 400), Vector2(120, 0), 2.0, true)
	world.add_child(eligible)
	await _frames(70)
	if not _check(eligible.position.x > 450.0 and switch.is_activated and switch.activation_count == 1 and absf(switch.last_momentum - 240.0) < 0.1, "相同速度阈值不应代替真实质量乘速率"):
		return false
	var repeat := _make_body(Vector2(340, 400), Vector2(300, 0), 1.0, true)
	world.add_child(repeat)
	await _frames(40)
	if not _check(repeat.position.x > 450.0 and switch.activation_count == 1, "开关再次进入不得重复激活"):
		return false
	world.queue_free()
	await _frames(2)
	print("SWITCH negative paths and repeated entry passed")
	return true

func _make_body(at: Vector2, speed: Vector2, weight: float, kinetic: bool) -> RigidBody2D:
	var body := RigidBody2D.new()
	body.position = at
	body.mass = weight
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.linear_velocity = speed
	body.collision_layer = 4
	body.collision_mask = 0
	if kinetic:
		body.add_to_group("kinetic_objects")
	var shape := CircleShape2D.new()
	shape.radius = 8.0
	var collider := CollisionShape2D.new()
	collider.shape = shape
	body.add_child(collider)
	return body
