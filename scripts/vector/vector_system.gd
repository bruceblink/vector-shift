extends Node2D
## Vector System 负责输入请求、物理步目标查询、冲击、折轨和能量边界。

signal target_locked(target: RigidBody2D)
signal target_released(target: RigidBody2D, cost: float)
signal impulse_applied(target: RigidBody2D, impulse: Vector2)
signal control_energy_changed(current: float, maximum: float)
signal energy_recovered(amount: float, reason: StringName)

const Driver = preload("res://scripts/equipment/vector_driver.gd")
# 基准常量保留用于 P2 回归对照，实际参数来自装备快照。
const MAX_ENERGY := Driver.BASE_ENERGY
const MAX_DISTANCE := Driver.BASE_RANGE
const MAX_MASS := Driver.BASE_MASS
const IMPULSE_STRENGTH := Driver.BASE_IMPULSE
const MIN_REDIRECT_SPEED := Driver.MIN_REDIRECT_SPEED
const REDIRECT_COST_SCALE := Driver.BASE_REDIRECT_COST

@export var driver_config: Driver = preload("res://resources/equipment/standard_driver.tres")
const CONTROLLABLE_LAYER := 4
const REACTION_WINDOW_FRAMES := 120
const RESERVE_DELAY_FRAMES := 45

@onready var player: CharacterBody2D = get_node("../Player")
@onready var status_label: Label = get_node("../Interface/Status")
@onready var info_label: Label = get_node("../Interface/InfoPanel/Text")

var control_energy := 0.0
var _driver_stats: Dictionary = {}
var _loadout_valid := false
var reserve_remaining := 0.0
var _reserve_resume_frame := 0
# 每个目标最多保留最近一次付费折轨的回收资格；仅存实例 ID 和数值。
var _reaction_tickets: Dictionary[int, Dictionary] = {}
var locked_target: RigidBody2D
var lock_active := false
var feedback := "READY"
var pending_inputs: Array[InputEvent] = []

# 运行时只读数值快照，避免共享 Resource 被修改后改变当前房间规则。
func get_driver_stats() -> Dictionary:
	return _driver_stats.duplicate()

func _initialize_driver() -> void:
	_driver_stats = driver_config.snapshot() if driver_config != null else {}
	_loadout_valid = not _driver_stats.is_empty()
	if not _loadout_valid:
		feedback = "INVALID DRIVER"
		return
	control_energy = _driver_stats.max_energy
	reserve_remaining = _driver_stats.reserve_energy

func _ready() -> void:
	player.connect("player_disabled", _on_player_disabled)
	get_node("../CombatSystem").connect("enemy_impact", _on_enemy_impact)
	_initialize_driver()
	control_energy_changed.emit(control_energy, float(_driver_stats.get("max_energy", 0.0)))
	_update_interface()

func _process(_delta: float) -> void:
	_update_interface()
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if player.is_disabled or not _loadout_valid:
		return
	# 保留事件坐标，避免在物理查询前鼠标移动导致目标变化。
	if event.is_action_pressed("ui_cancel"):
		pending_inputs.append(event)
		get_viewport().set_input_as_handled()
		return
	var mouse_button := event as InputEventMouseButton
	if mouse_button == null:
		return
	if mouse_button.button_index == MOUSE_BUTTON_RIGHT or (mouse_button.button_index == MOUSE_BUTTON_LEFT and mouse_button.pressed):
		pending_inputs.append(mouse_button)
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	# 只在物理步查询空间，禁止失效玩家继续操控。
	if player.is_disabled or not _loadout_valid:
		pending_inputs.clear()
		return
	if lock_active and (not is_instance_valid(locked_target) or not _can_control(locked_target)):
		_cancel_redirect("TARGET LOST")
	for event in pending_inputs:
		if event.is_action_pressed("ui_cancel"):
			_cancel_redirect("CANCELLED")
			continue
		var mouse_button := event as InputEventMouseButton
		var point := get_canvas_transform().affine_inverse() * mouse_button.position
		if mouse_button.button_index == MOUSE_BUTTON_LEFT:
			_apply_impulse_to_target(point)
		elif mouse_button.pressed:
			_begin_redirect(point)
		else:
			_complete_redirect(point)
	pending_inputs.clear()
	_prune_reaction_tickets()
	_restore_from_reserve(delta)

func _find_target(point: Vector2) -> RigidBody2D:
	if not _loadout_valid:
		return null
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = CONTROLLABLE_LAYER
	query.collide_with_bodies = true
	var hits: Array[Dictionary] = get_world_2d().direct_space_state.intersect_point(query, 8)
	for hit in hits:
		var collider: Object = hit.get("collider")
		var body := collider as RigidBody2D
		if _can_control(body):
			return body
	return null

func _can_control(body: RigidBody2D) -> bool:
	return _loadout_valid and is_instance_valid(body) and not body.is_queued_for_deletion() and (body.collision_layer & CONTROLLABLE_LAYER) != 0 and body.mass <= float(_driver_stats.max_mass) and player.global_position.distance_to(body.global_position) <= float(_driver_stats.max_distance)

func _apply_impulse_to_target(point: Vector2) -> void:
	var target := _find_target(point)
	if target == null:
		feedback = "NO TARGET"
		return
	var direction := (target.global_position - player.global_position).normalized()
	if direction.is_zero_approx():
		feedback = "NO DIRECTION"
		return
	var impulse := direction * float(_driver_stats.impulse_strength)
	# 免费冲击改变轨迹，先前付费折轨的回收资格失效。
	_reaction_tickets.erase(target.get_instance_id())
	target.apply_central_impulse(impulse)
	feedback = "IMPULSE APPLIED"
	impulse_applied.emit(target, impulse)

func _begin_redirect(point: Vector2) -> void:
	lock_active = false
	locked_target = _find_target(point)
	if locked_target == null:
		feedback = "NO TARGET"
		return
	if locked_target.linear_velocity.length() < MIN_REDIRECT_SPEED:
		_cancel_redirect("IMPULSE FIRST")
		return
	lock_active = true
	feedback = "LOCKED"
	target_locked.emit(locked_target)

func _complete_redirect(point: Vector2) -> void:
	if not lock_active:
		return
	if not is_instance_valid(locked_target) or not _can_control(locked_target):
		_cancel_redirect("TARGET LOST")
		return
	var velocity_before := locked_target.linear_velocity
	var speed := velocity_before.length()
	if speed < MIN_REDIRECT_SPEED:
		_cancel_redirect("IMPULSE FIRST")
		return
	var direction := (point - locked_target.global_position).normalized()
	if direction.is_zero_approx():
		_cancel_redirect("NO DIRECTION")
		return
	var velocity_after := direction * speed
	# 折轨保持释放时的速率，成本取决于实际速度矢量变化。
	var cost := locked_target.mass * velocity_before.distance_to(velocity_after) * float(_driver_stats.redirect_cost_scale)
	if control_energy < cost:
		_cancel_redirect("ENERGY LOW")
		return
	var target := locked_target
	lock_active = false
	locked_target = null
	target.linear_velocity = velocity_after
	target.sleeping = false
	control_energy -= cost
	_register_paid_redirect(target, cost)
	feedback = "REDIRECT APPLIED"
	target_released.emit(target, cost)
	control_energy_changed.emit(control_energy, float(_driver_stats.max_energy))

# 仅成功支付的折轨产生资格。再次折轨覆盖旧资格；零成本折轨不会产生资格。
func _register_paid_redirect(target: RigidBody2D, cost: float) -> void:
	var id := target.get_instance_id()
	_reaction_tickets.erase(id)
	if cost <= 0.000001:
		return
	var frame := Engine.get_physics_frames()
	_reserve_resume_frame = frame + RESERVE_DELAY_FRAMES
	var ratio: float = _driver_stats.reaction_refund_ratio
	if ratio > 0.0:
		_reaction_tickets[id] = {"credit": cost * ratio, "expires": frame + REACTION_WINDOW_FRAMES}

func _prune_reaction_tickets() -> void:
	var frame := Engine.get_physics_frames()
	for id in _reaction_tickets.keys():
		if not is_instance_id_valid(id) or frame > int(_reaction_tickets[id].expires):
			_reaction_tickets.erase(id)
			continue
		var body := instance_from_id(id) as RigidBody2D
		if body == null or body.is_queued_for_deletion():
			_reaction_tickets.erase(id)

# 只有 Combat System 的真实敌人损伤事件能触发回收；首次有效命中即消耗资格。
func _on_enemy_impact(source: RigidBody2D, _enemy: RigidBody2D, actual_damage: float) -> void:
	if not _loadout_valid or player.is_disabled or not is_finite(actual_damage) or actual_damage <= 0.0:
		return
	if not is_instance_valid(source) or source.is_queued_for_deletion():
		return
	var id := source.get_instance_id()
	if not _reaction_tickets.has(id):
		return
	var ticket: Dictionary = _reaction_tickets[id]
	_reaction_tickets.erase(id)
	if Engine.get_physics_frames() > int(ticket.expires):
		return
	var amount := minf(float(ticket.credit), maxf(0.0, float(_driver_stats.max_energy) - control_energy))
	if amount > 0.0:
		_add_recovered_energy(amount, &"reaction")

# 储备是房间内有限资源；延迟后自动转移，不在锁定、失效或满能量时消耗。
func _restore_from_reserve(delta: float) -> void:
	if lock_active or reserve_remaining <= 0.0 or Engine.get_physics_frames() < _reserve_resume_frame:
		return
	var amount := minf(reserve_remaining, minf(float(_driver_stats.reserve_rate) * delta, maxf(0.0, float(_driver_stats.max_energy) - control_energy)))
	if amount > 0.0:
		reserve_remaining = maxf(0.0, reserve_remaining - amount)
		_add_recovered_energy(amount, &"reserve")

func _add_recovered_energy(amount: float, reason: StringName) -> void:
	control_energy = minf(float(_driver_stats.max_energy), control_energy + amount)
	energy_recovered.emit(amount, reason)
	control_energy_changed.emit(control_energy, float(_driver_stats.max_energy))

func _cancel_redirect(reason: String) -> void:
	lock_active = false
	locked_target = null
	feedback = reason

func _on_player_disabled() -> void:
	pending_inputs.clear()
	_reaction_tickets.clear()
	_cancel_redirect("PLAYER DISABLED")

func _update_interface() -> void:
	status_label.text = "MOTION LABORATORY  /  P4\nA / D Move    Space Jump    Shift Evade\nLMB Impulse    Hold RMB / Aim / Release Redirect\nEsc Cancel  /  " + feedback
	if not _loadout_valid:
		info_label.text = "VECTOR SYSTEM\nINVALID DRIVER CONFIGURATION"
		return
	info_label.text = "%s\nImpulse     %d\nRedirect    %s\nEnergy      %d / %d\nHull        %d / 100\nRange       %d px    Mass <= %.2f" % [_driver_stats.driver_name, roundi(float(_driver_stats.impulse_strength)), feedback, roundi(control_energy), roundi(float(_driver_stats.max_energy)), roundi(player.health), roundi(float(_driver_stats.max_distance)), float(_driver_stats.max_mass)]
	if float(_driver_stats.reaction_refund_ratio) > 0.0 or float(_driver_stats.reserve_energy) > 0.0:
		info_label.text += "\nRecovery    %d%%   Reserve %.1f / %.0f" % [roundi(float(_driver_stats.reaction_refund_ratio) * 100.0), reserve_remaining, float(_driver_stats.reserve_energy)]

func _draw() -> void:
	if not is_instance_valid(locked_target) or locked_target.is_queued_for_deletion():
		return
	var target_position := to_local(locked_target.global_position)
	var cursor_position := get_local_mouse_position()
	draw_line(target_position, cursor_position, Color("65DACE"), 3.0)
	draw_circle(target_position, 27.0, Color(0.396078, 0.854902, 0.8, 0.12))
	draw_arc(target_position, 27.0, 0.0, TAU, 32, Color("65DACE"), 2.0)
