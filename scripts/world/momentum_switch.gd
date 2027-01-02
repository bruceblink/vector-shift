extends Area2D
## 动量开关：只有本房间实验刚体以足够线动量进入感应区才能一次性激活。
signal activated(body: RigidBody2D, momentum: float)

const CAP_TEXTURE := preload("res://assets/assembly_station/switch-cap.png")

@export var required_momentum := 180.0
# 双路和校准开关只接受指定的配重，制动和再冲击也须来自同一配重。
@export var assigned_cargo: RigidBody2D
@export var switch_label := ""
# 回流舱需要同一刚体已经实际反弹并向左通过；其他开关维持原规则。
@export var require_rebound := false
# 空轨拦截要求两件配重先碰撞。直接冲击 B 经过开关不能预先通电。
@export var require_relay := false
# 校准舱只接受指定货物在真实减速后的主动向右冲量；其他开关不受影响。
@export var require_brake_recovery := false
var brake_observed := false
var recovery_observed := false
var is_activated := false
var activation_count := 0
var last_momentum := 0.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	if require_brake_recovery:
		var field := get_parent().get_node_or_null("BrakingField")
		var vector := get_parent().get_node_or_null("VectorSystem")
		if field != null and vector != null:
			field.braked.connect(_on_calibration_brake)
			vector.impulse_applied.connect(_on_calibration_impulse)
	queue_redraw()

func _on_body_entered(node: Node) -> void:
	var body := node as RigidBody2D
	if is_activated or body == null or body.is_queued_for_deletion() or body.freeze:
		return
	if body.get_parent() != get_parent() or not body.is_in_group("kinetic_objects"):
		return
	if assigned_cargo != null and body != assigned_cargo:
		return
	if require_relay and not get_parent().get_node("CombatRoom").relayed:
		return
	if require_rebound:
		var rail := get_parent().get_node_or_null("ReboundRail")
		if rail == null or not rail.has_rebounded(body) or body.linear_velocity.x >= -80.0:
			return
	if require_brake_recovery:
		if not recovery_observed or body.linear_velocity.x < 80.0:
			return
	var momentum := body.mass * body.linear_velocity.length()
	if not is_finite(momentum) or not is_finite(required_momentum) or required_momentum <= 0.0 or momentum < required_momentum:
		return
	is_activated = true
	activation_count += 1
	last_momentum = momentum
	activated.emit(body, momentum)
	queue_redraw()

# 只有实际减速事件才建立资格；再次进入制动场会重置再加速状态。
func _on_calibration_brake(body: RigidBody2D, before: Vector2, after: Vector2) -> void:
	if is_activated or body != assigned_cargo:
		return
	brake_observed = before.is_finite() and after.is_finite() and before.x >= 80.0 and after.x > 0.0 and before.length() - after.length() > 0.01
	recovery_observed = false
	queue_redraw()

# Vector System 仅在成功施加冲量后发出信号；其他物体或反向冲量不能完成校准。
func _on_calibration_impulse(body: RigidBody2D, impulse: Vector2) -> void:
	if is_activated or not brake_observed or body != assigned_cargo:
		return
	recovery_observed = impulse.is_finite() and impulse.x > 0.01
	queue_redraw()

func _draw() -> void:
	var tint := Color("65DACE") if is_activated else Color("D6AD77")
	draw_rect(Rect2(-14, -42, 28, 84), Color(tint, 0.08))
	draw_rect(Rect2(-14, -42, 28, 84), tint, false, 1.5)
	# 端盖只占据感应区边缘，通行区域保持半透明。
	for y in [-42, 30]:
		draw_texture_rect(CAP_TEXTURE, Rect2(-18, y, 36, 12), false)
		draw_line(Vector2(-10, y + 6), Vector2(10, y + 6), tint, 2.0)
	var message := "SWITCH ONLINE" if is_activated else ("RETURN SWITCH" if require_rebound else "MOMENTUM SWITCH")
	if not is_activated and not switch_label.is_empty():
		message = switch_label
	if require_brake_recovery and not is_activated:
		message = "CALIBRATION: PASS" if recovery_observed else ("CALIBRATION: BOOST" if brake_observed else "CALIBRATION: BRAKE")
	draw_string(ThemeDB.fallback_font, Vector2(-59, -51), tr(message), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)
	# 激活后用实测动量替换阈值，读数留在端盖下方，避开短时碰撞文字。
	var readout := "P = %.0f" % last_momentum if is_activated else "P >= %.0f" % required_momentum
	draw_string(ThemeDB.fallback_font, Vector2(-37, 56), readout, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, tint)
