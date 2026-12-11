extends SceneTree
## 验证默认房间：只使用玩家输入，不修改关卡位置、物体速度、敌人生命或房间状态。

var impact_events := 0
var clear_events := 0

func _init() -> void:
	call_deferred("_run")

func _frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func _click(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event, true)
	var release := event.duplicate() as InputEventMouseButton
	release.pressed = false
	root.push_input(release, true)

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition

func _run() -> void:
	var lab := (load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene).instantiate()
	root.add_child(lab)
	var player := lab.get_node("Player") as CharacterBody2D
	var mass_a := lab.get_node("MassA") as RigidBody2D
	var enemy_a := lab.get_node("EnemyA") as RigidBody2D
	var enemy_b := lab.get_node("EnemyB") as RigidBody2D
	var combat := lab.get_node("CombatSystem")
	var room := lab.get_node("CombatRoom")
	combat.collision_resolved.connect(func(_enemy, _damage, _remaining): impact_events += 1)
	room.room_cleared.connect(func(): clear_events += 1)
	if not _check(room.active_enemy_count == 2 and not room.room_is_cleared, "默认房间必须存在两个敌人"):
		return
	var player_start := player.position
	Input.action_press("move_right")
	await _frames(30)
	Input.action_release("move_right")
	await _frames(20)
	if not _check(player.position.x > player_start.x + 100.0 and player.is_on_floor(), "正常移动输入必须接近目标"):
		return
	_click(mass_a.position)
	await _frames(5)
	_click(mass_a.position)
	await _frames(30)
	if not _check(not is_instance_valid(enemy_a), "第一组正常冲击必须击败 EnemyA"):
		return
	if not _check(not room.room_is_cleared and impact_events >= 1 and combat.chain_count >= 1, "单个敌人失效不能提前清场"):
		return
	Input.action_press("move_right")
	await _frames(35)
	Input.action_release("move_right")
	await _frames(10)
	if is_instance_valid(enemy_b):
		if not _check(mass_a.position.x < enemy_b.position.x, "第二次攻击需要仍位于敌人左侧的刚体"):
			return
		_click(mass_a.position)
		await _frames(5)
		_click(mass_a.position)
	await _frames(90)
	if not _check(not is_instance_valid(enemy_b) and room.active_enemy_count == 0 and room.room_is_cleared, "正常输入必须清除全部敌人"):
		return
	if not _check(clear_events == 1 and impact_events >= 2 and combat.chain_count >= 2 and not player.is_disabled, "实际战斗必须存活、产生伤害和唯一清场事件"):
		return
	print("Vector Shift P2 default room input clear passed; impacts=%d chain=%d" % [impact_events, combat.chain_count])
	lab.queue_free()
	quit(0)
