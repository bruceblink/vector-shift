extends Node
## 原型生命周期：先装配再创建房间；仅清场后允许返回，不在战斗中重建能量。
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Menu = preload("res://scripts/ui/loadout_menu.gd")
const MENU_SCENE = preload("res://scenes/ui/loadout_menu.tscn")
const ROOM_SCENE = preload("res://scenes/laboratory/motion_laboratory.tscn")

var menu: Menu
var active_room: Node
var return_button: Button
var _selection: Array[int] = [0, 0, 0, 0]
var _transition_pending := false

func _ready() -> void:
	_show_menu()

func _show_menu() -> void:
	menu = MENU_SCENE.instantiate() as Menu
	menu.initial_indices.assign(_selection)
	menu.start_requested.connect(_request_start)
	add_child(menu)

func _request_start(driver: Driver, indices: Array[int]) -> void:
	if _transition_pending or is_instance_valid(active_room) or driver == null or not driver.is_valid_loadout():
		return
	_transition_pending = true
	_selection.assign(indices)
	_enter_room.call_deferred(driver)

func _enter_room(driver: Driver) -> void:
	remove_child(menu)
	menu.queue_free()
	menu = null
	active_room = ROOM_SCENE.instantiate()
	active_room.get_node("VectorSystem").driver_config = driver
	var room := active_room.get_node("CombatRoom")
	room.room_cleared.connect(_show_return)
	add_child(active_room)
	_transition_pending = false

func _show_return() -> void:
	if not is_instance_valid(active_room) or is_instance_valid(return_button):
		return
	# 清场状态仅由原有 CombatRoom 发出；按钮不进入战斗输入路径。
	return_button = Button.new()
	return_button.name = "ReturnToLoadout"
	return_button.text = "RETURN TO LOADOUT"
	return_button.position = Vector2(970, 642)
	return_button.size = Vector2(238, 44)
	return_button.pressed.connect(_request_return)
	active_room.get_node("Interface").add_child(return_button)

func _request_return() -> void:
	if _transition_pending or not is_instance_valid(active_room) or not active_room.get_node("CombatRoom").room_is_cleared:
		return
	_transition_pending = true
	return_button.disabled = true
	_return_to_menu.call_deferred()

func _return_to_menu() -> void:
	remove_child(active_room)
	active_room.queue_free()
	active_room = null
	return_button = null
	_show_menu()
	_transition_pending = false
