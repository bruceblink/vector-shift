extends Node
## 基础战斗房间状态。跟踪活动敌人并在全部失效后发出清场事件。

signal room_cleared

@onready var room_status: Label = get_node("../Interface/RoomStatus")
var active_enemy_count := 0
var room_is_cleared := false

func _ready() -> void:
	refresh_room_state()

func _process(_delta: float) -> void:
	refresh_room_state()

func refresh_room_state() -> void:
	active_enemy_count = 0
	for node in get_tree().get_nodes_in_group("vector_enemies"):
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			active_enemy_count += 1
	if active_enemy_count == 0 and not room_is_cleared:
		room_is_cleared = true
		room_cleared.emit()
	if room_is_cleared:
		room_status.text = "ROOM 02 / COMBAT CLEAR  /  READY FOR NEXT TEST"
	else:
		room_status.text = "ROOM 02 / DYNAMIC PHYSICS COMBAT  /  ACTIVE %02d" % active_enemy_count
