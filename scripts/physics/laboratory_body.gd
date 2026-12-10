extends RigidBody2D
## 实验物体。它保留真实刚体运动，作为后续冲击和折轨系统的观察对象。

signal collision_detected(other: RigidBody2D, relative_speed: float)

@export var body_tint := Color("D6AD77")
@export var label_text := "MASS"

func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	queue_redraw()

func _on_body_entered(body: Node) -> void:
	var other_body := body as RigidBody2D
	if other_body == null:
		return
	var relative_speed := linear_velocity.distance_to(other_body.linear_velocity)
	collision_detected.emit(other_body, relative_speed)

func _draw() -> void:
	draw_circle(Vector2.ZERO, 22.0, Color(body_tint, 0.16))
	draw_circle(Vector2.ZERO, 16.0, body_tint)
	draw_arc(Vector2.ZERO, 21.0, 0.0, TAU, 24, Color("17212B"), 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(-18, 35), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, body_tint)
