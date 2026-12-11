extends Node
## 原型生命周期：装配一次，依次进入四个房间；清场才允许推进，最后返回装配界面。
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const Menu = preload("res://scripts/ui/loadout_menu.gd")
const Route = preload("res://scripts/world/laboratory_route.gd")
const MENU_SCENE = preload("res://scenes/ui/loadout_menu.tscn")

signal room_entered(index: int)
signal route_completed

var menu: Menu
var active_room: Node
var return_button: Button
var abort_button: Button
var _abort_armed := false
var room_index := -1
var completed_rooms := 0
var _selection: Array[int] = [0, 0, 0, 0]
var _run_driver: Driver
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
	# 装配数据深复制，整轮试验不从共享 Resource 再读取外部修改。
	_run_driver = driver.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Driver
	completed_rooms = 0
	_enter_room.call_deferred(0)

func _enter_room(index: int) -> void:
	var next_room := Route.create(index, _run_driver)
	if next_room == null:
		_transition_pending = false
		push_error("Invalid laboratory route room")
		return
	if is_instance_valid(menu):
		remove_child(menu)
		menu.queue_free()
		menu = null
	_dispose_room()
	room_index = index
	active_room = next_room
	var objective := active_room.get_node("CombatRoom")
	objective.room_cleared.connect(_show_return)
	add_child(active_room)
	_add_abort_button()
	_transition_pending = false
	room_entered.emit(index)

func _add_abort_button() -> void:
	# 放弃整轮会清除所有进度，不是房间内补能或跳关；二次点击确认。
	_abort_armed = false
	abort_button = Button.new()
	abort_button.name = "AbortTrial"
	abort_button.focus_mode = Control.FOCUS_NONE
	abort_button.text = "ABANDON TRIAL"
	abort_button.position = Vector2(752, 642)
	abort_button.size = Vector2(206, 44)
	abort_button.pressed.connect(_request_abort)
	active_room.get_node("Interface").add_child(abort_button)

func _request_abort() -> void:
	if _transition_pending or not is_instance_valid(active_room):
		return
	if not _abort_armed:
		_abort_armed = true
		abort_button.text = "CONFIRM ABANDON"
		return
	_transition_pending = true
	abort_button.disabled = true
	_abort_route.call_deferred()

func _abort_route() -> void:
	_dispose_room()
	completed_rooms = 0
	room_index = -1
	_run_driver = null
	_show_menu()
	menu.set_abandoned_message()
	_transition_pending = false

func _show_return() -> void:
	if not is_instance_valid(active_room) or is_instance_valid(return_button):
		return
	completed_rooms = room_index + 1
	var final_room := room_index == Route.ROOM_NAMES.size() - 1
	return_button = Button.new()
	return_button.name = "AdvanceRoom"
	return_button.focus_mode = Control.FOCUS_NONE
	return_button.text = "FINISH / LOADOUT" if final_room else "NEXT ROOM  >"
	return_button.position = Vector2(970, 642)
	return_button.size = Vector2(238, 44)
	return_button.pressed.connect(_request_return)
	active_room.get_node("Interface").add_child(return_button)

func _request_return() -> void:
	if _transition_pending or not is_instance_valid(active_room) or not is_instance_valid(return_button):
		return
	if not active_room.get_node("CombatRoom").room_is_cleared or active_room.get_node("Player").is_disabled:
		return
	_transition_pending = true
	return_button.disabled = true
	if room_index + 1 < Route.ROOM_NAMES.size():
		_enter_room.call_deferred(room_index + 1)
	else:
		_finish_route.call_deferred()

func _dispose_room() -> void:
	if is_instance_valid(active_room):
		remove_child(active_room)
		active_room.queue_free()
		active_room = null
	return_button = null
	abort_button = null
	_abort_armed = false

func _finish_route() -> void:
	_dispose_room()
	room_index = -1
	_run_driver = null
	_show_menu()
	menu.set_completion_message(completed_rooms)
	_transition_pending = false
	route_completed.emit()
