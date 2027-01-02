extends Node2D
## Vector System 负责输入请求、物理步目标查询、冲击、折轨和能量边界。

signal target_locked(target: RigidBody2D)
signal target_released(target: RigidBody2D, cost: float)
signal impulse_applied(target: RigidBody2D, impulse: Vector2)
signal control_energy_changed(current: float, maximum: float)
signal energy_recovered(amount: float, reason: StringName)
signal redirect_committed(target: RigidBody2D, previous: Vector2, current: Vector2, cost: float)

const Driver = preload("res://scripts/equipment/vector_driver.gd")
# 基准常量保留用于 P2 回归对照，实际参数来自装备快照。
const MAX_ENERGY := Driver.BASE_ENERGY
const MAX_DISTANCE := Driver.BASE_RANGE
const MAX_MASS := Driver.BASE_MASS
const IMPULSE_STRENGTH := Driver.BASE_IMPULSE
const MIN_REDIRECT_SPEED := Driver.MIN_REDIRECT_SPEED
const REDIRECT_COST_SCALE := Driver.BASE_REDIRECT_COST

@export var driver_config: Driver = preload("res://resources/equipment/standard_driver.tres")
# 房间入树前接收本轮强化，独立实验室默认使用基础装配。
var upgrade := Driver.Upgrade.NONE
var followup_upgrade := Driver.Upgrade.NONE
# 由主场景在入树前设置；默认满能量，不影响容量与原有恢复机制。
var initial_energy_fraction := 1.0
const CONTROLLABLE_LAYER := 4
# 只限制玩家冲击注入的速度，不截断引擎碰撞产生的速度或折轨速率。
const IMPULSE_SPEED_LIMIT := 1400.0
const REACTION_WINDOW_FRAMES := 120
const RESERVE_DELAY_FRAMES := 45

@onready var player: CharacterBody2D = get_node("../Player")
@onready var status_label: Label = get_node("../Interface/Status")
@onready var info_label: Label = get_node("../Interface/InfoPanel/Text")
@onready var resource_meters: HBoxContainer = get_node("../Interface/RoomResources")
@onready var energy_amount: Label = resource_meters.get_node("Energy/Amount")
@onready var energy_meter: ProgressBar = resource_meters.get_node("Energy/Meter")
@onready var hull_amount: Label = resource_meters.get_node("Hull/Amount")
@onready var hull_meter: ProgressBar = resource_meters.get_node("Hull/Meter")

var control_energy := 0.0
var _driver_stats: Dictionary = {}
var _loadout_valid := false
var reserve_remaining := 0.0
var _reserve_resume_frame := 0
# 房间有效物理步时钟，暂停时不递增；玩家失效时仍随房间模拟推进。
var _simulation_frame := 0
# 每个目标最多保留最近一次付费折轨的回收资格；仅存实例 ID 和数值。
var _reaction_tickets: Dictionary[int, Dictionary] = {}
var locked_target: RigidBody2D
var lock_active := false
var feedback := "READY"
var pending_inputs: Array[InputEvent] = []
var _pointer_world := Vector2.ZERO
var _pointer_known := false
var _hover_target: RigidBody2D
const ACCENT := Color("65DACE")
const BLOCKED := Color("D97470")
const MUTED := Color("D6AD77")

# 运行时只读数值快照，避免共享 Resource 被修改后改变当前房间规则。
func get_driver_stats() -> Dictionary:
	return _driver_stats.duplicate()

func _initialize_driver() -> void:
	_driver_stats = driver_config.snapshot(upgrade, followup_upgrade) if driver_config != null else {}
	_loadout_valid = not _driver_stats.is_empty()
	if not _loadout_valid:
		feedback = "INVALID DRIVER"
		return
	control_energy = float(_driver_stats.max_energy) * clampf(initial_energy_fraction, 0.0, 1.0)
	reserve_remaining = _driver_stats.reserve_energy

func _ready() -> void:
	player.connect("player_disabled", _on_player_disabled)
	get_window().focus_exited.connect(_on_focus_exited)
	z_index = 5
	get_node("../CombatSystem").connect("enemy_impact", _on_enemy_impact)
	_initialize_driver()
	resource_meters.visible = _loadout_valid
	if _loadout_valid:
		energy_meter.max_value = float(_driver_stats.max_energy)
		hull_meter.max_value = player.MAX_HEALTH
	control_energy_changed.emit(control_energy, float(_driver_stats.get("max_energy", 0.0)))
	_update_interface()

func _process(_delta: float) -> void:
	_update_interface()
	queue_redraw()

# 指针坐标独立于操作队列：HUD 上的移动仍能更新预览。
func _input(event: InputEvent) -> void:
	var mouse := event as InputEventMouse
	if mouse != null:
		_pointer_world = get_canvas_transform().affine_inverse() * mouse.position
		_pointer_known = true

func _on_focus_exited() -> void:
	# 窗口失焦不执行已排队的输入，也不保留右键锁定。
	pending_inputs.clear()
	_hover_target = null
	_pointer_known = false
	if lock_active:
		_cancel_redirect("FOCUS LOST")

# 暂停与恢复只清理临时输入和锁定，保留已支付的反应资格及资源预算。
func clear_transient_input(reason: String) -> void:
	pending_inputs.clear()
	_hover_target = null
	_pointer_known = false
	_cancel_redirect(reason if _loadout_valid and not player.is_disabled else ("PLAYER DISABLED" if player.is_disabled else "INVALID DRIVER"))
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
	_simulation_frame += 1
	# 只在物理步查询空间，禁止失效玩家继续操控。
	if player.is_disabled or not _loadout_valid:
		pending_inputs.clear()
		_hover_target = null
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
	_hover_target = _target_at_point(_pointer_world, false) if _pointer_known and not lock_active else null

func _find_target(point: Vector2) -> RigidBody2D:
	return _target_at_point(point, true)

# 重叠目标优先选可控者，再按指针距离和实例 ID 稳定排序。
func _target_at_point(point: Vector2, eligible_only: bool) -> RigidBody2D:
	if not _loadout_valid:
		return null
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = CONTROLLABLE_LAYER
	query.collide_with_bodies = true
	var hits := get_world_2d().direct_space_state.intersect_point(query, 32)
	var best: RigidBody2D
	var best_score := INF
	for hit in hits:
		var body := hit.get("collider") as RigidBody2D
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			continue
		var eligible := _can_control(body)
		if eligible_only and not eligible:
			continue
		var score := point.distance_squared_to(body.global_position)
		if not eligible:
			score += 1000000.0
		if score < best_score or (score == best_score and is_instance_valid(best) and body.get_instance_id() < best.get_instance_id()):
			best = body
			best_score = score
	return best

func _control_rejection(body: RigidBody2D) -> String:
	if not _loadout_valid:
		return "INVALID DRIVER"
	if player.is_disabled:
		return "PLAYER DISABLED"
	if not is_instance_valid(body) or body.is_queued_for_deletion() or (body.collision_layer & CONTROLLABLE_LAYER) == 0:
		return "TARGET LOST"
	if body.freeze:
		return "TARGET FIXED"
	if body.mass > float(_driver_stats.max_mass):
		return "MASS LIMIT"
	if player.global_position.distance_to(body.global_position) > float(_driver_stats.max_distance):
		return "OUT OF RANGE"
	return ""

func _can_control(body: RigidBody2D) -> bool:
	return _control_rejection(body).is_empty()

# 预览和实际释放共用此只读报价；速度可能在下一物理步变化。
func quote_redirect(body: RigidBody2D, point: Vector2) -> Dictionary:
	var reason := _control_rejection(body)
	if not reason.is_empty():
		return {"reason": reason}
	var before: Vector2 = PhysicsServer2D.body_get_state(body.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY)
	if not before.is_finite() or not point.is_finite():
		return {"reason": "INVALID MOTION"}
	var speed := before.length()
	if speed < MIN_REDIRECT_SPEED:
		return {"reason": "IMPULSE FIRST", "speed": speed}
	var direction := (point - body.global_position).normalized()
	if direction.is_zero_approx():
		return {"reason": "NO DIRECTION", "speed": speed}
	var after := direction * speed
	var cost := body.mass * before.distance_to(after) * float(_driver_stats.redirect_cost_scale)
	return {"reason": "ENERGY LOW" if control_energy < cost else "READY", "speed": speed, "cost": cost, "before": before, "velocity": after}

# 读取物理服务的即时速度，包含同一物理步内此前的冲量。
# 在请求方向上求解允许的最大速度增量，不能用直接修改速度代替冲量。
func quote_impulse(body: RigidBody2D, direction: Vector2) -> Dictionary:
	var reason := _control_rejection(body)
	if not reason.is_empty():
		return {"reason": reason}
	if not direction.is_finite() or direction.is_zero_approx():
		return {"reason": "NO DIRECTION"}
	var velocity: Vector2 = PhysicsServer2D.body_get_state(body.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY)
	if not velocity.is_finite() or not is_finite(body.mass) or body.mass <= 0.0:
		return {"reason": "INVALID MOTION"}
	if velocity.length_squared() > IMPULSE_SPEED_LIMIT * IMPULSE_SPEED_LIMIT + 0.1:
		return {"reason": "SPEED LIMIT"}
	var axis := direction.normalized()
	var along := velocity.dot(axis)
	var remaining := IMPULSE_SPEED_LIMIT * IMPULSE_SPEED_LIMIT - velocity.length_squared()
	var max_delta := maxf(0.0, sqrt(maxf(0.0, along * along + remaining)) - along)
	var strength := minf(float(_driver_stats.impulse_strength), body.mass * max_delta)
	if strength <= 0.001:
		return {"reason": "SPEED LIMIT"}
	return {"reason": "READY", "impulse": axis * strength, "limited": strength < float(_driver_stats.impulse_strength) - 0.001}

func _apply_impulse_to_target(point: Vector2) -> void:
	var target := _find_target(point)
	if target == null:
		feedback = "NO TARGET"
		return
	var direction := target.global_position - player.global_position
	var quote := quote_impulse(target, direction)
	if quote.reason != "READY":
		feedback = quote.reason
		return
	var impulse: Vector2 = quote.impulse
	# 只有实际施加的冲量才使先前的折轨回收资格失效。
	_reaction_tickets.erase(target.get_instance_id())
	target.apply_central_impulse(impulse)
	feedback = "IMPULSE LIMITED" if quote.limited else "IMPULSE APPLIED"
	impulse_applied.emit(target, impulse)

func _begin_redirect(point: Vector2) -> void:
	lock_active = false
	locked_target = _find_target(point)
	if locked_target == null:
		feedback = "NO TARGET"
		return
	var current_velocity: Vector2 = PhysicsServer2D.body_get_state(locked_target.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY)
	if not current_velocity.is_finite():
		_cancel_redirect("INVALID MOTION")
		return
	if current_velocity.length() < MIN_REDIRECT_SPEED:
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
	var quote := quote_redirect(locked_target, point)
	if quote.reason != "READY":
		_cancel_redirect(quote.reason)
		return
	var velocity_before: Vector2 = quote.before
	var velocity_after: Vector2 = quote.velocity
	var cost: float = quote.cost
	var target := locked_target
	lock_active = false
	locked_target = null
	target.linear_velocity = velocity_after
	target.sleeping = false
	control_energy -= cost
	_register_paid_redirect(target, cost)
	feedback = "REDIRECT APPLIED"
	target_released.emit(target, cost)
	redirect_committed.emit(target, velocity_before, velocity_after, cost)
	control_energy_changed.emit(control_energy, float(_driver_stats.max_energy))

# 仅成功支付的折轨产生资格。再次折轨覆盖旧资格；零成本折轨不会产生资格。
func _register_paid_redirect(target: RigidBody2D, cost: float) -> void:
	var id := target.get_instance_id()
	_reaction_tickets.erase(id)
	if cost <= 0.000001:
		return
	var frame := _simulation_frame
	_reserve_resume_frame = frame + RESERVE_DELAY_FRAMES
	var ratio: float = _driver_stats.reaction_refund_ratio
	if ratio > 0.0:
		_reaction_tickets[id] = {"credit": cost * ratio, "expires": frame + REACTION_WINDOW_FRAMES}

func _prune_reaction_tickets() -> void:
	var frame := _simulation_frame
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
	if _simulation_frame > int(ticket.expires):
		return
	var amount := minf(float(ticket.credit), maxf(0.0, float(_driver_stats.max_energy) - control_energy))
	if amount > 0.0:
		_add_recovered_energy(amount, &"reaction")

# 储备是房间内有限资源；延迟后自动转移，不在锁定、失效或满能量时消耗。
func _restore_from_reserve(delta: float) -> void:
	if lock_active or reserve_remaining <= 0.0 or _simulation_frame < _reserve_resume_frame:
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
	_hover_target = null
	_reaction_tickets.clear()
	_cancel_redirect("PLAYER DISABLED")

func _update_interface() -> void:
	var cancel_hint := "ESC Cancel" if get_parent().get_node_or_null("TrialPause") == null else "ESC Cancel / Pause   |   P Pause"
	status_label.text = tr("A / D Move    SPACE Jump    SHIFT Evade\nLMB Impulse    Hold RMB / Aim / Release Redirect") + "\n" + tr(cancel_hint) + "   |   " + tr(feedback)
	if not _loadout_valid:
		info_label.text = tr("VECTOR SYSTEM\nINVALID DRIVER CONFIGURATION")
		return
	# 顶栏读取当前房间的实际数值。仪表使用房间容量，文字保留精确数值。
	energy_meter.value = control_energy
	hull_meter.value = player.health
	energy_amount.text = tr("ENERGY  %.1f / %.0f") % [control_energy, energy_meter.max_value]
	hull_amount.text = tr("HULL  %.0f / %.0f") % [player.health, hull_meter.max_value]
	info_label.text = tr(_driver_stats.driver_name) + "\n" + tr("Impulse %d  |  Range %d px  |  Mass <= %.2f") % [roundi(float(_driver_stats.impulse_strength)), roundi(float(_driver_stats.max_distance)), float(_driver_stats.max_mass)]
	if float(_driver_stats.reaction_refund_ratio) > 0.0 or float(_driver_stats.reserve_energy) > 0.0:
		info_label.text += "\n" + tr("Refund %d%%  |  Reserve %.1f / %.0f") % [roundi(float(_driver_stats.reaction_refund_ratio) * 100.0), reserve_remaining, float(_driver_stats.reserve_energy)]
	if lock_active and is_instance_valid(locked_target):
		var quote := quote_redirect(locked_target, _pointer_world)
		if quote.has("cost"):
			info_label.text += "\n" + tr("Aim cost %.1f  |  %s") % [float(quote.cost), tr(quote.reason)]
	elif is_instance_valid(_hover_target):
		var reason := _control_rejection(_hover_target)
		if reason.is_empty():
			var impulse_quote := quote_impulse(_hover_target, _hover_target.global_position - player.global_position)
			if impulse_quote.reason == "SPEED LIMIT":
				reason = "IMPULSE SPEED LIMIT"
		info_label.text += "\n" + tr("Target: %s") % tr("AVAILABLE" if reason.is_empty() else reason)

func _draw_arrow(origin: Vector2, direction: Vector2, tint: Color, width: float) -> void:
	if direction.length() < 0.01:
		return
	var tip := origin + direction
	var back := direction.normalized() * 11.0
	draw_line(origin, tip, tint, width, true)
	draw_colored_polygon(PackedVector2Array([tip, tip - back + back.orthogonal() * 0.45, tip - back - back.orthogonal() * 0.45]), tint)

func _draw_caption(point: Vector2, message: String, tint: Color) -> void:
	var font := ThemeDB.fallback_font
	var extent := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	var anchor := Vector2(clampf(point.x, 8.0, maxf(8.0, 1270.0 - extent.x)), clampf(point.y, 88.0, 630.0))
	draw_rect(Rect2(anchor + Vector2(-5, -15), Vector2(extent.x + 10, 23)), Color("101922"))
	draw_string(font, anchor, message, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, tint)

# 悬停使用开口角框，锁定使用双环。底色保证标记在亮部和暗部都清楚。
func _draw_target_marker(origin: Vector2, tint: Color) -> void:
	var shade := Color("101922")
	if lock_active:
		draw_arc(origin, 26.0, 0.0, TAU, 40, shade, 5.0, true)
		draw_arc(origin, 26.0, 0.0, TAU, 40, tint, 2.0, true)
		draw_arc(origin, 31.0, 0.0, TAU, 40, Color(tint, 0.54), 1.0, true)
		for axis in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(origin + axis * 29.0, origin + axis * 36.0, tint, 2.0, true)
		return
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var tip: Vector2 = origin + corner * 24.0
		var points := PackedVector2Array([tip - Vector2(corner.x * 11.0, 0), tip, tip - Vector2(0, corner.y * 11.0)])
		draw_polyline(points, shade, 4.0, true)
		draw_polyline(points, tint, 1.8, true)

func _draw() -> void:
	if player.is_disabled or not _loadout_valid:
		return
	var target := locked_target if lock_active else _hover_target
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		return
	var origin := to_local(target.global_position)
	var reason := _control_rejection(target)
	var tint := ACCENT if reason.is_empty() else BLOCKED
	var speed := target.linear_velocity.length()
	if not lock_active:
		_draw_target_marker(origin, tint)
		var action_hint := reason
		if reason.is_empty():
			action_hint = "LMB IMPULSE" if speed < MIN_REDIRECT_SPEED else "LMB / RMB"
			var impulse_quote := quote_impulse(target, target.global_position - player.global_position)
			if impulse_quote.reason == "SPEED LIMIT":
				action_hint = "RMB / SPEED LIMIT"
			elif impulse_quote.reason == "READY" and impulse_quote.limited:
				action_hint = "LMB LIMITED / RMB"
		var description := "M %.2f  |  %.0f px/s  |  %s" % [target.mass, speed, tr(action_hint)]
		_draw_caption(origin + Vector2(-38, -42), description, tint)
		return
	var quote := quote_redirect(target, _pointer_world)
	tint = ACCENT if quote.reason == "READY" else BLOCKED
	_draw_target_marker(origin, tint)
	# 箭头表示速度方向和相对量级，不是承诺未来碰撞路径。
	var actual: Vector2 = quote.get("before", target.linear_velocity)
	_draw_arrow(origin, actual.limit_length(720.0) * 0.22, MUTED, 2.0)
	if quote.has("velocity"):
		var desired: Vector2 = quote.velocity
		draw_dashed_line(origin, to_local(_pointer_world), Color(tint, 0.42), 1.0, 8.0)
		_draw_arrow(origin, desired.limit_length(720.0) * 0.22, tint, 3.0)
		_draw_caption(origin + Vector2(-45, -42), tr("AIM %.1f ENERGY  |  %s") % [float(quote.cost), tr(quote.reason)], tint)
	else:
		_draw_caption(origin + Vector2(-45, -42), tr(quote.reason), BLOCKED)
