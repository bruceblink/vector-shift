extends Node
## 房间局部目标。默认独立实验室仅要求清场；路线房间可附加训练或动量中继目标。
signal room_cleared

@export var room_number := 2
@export var room_total := 0
@export var room_name := "DYNAMIC PHYSICS COMBAT"
@export var require_training := false
@export var require_relay := false
@export var require_momentum_switch := false
@export var momentum_switch_paths: Array[NodePath] = [^"../MomentumSwitch"]
var instruction := ""

@onready var room_status: Label = get_node("../Interface/RoomStatus")
@onready var player: CharacterBody2D = get_node("../Player")
var active_enemy_count := 0
var room_is_cleared := false
var moved := false
var jumped := false
var impulsed := false
var redirected := false
var relayed := false
var switch_activated := false
var _remaining_switches := 0
var _start_x := 0.0

func _ready() -> void:
	_start_x = player.global_position.x
	if require_training:
		player.jumped.connect(func(): jumped = true)
		var vector := get_node("../VectorSystem")
		vector.impulse_applied.connect(func(_target, _impulse): impulsed = true)
		vector.target_released.connect(_on_redirect)
	if require_relay:
		get_node("../CombatSystem").kinetic_contact.connect(_on_kinetic_contact)
	if require_momentum_switch:
		_remaining_switches = momentum_switch_paths.size()
		for receiver in momentum_switches():
			receiver.activated.connect(_on_switch_activated, CONNECT_ONE_SHOT)
	refresh_room_state()

# 音效和视觉反馈监听本房间配置的同一组开关。
func momentum_switches() -> Array[Area2D]:
	var receivers: Array[Area2D] = []
	for path in momentum_switch_paths:
		var receiver := get_node_or_null(path) as Area2D
		if receiver != null:
			receivers.append(receiver)
	return receivers

func _on_switch_activated(_body: RigidBody2D, _momentum: float) -> void:
	_remaining_switches -= 1
	switch_activated = _remaining_switches == 0

func _process(_delta: float) -> void:
	refresh_room_state()

func _on_redirect(_target: RigidBody2D, cost: float) -> void:
	# 必须是付费的方向变化；无成本重复操作不能完成教学目标。
	if cost > 0.000001:
		redirected = true

func _on_kinetic_contact(source: RigidBody2D, other: RigidBody2D, speed: float) -> void:
	if speed >= 80.0 and source.is_in_group("kinetic_objects") and other.is_in_group("kinetic_objects"):
		relayed = true

func _mark(value: bool) -> String:
	return "OK" if value else "--"

func refresh_room_state() -> void:
	# 只统计本房间直接子节点，避免旧房间或测试夹具的全局组污染。
	active_enemy_count = 0
	for node in get_parent().get_children():
		if node.is_in_group("vector_enemies") and not node.is_queued_for_deletion():
			active_enemy_count += 1
	if not player.is_disabled and absf(player.global_position.x - _start_x) >= 60.0:
		moved = true
	var goals_met := active_enemy_count == 0
	if require_training:
		goals_met = goals_met and moved and jumped and impulsed and redirected
	if require_relay:
		goals_met = goals_met and relayed
	if require_momentum_switch:
		goals_met = goals_met and switch_activated
	if goals_met and not player.is_disabled and not room_is_cleared:
		room_is_cleared = true
		room_cleared.emit()
	var prefix := tr("ROOM %02d") % room_number
	if room_total > 0:
		prefix += "/%02d" % room_total
	if room_is_cleared:
		room_status.text = prefix + " / " + tr("COMPLETE")
	elif require_training:
		room_status.text = prefix + " / " + tr(room_name) + "\n" + tr("Move [%s]  Jump [%s]  Impulse [%s]  Redirect [%s]") % [_mark(moved), _mark(jumped), _mark(impulsed), _mark(redirected)]
	elif not instruction.is_empty():
		room_status.text = prefix + " / " + tr(room_name) + "\n" + tr(instruction)
	elif require_relay:
		room_status.text = prefix + " / " + tr(room_name) + "\n" + tr("Mass-to-mass contact [%s]  Active drones %02d") % [_mark(relayed), active_enemy_count]
		if require_momentum_switch:
			room_status.text += "  |  " + tr("Switch [%s]") % _mark(switch_activated)
	else:
		room_status.text = prefix + " / " + tr(room_name) + "  /  " + tr("ACTIVE %02d") % active_enemy_count
		if room_total > 0:
			if room_number == 2:
				room_status.text += "\n" + tr("Use masses against guards. Avoid charge warnings.")
			elif room_number == 4:
				room_status.text += "\n" + tr("Redirect a mass upward, or return a light guard shot.")
