extends CharacterBody2D
## 原型玩家。提供基础移动、跳跃和闪避入口，并绘制几何化维护机器人。

signal health_changed(current: float, maximum: float)
signal player_disabled
signal jumped

const SPEED := 280.0
const JUMP_VELOCITY := -470.0
const EVADE_SPEED := 620.0
const BODY_COLOR := Color("DEE5DF")
const VECTOR_COLOR := Color("65DACE")
const SHELL := Color("A9B7BB")
const FRAME := Color("344650")
const CORE := Color("101922")

var evade_time := 0.0
var health := 100.0
var is_disabled := false
var spawn_position := Vector2.ZERO
var _facing := 1.0
var _walk_phase := 0.0
var _hit_flash := 0.0

func _ready() -> void:
	spawn_position = global_position
	health_changed.emit(health, 100.0)

func _physics_process(delta: float) -> void:
	if is_disabled:
		if Input.is_action_just_pressed("jump"):
			respawn()
		return
	if not is_on_floor():
		velocity += get_gravity() * delta
	var direction := Input.get_axis("move_left", "move_right")
	if direction != 0.0 and evade_time <= 0.0:
		velocity.x = move_toward(velocity.x, direction * SPEED, 1600.0 * delta)
	elif evade_time <= 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 1800.0 * delta)
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		jumped.emit()
	if Input.is_action_just_pressed("evade") and evade_time <= 0.0:
		var evade_direction: float = sign(direction)
		if evade_direction == 0.0:
			evade_direction = sign(velocity.x)
		if evade_direction == 0.0:
			evade_direction = 1.0
		velocity.x = evade_direction * EVADE_SPEED
		evade_time = 0.18
	if evade_time > 0.0:
		evade_time -= delta
	move_and_slide()
	queue_redraw()

# 运动与损伤反馈只驱动绘制，不改变碰撞形状或速度。
func _process(delta: float) -> void:
	if absf(velocity.x) > 5.0:
		_facing = signf(velocity.x)
	if is_on_floor() and not is_disabled:
		_walk_phase += absf(velocity.x) * delta / 24.0
	_hit_flash = maxf(0.0, _hit_flash - delta)
	queue_redraw()

func apply_damage(amount: float) -> void:
	if amount <= 0.0 or is_disabled:
		return
	health = maxf(0.0, health - amount)
	_hit_flash = 0.18
	health_changed.emit(health, 100.0)
	if health <= 0.0:
		is_disabled = true
		velocity = Vector2.ZERO
		player_disabled.emit()
	queue_redraw()

func respawn() -> void:
	evade_time = 0.0
	_walk_phase = 0.0
	_hit_flash = 0.0
	global_position = spawn_position
	velocity = Vector2.ZERO
	health = 100.0
	is_disabled = false
	health_changed.emit(health, 100.0)
	queue_redraw()

func _draw() -> void:
	var tint := VECTOR_COLOR if _hit_flash <= 0.0 else Color("F0B5A8")
	_draw_hull_meter(tint)
	if is_disabled:
		_draw_disabled()
		return
	var gait := sin(_walk_phase) * minf(absf(velocity.x) / SPEED, 1.0) if is_on_floor() else 0.35
	var shell := BODY_COLOR.lerp(Color("F1C1AC"), minf(_hit_flash * 3.0, 0.45))
	draw_circle(Vector2(0, -5), 23.0, Color(tint, 0.06))
	# 支撑关节的摆动仅用于动画；地面接触仍由 CharacterBody2D 负责。
	for side in [-1.0, 1.0]:
		var joint := Vector2(side * 10.0, 8.0)
		var foot := Vector2(side * 12.0 + gait * side * 7.0, 21.0 - absf(gait) * 3.0)
		draw_line(joint, foot, FRAME, 8.0, true)
		draw_line(joint, foot, SHELL, 3.0, true)
		draw_rect(Rect2(foot - Vector2(6, 3), Vector2(12, 6)), shell)
	var hull := PackedVector2Array([Vector2(-14,-20),Vector2(9,-20),Vector2(17,-11),Vector2(17,5),Vector2(8,13),Vector2(-12,13),Vector2(-19,4),Vector2(-19,-9)])
	draw_colored_polygon(hull, shell)
	var outline := hull.duplicate()
	outline.append(hull[0])
	draw_polyline(outline, CORE, 2.0, true)
	draw_rect(Rect2(-13, -14, 25, 11), FRAME)
	draw_line(Vector2(-9, -8), Vector2(7, -8), tint, 3.0, true)
	draw_circle(Vector2(_facing * 10.0, -8), 3.0, tint)
	draw_rect(Rect2(-10, 0, 18, 8), CORE)
	draw_arc(Vector2(-1, 4), 4.0, 0.0, TAU, 16, tint, 2.0, true)
	draw_line(Vector2(-3, -20), Vector2(-7, -30), SHELL, 2.0)
	draw_circle(Vector2(-7, -30), 3.0, tint)
	if evade_time > 0.0:
		for i in range(3):
			var x := -_facing * (23.0 + i * 12.0)
			draw_line(Vector2(x, -12 + i * 8), Vector2(x - _facing * 13, -12 + i * 8), Color(tint, 0.70 - i * 0.15), 2.0, true)

func _draw_hull_meter(tint: Color) -> void:
	draw_rect(Rect2(-25, -45, 50, 5), CORE)
	draw_rect(Rect2(-24, -44, 48.0 * clampf(health / 100.0, 0.0, 1.0), 3), tint)

func _draw_disabled() -> void:
	draw_circle(Vector2.ZERO, 19.0, Color("344650"))
	draw_arc(Vector2.ZERO, 24.0, 0.0, TAU, 32, Color("D97470"), 2.0, true)
	draw_line(Vector2(-9, -8), Vector2(9, 8), Color("D97470"), 3.0)
	draw_line(Vector2(-9, 8), Vector2(9, -8), Color("D97470"), 3.0)
	draw_string(ThemeDB.fallback_font, Vector2(-52, 42), tr("DISABLED / SPACE"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("D97470"))
