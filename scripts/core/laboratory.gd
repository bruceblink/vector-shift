extends Node2D
## Motion Laboratory 的原型入口。负责背景绘制、提示信息和基础场景状态。

const BACKGROUND := Color("17212B")
const STRUCTURE := Color("576773")
const VECTOR := Color("65DACE")
const PLAYER := Color("DEE5DF")

@onready var status_label: Label = $Interface/Status
var elapsed := 0.0

func _ready() -> void:
	queue_redraw()
	status_label.text = "MOTION LABORATORY  /  P0\nA / D 移动    Space 跳跃    Shift 闪避\n左键 冲击    右键锁定并移动鼠标    松开右键折轨"

func _process(delta: float) -> void:
	elapsed += delta
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(1280, 720)), BACKGROUND)
	for x in range(0, 1281, 64):
		draw_line(Vector2(x, 96), Vector2(x, 660), Color(STRUCTURE, 0.12), 1.0)
	for y in range(96, 661, 64):
		draw_line(Vector2(0, y), Vector2(1280, y), Color(STRUCTURE, 0.12), 1.0)
	draw_rect(Rect2(0, 600, 1280, 120), Color(STRUCTURE, 0.28))
	draw_line(Vector2(0, 600), Vector2(1280, 600), STRUCTURE, 4.0)
	draw_line(Vector2(72, 184), Vector2(1208, 184), Color(STRUCTURE, 0.7), 2.0)
	for x in range(120, 1201, 160):
		draw_circle(Vector2(x, 184), 5.0, VECTOR)
		if x < 1200:
			draw_line(Vector2(x + 8, 184), Vector2(x + 152, 184), Color(VECTOR, 0.35), 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(72, 142), "VECTOR SHIFT", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, PLAYER)
	draw_string(ThemeDB.fallback_font, Vector2(72, 168), "REWRITE MOTION. TURN THE WORLD INTO YOUR WEAPON.", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(VECTOR, 0.85))
	var pulse := 1.0 + sin(elapsed * 3.0) * 0.08
	draw_circle(Vector2(1040, 470), 42.0 * pulse, Color(VECTOR, 0.08))
	draw_arc(Vector2(1040, 470), 42.0 * pulse, -1.0, 1.8, 24, VECTOR, 3.0)
