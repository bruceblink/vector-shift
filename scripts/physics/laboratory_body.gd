extends RigidBody2D
## 实验物体。它保留真实刚体运动，作为后续冲击和折轨系统的观察对象。

const WHEEL_TEXTURE := preload("res://assets/assembly_station/kinetic-wheel.png")

@export var body_tint := Color("D6AD77")
@export var label_text := "MASS"
@export var elastic_shell := false

# 标签相对刚体中心的竖直基线，随刚体移动并保持水平。
var label_baseline_y := 36.0

func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 4
	queue_redraw()

# 刚体旋转后刷新绘制，确保标签和生命条保持水平。
func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	# 可操控刚体用分层机械外壳表现质量；保持原有圆形碰撞体。
	draw_circle(Vector2.ZERO, 22.0, Color(body_tint, 0.08))
	draw_texture_rect(WHEEL_TEXTURE, Rect2(-16, -16, 32, 32), false)
	draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 36, body_tint, 1.5, true)
	var spokes := 6 if mass >= 2.0 else 4
	for i in range(spokes):
		var axis := Vector2.RIGHT.rotated(TAU * float(i) / float(spokes))
		draw_line(axis * 8.0, axis * 12.0, body_tint, 3.0, true)
	draw_arc(Vector2.ZERO, 6.0, 0.0, TAU, 24, body_tint, 1.0, true)
	draw_circle(Vector2.ZERO, 3.0, body_tint)
	if elastic_shell:
		# 弹性轮缘与标准/重载刚体使用不同轮廓。
		draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 36, body_tint, 1.5, true)
		for i in range(4):
			var axis := Vector2.RIGHT.rotated(PI * float(i) / 2.0)
			draw_line(axis * 16.0, axis * 22.0, body_tint, 2.0, true)
	# 高处飞出的配重经过提示面板时，暂时收起质量标签。贴墙时让读数留在视口内。
	if global_position.y + label_baseline_y < 282.0:
		return
	draw_set_transform(Vector2.ZERO, -global_rotation)
	var label := "%s  /  M %.1f" % [tr(label_text), mass]
	var width := ThemeDB.fallback_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var left := clampf(global_position.x - width * 0.5, 6.0, get_viewport_rect().size.x - width - 6.0)
	draw_string(ThemeDB.fallback_font, Vector2(left - global_position.x, label_baseline_y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, body_tint)
	draw_set_transform(Vector2.ZERO)
