extends SceneTree
## P4-S1：真实键鼠输入完成装配、四房间试验、清场、返回与新一轮放弃。
const Catalog = preload("res://scripts/equipment/equipment_catalog.gd")
const MAIN = preload("res://scenes/core/prototype.tscn")
const ProgressStore = preload("res://scripts/core/station_progress.gd")
var entered: Array[int] = []
var completion_count := 0
var relay_hit := false
var air_hit := false

func _init() -> void:
	call_deferred("_run")

func _frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func _ui_frames(count: int = 3) -> void:
	for i in range(count):
		await process_frame

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	root.push_input(release, true)

func _mouse(button: MouseButton, pressed: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = pressed
	root.push_input(event, true)

func _click(point: Vector2) -> void:
	_mouse(MOUSE_BUTTON_LEFT, true, point)
	_mouse(MOUSE_BUTTON_LEFT, false, point)

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition

func _choose(menu: Control, slot: int, index: int) -> bool:
	var selector: OptionButton = menu.slot_selectors[slot]
	selector.grab_focus()
	_key(KEY_ENTER)
	await _ui_frames()
	var popup := selector.get_popup()
	if not _check(popup.visible, "键盘必须能展开装备选择"):
		return false
	var current := popup.get_focused_item()
	for i in range(absi(index - current)):
		_key(KEY_DOWN if index > current else KEY_UP)
		await _ui_frames(1)
	_key(KEY_ENTER)
	await _ui_frames()
	return _check(not popup.visible and selector.selected == index, "正常键盘事件必须选中指定模块")

func _run() -> void:
	if not _check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/core/prototype.tscn", "入口必须是装配菜单"):
		return
	var game := MAIN.instantiate()
	game.station_progress_path = "user://lab-isolation-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	game.room_entered.connect(func(index): entered.append(index))
	game.route_completed.connect(func(): completion_count += 1)
	root.add_child(game)
	await _ui_frames(4)
	if not await _check_preview_and_reset(game):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(2)
	var standard := Catalog.build([0, 0, 0, 0]).snapshot()
	if not _check(game.menu == null and _room_matches(game, 0, standard), "默认装配必须进入第一房间且保留基准值"):
		return
	if not await _training(game):
		return
	if not await _advance(game, 1, standard):
		return
	if not await _dynamic(game.active_room):
		return
	if not await _advance(game, 2, standard):
		return
	if not await _relay(game.active_room):
		return
	if not await _advance(game, 3, standard):
		return
	if not await _combined(game.active_room):
		return
	var final_room: Node = game.active_room
	if not _check(game.return_button != null and game.completed_rooms == 4 and completion_count == 0, "四间清场后等待完成确认"):
		return
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(not is_instance_valid(final_room) and game.active_room == null and game.menu != null and get_nodes_in_group("vector_enemies").is_empty(), "完成后释放最后房间并返回菜单"):
		return
	if not _check(entered == [0, 1, 2, 3] and completion_count == 1 and game.completed_rooms == 4, "四房间按序进入且只产生一次完成事件"):
		return
	if not await _check_equipped_trial(game):
		return
	if not _check(not FileAccess.file_exists(game.station_progress_path), "实验室完成和放弃不得写入装配站记录"):
		return
	print("Vector Shift P4 four-room normal-input route passed; 4/4, relay=true, aerial=true")
	game.queue_free()
	await _ui_frames()
	quit(0)

func _room_matches(game: Node, index: int, expected: Dictionary) -> bool:
	if not is_instance_valid(game.active_room) or game.room_index != index or game.return_button != null or game.completed_rooms != index:
		return false
	var vector: Node = game.active_room.get_node("VectorSystem")
	var objective: Node = game.active_room.get_node("CombatRoom")
	return vector.get_driver_stats() == expected and is_equal_approx(vector.control_energy, expected.max_energy) and is_equal_approx(vector.reserve_remaining, expected.reserve_energy) and objective.room_number == index + 1 and objective.room_total == 4 and not objective.room_is_cleared

func _check_preview_and_reset(game: Node) -> bool:
	var menu: Control = game.menu
	if not _check(menu.selected_indices() == [0, 0, 0, 0] and menu.preview_stats == Catalog.build([0, 0, 0, 0]).snapshot(), "初次启动默认空槽"):
		return false
	var selected: Array[int] = [1, 2, 1, 2]
	for slot in range(4):
		if not await _choose(menu, slot, selected[slot]):
			return false
	if not _check(menu.preview_stats == Catalog.build(selected).snapshot() and is_equal_approx(menu.preview_stats.max_mass, 4.2) and menu.preview_stats.reserve_energy == 30.0 and not menu.start_button.disabled, "实时预览必须反映四槽装备"):
		return false
	_click(menu.reset_button.get_global_rect().get_center())
	await _ui_frames()
	return _check(menu.selected_indices() == [0, 0, 0, 0] and menu.preview_stats == Catalog.build([0, 0, 0, 0]).snapshot(), "重置按钮必须恢复基准装备")

func _move(frames: int) -> void:
	Input.action_press("move_right")
	await _frames(frames)
	Input.action_release("move_right")

func _training(game: Node) -> bool:
	var lab: Node = game.active_room
	var objective := lab.get_node("CombatRoom")
	var vector := lab.get_node("VectorSystem")
	var a := lab.get_node("MassA") as RigidBody2D
	if not _check(objective.active_enemy_count == 0 and not objective.room_is_cleared and game.return_button == null, "无敌人的教学房不能自动完成"):
		return false
	await _move(30)
	await _frames(20)
	Input.action_press("jump")
	await _frames(1)
	Input.action_release("jump")
	await _frames(65)
	if not _check(objective.moved and objective.jumped and not objective.room_is_cleared, "真实移动与跳跃后仍须完成矢量操作"):
		return false
	_click(a.position)
	await _frames(3)
	if not _check(objective.impulsed and not objective.redirected and not objective.room_is_cleared, "免费冲击不能提前完成教学"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "教学必须锁定正在运动的目标"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, false, a.position + Vector2(80, -150))
	await _frames(3)
	return _check(objective.redirected and objective.room_is_cleared and vector.control_energy < vector.get_driver_stats().max_energy and game.completed_rooms == 1, "实际付费折轨必须完成教学")

func _advance(game: Node, index: int, expected: Dictionary) -> bool:
	var old: Node = game.active_room
	if not _check(is_instance_valid(game.return_button) and game.completed_rooms == index, "清场才可推进下一房间"):
		return false
	_click(game.return_button.get_global_rect().get_center())
	await _frames(2)
	return _check(not is_instance_valid(old) and _room_matches(game, index, expected), "下一房间必须销毁旧房间且独立初始化同一装备")

func _dynamic(lab: Node) -> bool:
	var player := lab.get_node("Player") as CharacterBody2D
	var mass_a := lab.get_node("MassA") as RigidBody2D
	var enemy_a := lab.get_node("EnemyA") as RigidBody2D
	var enemy_b := lab.get_node("EnemyB") as RigidBody2D
	var room := lab.get_node("CombatRoom")
	await _move(30)
	await _frames(20)
	_click(mass_a.position)
	await _frames(5)
	_click(mass_a.position)
	await _frames(30)
	if not _check(not is_instance_valid(enemy_a) and not room.room_is_cleared, "第一敌人失效后不能提前清场"):
		return false
	await _move(35)
	await _frames(10)
	if is_instance_valid(enemy_b):
		_click(mass_a.position)
		await _frames(5)
		_click(mass_a.position)
	await _frames(90)
	return _check(room.room_is_cleared and not is_instance_valid(enemy_b) and not player.is_disabled, "第二房间必须真实输入清场")

func _relay(lab: Node) -> bool:
	var a := lab.get_node("MassA") as RigidBody2D
	var room := lab.get_node("CombatRoom")
	lab.get_node("CombatSystem").enemy_impact.connect(func(source, _enemy, damage):
		if source.name == &"MassB" and damage > 0.0:
			relay_hit = true
	)
	await _frames(2)
	_click(a.position)
	await _frames(2)
	_click(a.position)
	await _frames(65)
	return _check(room.relayed and room.switch_activated and relay_hit and room.room_is_cleared and room.active_enemy_count == 0, "第三房间必须通过真实刚体中继造成敌人伤害")

func _combined(lab: Node) -> bool:
	var a := lab.get_node("MassA") as RigidBody2D
	var player := lab.get_node("Player") as CharacterBody2D
	var enemy_a := lab.get_node("EnemyA") as RigidBody2D
	var elevated := lab.get_node("EnemyB") as RigidBody2D
	var room := lab.get_node("CombatRoom")
	var vector := lab.get_node("VectorSystem")
	lab.get_node("CombatSystem").enemy_impact.connect(func(source, enemy, damage):
		if source.name == &"MassA" and enemy.name == &"EnemyB" and damage > 0.0:
			air_hit = true
	)
	await _move(30)
	await _frames(20)
	_click(a.position)
	await _frames(5)
	_click(a.position)
	await _frames(35)
	if not _check(not is_instance_valid(enemy_a) and is_instance_valid(elevated) and not room.room_is_cleared, "综合房间须保留悬空守卫待折轨攻击"):
		return false
	await _move(45)
	await _frames(10)
	_click(a.position)
	await _frames(2)
	_click(a.position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_RIGHT, true, a.position)
	await _frames(2)
	if not _check(vector.locked_target == a, "综合房间必须实际锁定目标"):
		return false
	_mouse(MOUSE_BUTTON_RIGHT, false, elevated.position + Vector2(0, -40))
	await _frames(3)
	if not _check(vector.feedback == "REDIRECT APPLIED" and vector.control_energy < vector.get_driver_stats().max_energy, "综合房间必须实际执行付费折轨"):
		return false
	await _frames(90)
	return _check(air_hit and not is_instance_valid(elevated) and room.room_is_cleared and not player.is_disabled, "折轨实际击中悬空守卫并完成最后房间")

func _check_equipped_trial(game: Node) -> bool:
	var menu: Control = game.menu
	var selection: Array[int] = [1, 2, 1, 2]
	for slot in range(4):
		if not await _choose(menu, slot, selection[slot]):
			return false
	var preview: Dictionary = menu.preview_stats.duplicate()
	_click(menu.start_button.get_global_rect().get_center())
	await _frames(2)
	if not _check(_room_matches(game, 0, preview), "第二轮装备参数及储备必须匹配预览"):
		return false
	if not await _training(game):
		return false
	# 隔离性测试：房间资源不应能污染后续房间的整轮配置。
	var vector: Node = game.active_room.get_node("VectorSystem")
	vector.driver_config.modules[0].impulse_scale = 0.5
	if not await _advance(game, 1, preview):
		return false
	var abandoned: Node = game.active_room
	_click(game.abort_button.get_global_rect().get_center())
	await _ui_frames()
	if not _check(game.active_room == abandoned and game.abort_button.text == "CONFIRM ABANDON", "放弃操作必须先显式确认"):
		return false
	_key(KEY_SPACE)
	await _ui_frames()
	if not _check(game.active_room == abandoned, "战斗跳跃键不得确认放弃"):
		return false
	_click(game.abort_button.get_global_rect().get_center())
	await _ui_frames(4)
	return _check(not is_instance_valid(abandoned) and game.menu != null and game.menu.selected_indices() == selection and game.completed_rooms == 0 and game.room_index == -1 and completion_count == 1 and game.menu.get_trial_report().is_empty() and not game.menu.report_button.visible, "放弃清除进度并保留装备选择，不得产生完成事件")
