extends Node2D
## Vector System 的第一段实现。负责目标选择、冲击、折轨、能量成本和方向预览。

signal target_locked(target: RigidBody2D)
signal target_released(target: RigidBody2D, cost: float)
signal impulse_applied(target: RigidBody2D, impulse: Vector2)
signal control_energy_changed(current: float, maximum: float)

const MAX_ENERGY := 100.0
const MAX_DISTANCE := 420.0
const MAX_MASS := 3.0
const IMPULSE_STRENGTH := 420.0
const MIN_REDIRECT_SPEED := 24.0

@onready var player: CharacterBody2D = get_node("../Player")
@onready var status_label: Label = get_node("../Interface/Status")
@onready var info_label: Label = get_node("../Interface/InfoPanel/Text")

var control_energy := MAX_ENERGY
var locked_target: RigidBody2D
var locked_speed := 0.0
var feedback := "READY"

func _ready() -> void:
	control_energy_changed.emit(control_energy, MAX_ENERGY)
	_update_interface()

func _process(_delta: float) -> void:
	_update_interface()
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	var mouse_button := event as InputEventMouseButton
	if mouse_button == null:
		return
	if mouse_button.button_index == MOUSE_BUTTON_LEFT and mouse_button.pressed:
		_apply_impulse_to_target()
	if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
		if mouse_button.pressed:
			_begin_redirect()
		else:
			_complete_redirect()

func _find_target() -> RigidBody2D:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = get_global_mouse_position()
	query.collision_mask = 4
	query.collide_with_bodies = true
	var hits: Array[Dictionary] = get_world_2d().direct_space_state.intersect_point(query, 8)
	for hit in hits:
		var collider: Object = hit.get("collider")
		var body := collider as RigidBody2D
		if body != null and _can_control(body):
			return body
	return null

func _can_control(body: RigidBody2D) -> bool:
	return is_instance_valid(body) and body.mass <= MAX_MASS and player.global_position.distance_to(body.global_position) <= MAX_DISTANCE

func _apply_impulse_to_target() -> void:
	var target := _find_target()
	if target == null:
		feedback = "NO TARGET"
		return
	var direction := (target.global_position - player.global_position).normalized()
	var impulse := direction * IMPULSE_STRENGTH
	target.apply_central_impulse(impulse)
	feedback = "IMPULSE APPLIED"
	impulse_applied.emit(target, impulse)

func _begin_redirect() -> void:
	locked_target = _find_target()
	if locked_target == null:
		feedback = "NO TARGET"
		return
	locked_speed = locked_target.linear_velocity.length()
	if locked_speed < MIN_REDIRECT_SPEED:
		feedback = "IMPULSE FIRST"
		locked_target = null
		return
	feedback = "LOCKED"
	target_locked.emit(locked_target)

func _complete_redirect() -> void:
	if locked_target == null:
		return
	var direction := (get_global_mouse_position() - locked_target.global_position).normalized()
	var cost := locked_target.mass * locked_speed * 0.12
	if control_energy < cost:
		feedback = "ENERGY LOW"
		locked_target = null
		return
	locked_target.linear_velocity = direction * locked_speed
	control_energy -= cost
	feedback = "REDIRECT APPLIED"
	target_released.emit(locked_target, cost)
	control_energy_changed.emit(control_energy, MAX_ENERGY)
	locked_target = null

func _update_interface() -> void:
	status_label.text = "MOTION LABORATORY  /  P1\nA / D 移动    Space 跳跃    Shift 闪避\n左键 冲击    右键锁定并移动鼠标    松开右键折轨\n状态  " + feedback
	info_label.text = "VECTOR SYSTEM\nImpulse     READY\nRedirect    " + feedback + "\nEnergy      %d / %d\nHull        %d / 100\nRange       %d px    Mass <= %.1f" % [roundi(control_energy), roundi(MAX_ENERGY), roundi(player.health), roundi(MAX_DISTANCE), MAX_MASS]

func _draw() -> void:
	if locked_target == null:
		return
	var target_position := locked_target.global_position
	var cursor_position := get_global_mouse_position()
	draw_line(target_position, cursor_position, Color("65DACE"), 3.0)
	draw_circle(target_position, 27.0, Color(0.396078, 0.854902, 0.8, 0.12))
	draw_arc(target_position, 27.0, 0.0, TAU, 32, Color("65DACE"), 2.0)
