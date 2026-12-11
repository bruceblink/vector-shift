extends SceneTree
## 使用正常 UI 键鼠事件验证菜单、属性预览、清场、返回及新房间生命周期。

const Catalog = preload("res://scripts/equipment/equipment_catalog.gd")
const MAIN = preload("res://scenes/core/prototype.tscn")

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
	if not _check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/core/prototype.tscn", "应用入口必须是装备装配流程"):
		return
	var game := MAIN.instantiate()
	root.add_child(game)
	await _ui_frames(4)
	if not await _check_preview_and_reset(game):
		return
	_click(game.menu.start_button.get_global_rect().get_center())
	await _frames(2)
	if not _check(game.menu == null and is_instance_valid(game.active_room) and game.return_button == null, "点击进入必须只创建一个房间且不允许战斗中换装"):
		return
	var lab: Node = game.active_room
	if not _check(lab.get_node("VectorSystem").get_driver_stats() == Catalog.build([0, 0, 0, 0]).snapshot(), "默认菜单启动必须兼容 P2"):
		return
	if not await _clear_room(lab):
		return
	if not _check(is_instance_valid(game.return_button) and game.return_button.visible, "清场后才显示返回按钮"):
		return
	_click(game.return_button.get_global_rect().get_center())
	await _ui_frames(4)
	if not _check(not is_instance_valid(lab) and game.active_room == null and is_instance_valid(game.menu) and get_nodes_in_group("vector_enemies").is_empty(), "返回菜单必须销毁旧房间及敌人"):
		return
	if not await _start_equipped(game):
		return
	print("Vector Shift P3 loadout menu input and room lifecycle checks passed")
	game.queue_free()
	await _ui_frames()
	quit(0)

func _check_preview_and_reset(game: Node) -> bool:
	var menu: Control = game.menu
	if not _check(menu.selected_indices() == [0, 0, 0, 0] and menu.preview_stats == Catalog.build([0, 0, 0, 0]).snapshot(), "初次启动默认空槽"):
		return false
	var selected: Array[int] = [1, 2, 1, 2]
	for slot in range(4):
		if not await _choose(menu, slot, selected[slot]):
			return false
	if not _check(menu.preview_stats == Catalog.build(selected).snapshot() and is_equal_approx(menu.preview_stats.max_mass, 4.2) and menu.preview_stats.reserve_energy == 30.0 and not menu.start_button.disabled, "实时属性预览必须反映四槽装备"):
		return false
	_click(menu.reset_button.get_global_rect().get_center())
	await _ui_frames()
	return _check(menu.selected_indices() == [0, 0, 0, 0] and menu.preview_stats == Catalog.build([0, 0, 0, 0]).snapshot(), "重置按钮必须恢复基准装备")

func _clear_room(lab: Node) -> bool:
	var player := lab.get_node("Player") as CharacterBody2D
	var mass_a := lab.get_node("MassA") as RigidBody2D
	var enemy_a := lab.get_node("EnemyA") as RigidBody2D
	var enemy_b := lab.get_node("EnemyB") as RigidBody2D
	var room := lab.get_node("CombatRoom")
	Input.action_press("move_right")
	await _frames(30)
	Input.action_release("move_right")
	await _frames(20)
	_click(mass_a.position)
	await _frames(5)
	_click(mass_a.position)
	await _frames(30)
	if not _check(not is_instance_valid(enemy_a) and not room.room_is_cleared, "入口创建的标准房间必须能正常击败第一敌人"):
		return false
	Input.action_press("move_right")
	await _frames(35)
	Input.action_release("move_right")
	await _frames(10)
	if is_instance_valid(enemy_b):
		_click(mass_a.position)
		await _frames(5)
		_click(mass_a.position)
	await _frames(90)
	return _check(room.room_is_cleared and not is_instance_valid(enemy_b) and not player.is_disabled, "实际输入必须完成标准房间清场")

func _start_equipped(game: Node) -> bool:
	var menu: Control = game.menu
	var selection: Array[int] = [1, 2, 1, 2]
	for slot in range(4):
		if not await _choose(menu, slot, selection[slot]):
			return false
	var preview: Dictionary = menu.preview_stats.duplicate()
	_click(menu.start_button.get_global_rect().get_center())
	await _frames(3)
	if not _check(game.menu == null and is_instance_valid(game.active_room) and game.return_button == null and get_nodes_in_group("vector_enemies").size() == 2, "新房间必须独立初始化且不存在旧敌人"):
		return false
	var vector: Node = game.active_room.get_node("VectorSystem")
	return _check(vector.get_driver_stats() == preview and vector.control_energy == 100.0 and vector.reserve_remaining == 30.0, "实际装备、能量及储备必须与进入前预览一致")
