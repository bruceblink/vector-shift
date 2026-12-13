extends Area2D
## 动量开关：只有本房间实验刚体以足够线动量进入感应区才能一次性激活。
signal activated(body: RigidBody2D, momentum: float)

@export var required_momentum := 180.0
# 回流舱需要同一刚体已经实际反弹并向左通过；其他开关维持原规则。
@export var require_rebound := false
var is_activated := false
var activation_count := 0
var last_momentum := 0.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	queue_redraw()

func _on_body_entered(node: Node) -> void:
	var body := node as RigidBody2D
	if is_activated or body == null or body.is_queued_for_deletion() or body.freeze:
		return
	if body.get_parent() != get_parent() or not body.is_in_group("kinetic_objects"):
		return
	if require_rebound:
		var rail := get_parent().get_node_or_null("ReboundRail")
		if rail == null or not rail.has_rebounded(body) or body.linear_velocity.x >= -80.0:
			return
	var momentum := body.mass * body.linear_velocity.length()
	if not is_finite(momentum) or not is_finite(required_momentum) or required_momentum <= 0.0 or momentum < required_momentum:
		return
	is_activated = true
	activation_count += 1
	last_momentum = momentum
	activated.emit(body, momentum)
	queue_redraw()

func _draw() -> void:
	var tint := Color("65DACE") if is_activated else Color("D6AD77")
	draw_rect(Rect2(-14, -42, 28, 84), Color(tint, 0.08))
	draw_rect(Rect2(-14, -42, 28, 84), tint, false, 1.5)
	for y in [-38, 28]:
		draw_rect(Rect2(-18, y, 36, 10), Color("344650"))
		draw_line(Vector2(-10, y + 5), Vector2(10, y + 5), tint, 2.0)
	var message := "SWITCH ONLINE" if is_activated else ("RETURN SWITCH" if require_rebound else "MOMENTUM SWITCH")
	draw_string(ThemeDB.fallback_font, Vector2(-59, -51), tr(message), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)
	if not is_activated:
		draw_string(ThemeDB.fallback_font, Vector2(-37, 56), "P >= %.0f" % required_momentum, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, tint)
