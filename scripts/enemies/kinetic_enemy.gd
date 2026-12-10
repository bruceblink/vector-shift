extends RigidBody2D
## 基础物理敌人。根据相对速度接收碰撞伤害，并保留真实刚体运动。

signal damage_taken(amount: float, remaining_health: float)
signal destroyed
signal collision_detected(other: RigidBody2D, relative_speed: float)

@export var max_health := 40.0
@export var impact_threshold := 100.0
@export var impact_scale := 0.12
@export var enemy_label := "DRONE"

var health := 40.0

func _ready() -> void:
	health = max_health
	contact_monitor = true
	max_contacts_reported = 8
	body_entered.connect(_on_body_entered)
	queue_redraw()

func _on_body_entered(body: Node) -> void:
	var other_body := body as RigidBody2D
	var relative_speed := linear_velocity.length()
	if other_body != null:
		relative_speed = linear_velocity.distance_to(other_body.linear_velocity)
	if body.has_method("apply_damage"):
		var player_damage: float = maxf(0.0, (relative_speed - impact_threshold) * 0.08)
		body.apply_damage(player_damage)
	if other_body == null:
		return
	collision_detected.emit(other_body, relative_speed)
	resolve_impact(relative_speed)

func resolve_impact(relative_speed: float) -> void:
	var amount: float = maxf(0.0, (relative_speed - impact_threshold) * impact_scale)
	if amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	damage_taken.emit(amount, health)
	queue_redraw()
	if health <= 0.0:
		destroyed.emit()
		queue_free()

func _draw() -> void:
	var danger := Color("D97470")
	var health_ratio := health / max_health
	draw_circle(Vector2.ZERO, 24.0, Color(danger, 0.12))
	draw_circle(Vector2.ZERO, 18.0, danger)
	draw_line(Vector2(-12, -8), Vector2(12, 8), Color("17212B"), 3.0)
	draw_line(Vector2(12, -8), Vector2(-12, 8), Color("17212B"), 3.0)
	draw_rect(Rect2(-22, -34, 44, 4), Color("17212B"), true)
	draw_rect(Rect2(-22, -34, 44.0 * health_ratio, 4), Color("DEE5DF"), true)
	draw_string(ThemeDB.fallback_font, Vector2(-23, 38), enemy_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, danger)
