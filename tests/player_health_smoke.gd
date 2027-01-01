extends SceneTree
## 验证玩家损伤、失效、输入映射及空格重启。

func _init() -> void:
	call_deferred("_run_check")

func _run_check() -> void:
	var packed_scene := load("res://scenes/laboratory/motion_laboratory.tscn") as PackedScene
	var laboratory := packed_scene.instantiate()
	root.add_child(laboratory)
	var player := laboratory.get_node("Player")
	var original_position: Vector2 = player.spawn_position
	if not await _check_keyboard(player):
		quit(1)
		return
	player.apply_damage(35.0)
	if not is_equal_approx(player.health, 65.0):
		push_error("玩家生命值应该按损伤量减少")
		quit(1)
		return
	player.apply_damage(100.0)
	if not player.is_disabled:
		push_error("生命值归零后玩家应该进入失效状态")
		quit(1)
		return
	# 同一物理步按下并松开空格，仍应走真实重启入口。
	_key(KEY_SPACE, KEY_PAUSE, true)
	_key(KEY_SPACE, KEY_PAUSE, false)
	await physics_frame
	await physics_frame
	if player.is_disabled or not is_equal_approx(player.health, 100.0) or player.global_position != original_position:
		push_error("玩家重启应该恢复生命值和出生位置")
		quit(1)
		return
	print("Vector Shift P2 player health smoke check passed")
	laboratory.queue_free()
	quit(0)

# 通过 Godot 输入映射送入按键。直接调用 action_press 会绕过键位匹配。
func _key(logical: Key, physical: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = logical
	event.physical_keycode = physical
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _check_keyboard(player: CharacterBody2D) -> bool:
	for frame in range(30):
		if player.is_on_floor():
			break
		await physics_frame
	if not player.is_on_floor():
		push_error("玩家必须在初始房间落地")
		return false
	var start := player.position.x
	# 物理键位仍可持续移动，双向按住时应减速至停止。
	_key(KEY_NONE, KEY_D, true)
	for frame in range(20):
		await physics_frame
	if player.position.x <= start + 60.0:
		push_error("物理 D 键长按必须产生持续位移")
		return false
	_key(KEY_NONE, KEY_A, true)
	for frame in range(12):
		await physics_frame
	if not is_zero_approx(player.velocity.x):
		push_error("同时按住左右键必须停止水平移动")
		return false
	_key(KEY_NONE, KEY_A, false)
	_key(KEY_NONE, KEY_D, false)
	# Windows 窗口实测逻辑键有效，物理键均报告为 Pause。
	for code in [KEY_A, KEY_D, KEY_SPACE, KEY_SHIFT]:
		var before := player.position
		_key(code, KEY_PAUSE, true)
		_key(code, KEY_PAUSE, false)
		await physics_frame
		await physics_frame
		if (code == KEY_A and player.position.x >= before.x) or (code == KEY_D and player.position.x <= before.x):
			push_error("短按左右方向键必须产生对应方向的位移")
			return false
		if code == KEY_SPACE and player.velocity.y >= 0.0:
			push_error("短按空格必须起跳")
			return false
		if code == KEY_SHIFT and player.evade_time <= 0.0:
			push_error("短按 Shift 必须触发闪避")
			return false
		for frame in range(65):
			await physics_frame
		if not is_zero_approx(player.velocity.x) or not player.is_on_floor():
			push_error("松开后必须结束移动并正常落地")
			return false
	print("PLAYER keyboard mapping and short taps passed")
	return true
