extends Area2D
## 环境伤害区域。向具有 apply_damage 方法的对象发送受控伤害。

signal hazard_triggered(body: Node, damage: float)

@export var damage := 12.0
@export var cooldown := 0.6

var cooldown_remaining := 0.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	queue_redraw()

func _physics_process(delta: float) -> void:
	cooldown_remaining = maxf(0.0, cooldown_remaining - delta)

func _on_body_entered(body: Node) -> void:
	trigger_damage(body)

func trigger_damage(body: Node) -> void:
	if cooldown_remaining > 0.0 or not body.has_method("apply_damage"):
		return
	body.apply_damage(damage)
	cooldown_remaining = cooldown
	hazard_triggered.emit(body, damage)

func _draw() -> void:
	var danger := Color("D97470")
	draw_rect(Rect2(-60, -10, 120, 20), Color(danger, 0.18), true)
	for x in range(-48, 49, 16):
		draw_line(Vector2(x, 8), Vector2(x + 10, -8), danger, 3.0)
	draw_line(Vector2(-60, -10), Vector2(60, -10), danger, 2.0)
