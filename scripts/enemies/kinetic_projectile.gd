extends RigidBody2D
## 敌方弹体。使用真实刚体速度移动，命中玩家后造成一次伤害。

@export var damage := 18.0
@export var retire_outside_room := false
@export var guard_shot := false
var player_controlled := false
var show_tracer := false
var _lifetime := 4.0
# 路线房间使用固定 1280×720 视口，允许少量边缘余量。
const ROOM_CLEANUP_BOUNDS := Rect2(-256, -256, 1792, 1232)

func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	if guard_shot:
		# 未受玩家操控的守卫弹体不误伤同阵营；操控成功后解除豁免。
		for child in get_parent().get_children():
			if child is RigidBody2D and child.is_in_group("vector_enemies"):
				add_collision_exception_with(child)
		var vector := get_parent().get_node("VectorSystem")
		vector.impulse_applied.connect(_on_controlled)
		vector.target_released.connect(_on_controlled)
	queue_redraw()

func _on_controlled(target: RigidBody2D, _value: Variant) -> void:
	if target != self or player_controlled or not guard_shot:
		return
	player_controlled = true
	for child in get_collision_exceptions():
		if is_instance_valid(child) and child.is_in_group("vector_enemies"):
			remove_collision_exception_with(child)
	queue_redraw()

func _physics_process(delta: float) -> void:
	if show_tracer:
		queue_redraw()
	if guard_shot:
		_lifetime -= delta
		if _lifetime <= 0.0:
			queue_free()
			return
	# 离开路线房间的弹体不再参与模拟；不影响仍在可玩区域内的折轨。
	if retire_outside_room and not ROOM_CLEANUP_BOUNDS.has_point(position):
		queue_free()

func _on_body_entered(body: Node) -> void:
	if is_queued_for_deletion():
		return
	if guard_shot and body is StaticBody2D:
		queue_free()
		return
	if body.has_method("apply_damage"):
		body.apply_damage(damage)
		queue_free()

func _draw() -> void:
	var danger := Color("65DACE") if player_controlled else Color("D97470")
	# 普通守卫的尾焰跟随真实速度。首领的大型能量球由首领脚本绘制外圈。
	if show_tracer and not linear_velocity.is_zero_approx():
		var tail := -linear_velocity.normalized().rotated(-global_rotation)
		var side := tail.orthogonal()
		var streak := PackedVector2Array([side * 6.0, tail * 37.0, -side * 6.0])
		draw_colored_polygon(streak, Color(danger, 0.6))
		draw_line(tail * 5.0, tail * 26.0, Color("FFE7BD"), 1.8, true)
		draw_circle(Vector2.ZERO, 15.0, Color(danger, 0.16))
		draw_circle(Vector2.ZERO, 8.5, Color("10212C"))
		draw_circle(Vector2.ZERO, 7.0, danger)
		draw_circle(-tail, 3.8, Color("FFF4DB"))
		return
	draw_circle(Vector2.ZERO, 12.0, Color(danger, 0.18))
	draw_circle(Vector2.ZERO, 7.0, danger)
	draw_line(Vector2(-22, 0), Vector2(-8, 0), danger, 3.0)
	draw_line(Vector2(8, 0), Vector2(22, 0), Color("DEE5DF"), 2.0)
