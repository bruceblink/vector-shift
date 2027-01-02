extends SceneTree

const Route = preload("res://scripts/world/laboratory_route.gd")
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const MotionFeedback = preload("res://scripts/ui/motion_feedback.gd")
## P4-S2A：验证实时折轨报价、悬停拒绝原因、实际输入、失焦清理和有界视觉反馈。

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

func _move_pointer(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition

func _fixture() -> Node:
	var lab := (load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene).instantiate()
	var player := lab.get_node("Player") as CharacterBody2D
	player.position = Vector2(250, 350)
	var a := lab.get_node("MassA") as RigidBody2D
	var b := lab.get_node("MassB") as RigidBody2D
	a.position = Vector2(410, 350)
	b.position = Vector2(780, 350)
	for body in [a, b]:
		body.gravity_scale = 0.0
		body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
		body.linear_damp = 0.0
		body.linear_velocity = Vector2.ZERO
	for name in ["EnemyA", "EnemyB", "EnemyProjectile"]:
		var body := lab.get_node(name) as RigidBody2D
		body.freeze = true
		body.position = Vector2(1800 + 80 * body.get_index(), 100)
	root.add_child(lab)
	return lab

func _run() -> void:
	var lab := _fixture()
	if not await _check_preview(lab):
		return
	if not await _check_focus_loss(lab):
		return
	if not await _check_visual_bounds(lab):
		return
	lab.queue_free()
	await process_frame
	if not await _check_projectile_cleanup():
		return
	print("Vector Shift P4 vector feedback and stability checks passed")
	quit(0)

func _check_preview(lab: Node) -> bool:
	var vector := lab.get_node("VectorSystem")
	var a := lab.get_node("MassA") as RigidBody2D
	var b := lab.get_node("MassB") as RigidBody2D
	await _frames(2)
	_move_pointer(b.position)
	await _frames(2)
	if not _check(vector._hover_target == b and vector._control_rejection(b) == "OUT OF RANGE", "悬停必须显示超距原因"):
		return false
	b.mass = 4.0
	if not _check(vector._control_rejection(b) == "MASS LIMIT", "质量限制原因不正确"):
		return false
	b.freeze = true
	if not _check(vector._control_rejection(b) == "TARGET FIXED", "固定物体不得接受操控"):
		return false
	_move_pointer(a.position)
	await _frames(2)
	if not _check(vector._hover_target == a and vector.quote_redirect(a, a.position + Vector2.UP * 80.0).reason == "IMPULSE FIRST", "静止物体报价必须提示先冲击"):
		return false
	_mouse(MOUSE_BUTTON_LEFT, true, a.position)
	_mouse(MOUSE_BUTTON_LEFT, false, a.position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "正常输入必须成功锁定"):
		return false
	if not _check(vector.quote_redirect(a, a.position).reason == "NO DIRECTION", "无方向报价必须拒绝"):
		return false
	var point := a.position + Vector2(0, -140)
	_move_pointer(point)
	await _frames(1)
	var expected: Dictionary = vector.quote_redirect(a, point)
	var feedback := lab.get_node("MotionFeedback")
	if not _check(feedback._trails.has(a.get_instance_id()) and not feedback._effects.is_empty(), "真实冲击必须产生有限轨迹和效果"):
		return false
	if not _check(expected.reason == "READY" and float(expected.cost) > 0.0 and is_equal_approx(expected.before.length(), expected.velocity.length()), "预览必须保持速率并计算正成本"):
		return false
	var energy_before: float = vector.control_energy
	var committed: Array[Dictionary] = []
	vector.redirect_committed.connect(func(target, before, after, cost):
		committed.append({"id": target.get_instance_id(), "before": before, "after": after, "cost": cost})
	)
	_mouse(MOUSE_BUTTON_RIGHT, false, point)
	await _frames(2)
	if not _check(committed.size() == 1 and committed[0].id == a.get_instance_id() and absf(energy_before - vector.control_energy - float(committed[0].cost)) < 0.0001 and committed[0].after.is_equal_approx(a.linear_velocity), "释放信号必须报告实际速度和实际扣费"):
		return false
	# 指针固定、刚体仍在运动，因此应在释放时以实时几何重新报价。
	var actual: Dictionary = committed[0]
	var found_redirect := false
	var impulse_label_hidden := false
	for effect in feedback._effects:
		if effect.kind == MotionFeedback.EffectKind.REDIRECT and String(effect.text).begins_with(tr("REDIRECT  -%.1f").get_slice("%", 0)) and (effect.direction as Vector2).is_equal_approx((actual.after as Vector2).normalized()):
			found_redirect = true
		if effect.get("impulse_target_id") == a.get_instance_id() and effect.kind == MotionFeedback.EffectKind.PULSE and effect.text.is_empty():
			impulse_label_hidden = true
	if not _check(found_redirect and impulse_label_hidden, "实际折轨显示速度方向，保留冲击动画且隐藏重叠文字"):
		return false
	var exact_cost: float = a.mass * actual.before.distance_to(actual.after) * vector.REDIRECT_COST_SCALE
	if not _check(absf(exact_cost - float(actual.cost)) < 0.0001 and absf(float(expected.cost) - float(actual.cost)) < 10.0, "释放报价必须与预览使用同一速度矢量规则"):
		return false
	print("PREVIEW cost=", expected.cost, " ACTUAL cost=", actual.cost, " energy=", vector.control_energy)
	return true

func _check_focus_loss(lab: Node) -> bool:
	var vector := lab.get_node("VectorSystem")
	var a := lab.get_node("MassA") as RigidBody2D
	await process_frame
	PhysicsServer2D.body_set_state(a.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, Vector2(430, 350)))
	PhysicsServer2D.body_set_state(a.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2(90, 0))
	await _frames(2)
	vector.control_energy = 1.0
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a and vector.quote_redirect(a, a.position + Vector2.UP * 100.0).reason == "ENERGY LOW", "能量不足必须在释放前可见"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, false, a.position + Vector2.UP * 100.0)
	await _frames(2)
	if not _check(vector.feedback == "ENERGY LOW" and vector.control_energy == 1.0 and a.linear_velocity.is_equal_approx(Vector2(90, 0)), "能量不足实际释放必须无副作用"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "失焦测试必须先锁定"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, false, a.position + Vector2.UP * 100.0)
	# 模拟窗口系统的失焦信号；不依赖无头环境的真实桌面焦点。
	root.focus_exited.emit()
	await _frames(2)
	if not _check(vector.feedback == "FOCUS LOST" and not vector.lock_active and vector.locked_target == null and vector.pending_inputs.is_empty() and vector.control_energy == 1.0 and a.linear_velocity.is_equal_approx(Vector2(90, 0)), "失焦必须清空待执行输入且不扣费"):
		return false
	_move_pointer(a.position)
	await _frames(2)
	if not _check(vector._hover_target == a, "焦点恢复后的正常移动必须重新选择目标"):
		return false
	a.queue_free()
	await _frames(5)
	return _check(not is_instance_valid(vector._hover_target) and not vector.lock_active, "删除目标后不得保留悬停或锁定引用")

func _check_visual_bounds(lab: Node) -> bool:
	var feedback := lab.get_node("MotionFeedback")
	# 专门验证表现层的固定容量和快照；不注入物理或伤害结果。
	for i in range(80):
		feedback._add_effect(Vector2(300 + i, 400), Color.WHITE, "TEST", Vector2.RIGHT)
	if not _check(feedback._effects.size() == feedback.MAX_EFFECTS, "反馈效果队列必须有界"):
		return false
	await _frames(50)
	return _check(feedback._effects.is_empty() and feedback._trails.size() <= feedback.MAX_TRAILS, "过期效果与删除对象轨迹必须清理")

# 真实路线房间中的弹体自然飞离视口后，不应继续无限下落或保留轨迹。
func _check_projectile_cleanup() -> bool:
	var lab := Route.create(1, Driver.new())
	var projectile := lab.get_node("EnemyProjectile") as RigidBody2D
	var id := projectile.get_instance_id()
	root.add_child(lab)
	await _frames(100)
	var feedback := lab.get_node("MotionFeedback")
	var player := lab.get_node("Player") as CharacterBody2D
	if not _check(not is_instance_valid(projectile) and not feedback._trails.has(id) and player.health == 100.0, "离场弹体及其轨迹必须自然回收"):
		return false
	if not _check(lab.get_node("CombatRoom").active_enemy_count == 2 and not lab.get_node("CombatRoom").room_is_cleared, "弹体回收不能改变清场规则"):
		return false
	lab.queue_free()
	await process_frame
	print("PROJECTILE offscreen cleanup passed")
	return true
