extends RigidBody2D
## 基础物理敌人。保留真实刚体运动，接收 Combat System 已结算的相对速度。

signal damage_taken(amount: float, remaining_health: float)
signal destroyed

@export var max_health := 40.0
@export var impact_threshold := 100.0
@export var impact_scale := 0.12
@export var enemy_label := "DRONE"

var health := 40.0

func _ready() -> void:
	health = max_health
	contact_monitor = true
	max_contacts_reported = 8
	queue_redraw()

func resolve_impact(relative_speed: float) -> void:
	# 失效对象不能重复发出 destroyed 事件。
	if health <= 0.0 or is_queued_for_deletion():
		return
	var amount: float = maxf(0.0, (relative_speed - impact_threshold) * impact_scale)
	if amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	damage_taken.emit(amount, health)
	queue_redraw()
	if health <= 0.0:
		destroyed.emit()
		queue_free()

# 刚体旋转后刷新绘制，确保标签和生命条保持水平。
func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var danger := Color("D97470")
	var chassis := Color("344650")
	var core := Color("101922")
	var health_ratio := clampf(health / maxf(max_health, 0.001), 0.0, 1.0)
	draw_circle(Vector2.ZERO, 26.0, Color(danger, 0.08))
	# 地面机与悬空守卫具有不同轮廓，但复用原物理碰撞形状。
	if is_zero_approx(gravity_scale):
		var shell := PackedVector2Array([Vector2(-18,0),Vector2(-10,-14),Vector2(10,-14),Vector2(18,0),Vector2(10,14),Vector2(-10,14)])
		draw_colored_polygon(shell, chassis)
		draw_line(Vector2(-17, -4), Vector2(-23, 5), danger, 3.0, true)
		draw_line(Vector2(17, -4), Vector2(23, 5), danger, 3.0, true)
	else:
		draw_circle(Vector2.ZERO, 18.0, chassis)
		for axis in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			draw_line(axis.normalized() * 12.0, axis.normalized() * 17.0, danger, 5.0, true)
	draw_arc(Vector2.ZERO, 16.0, -2.9, -0.2, 20, danger, 2.0, true)
	draw_rect(Rect2(-11, -6, 22, 12), core)
	draw_line(Vector2(-7, 0), Vector2(7, 0), danger, 3.0, true)
	draw_circle(Vector2.ZERO, 3.0, Color("F4B5A1"))
	draw_set_transform(Vector2.ZERO, -global_rotation)
	draw_rect(Rect2(-23, -35, 46, 5), core)
	draw_rect(Rect2(-22, -34, 44.0 * health_ratio, 3), danger)
	var width := ThemeDB.fallback_font.get_string_size(enemy_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string(ThemeDB.fallback_font, Vector2(-width * 0.5, 39), enemy_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, danger)
	draw_set_transform(Vector2.ZERO)
