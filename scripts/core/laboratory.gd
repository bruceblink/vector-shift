extends Node2D
## 绘制房间背景与 HUD。实验室使用观察墙，装配站在入树前提供自己的墙面与地面。
const Feedback = preload("res://scripts/ui/motion_feedback.gd")
const RoomSfx = preload("res://scripts/audio/room_sfx.gd")
const SfxLibrary = preload("res://scripts/audio/sfx_library.gd")
const OBSERVATION_WALL = preload("res://assets/laboratory/laboratory-observation-wall.png")
const BACKGROUND := Color("17212B")
const STRUCTURE := Color("576773")
const VECTOR := Color("65DACE")
const PLAYER := Color("DEE5DF")
const DARK := Color("101922")

@onready var status_label: Label = $Interface/Status
var elapsed := 0.0
var route_room := false
var location_name := "MOTION LABORATORY"
var wall_texture: Texture2D = OBSERVATION_WALL
var deck_texture: Texture2D
var ambience := SfxLibrary.Ambience.LABORATORY

func _ready() -> void:
	var feedback_layer := Feedback.new()
	feedback_layer.name = "MotionFeedback"
	add_child(feedback_layer)
	# 纯无头玩法回归无需播放，音效专项会显式接入同一节点。
	if DisplayServer.get_name() != "headless":
		var sound_layer := RoomSfx.new()
		sound_layer.name = "RoomSfx"
		add_child(sound_layer)
	if route_room:
		$Interface/Footer.text = "ROOM RESOURCES RESET ON ADVANCE OR RETRY"
	queue_redraw()

func _process(delta: float) -> void:
	elapsed += delta
	queue_redraw()

func _draw() -> void:
	_draw_architecture()
	_draw_platform()
	_draw_hud_background()

func _draw_architecture() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), BACKGROUND)
	# 墙面位于 HUD 下方和物理地面上方。它只参与绘制。
	draw_texture(wall_texture, Vector2(0, 80))
	draw_rect(Rect2(0, 600, 1280, 120), DARK)
	if deck_texture != null:
		# 上缘位于地面碰撞边界，面板下部使用暗色以衬托物件标签。
		draw_texture_rect(deck_texture, Rect2(0, 600, 1280, 40), false)
		# 操作提示和战斗记录使用同一块半透明底板，避免后方风道干扰文字。
		var instructions := Rect2(36, 92, 800, 160)
		draw_rect(instructions, Color(DARK, 0.72))
		draw_rect(instructions, Color(STRUCTURE, 0.42), false, 1.0)
	else:
		draw_rect(Rect2(0, 600, 1280, 22), Color("344650"))
		draw_line(Vector2(0, 600), Vector2(1280, 600), Color("99A7AC"), 3.0)
		for x in range(0, 1280, 80):
			draw_line(Vector2(x, 615), Vector2(x + 26, 601), Color("17212B"), 3.0)
	if route_room:
		draw_line(Vector2(0, 80), Vector2(1280, 80), STRUCTURE, 3.0)
		draw_line(Vector2(2, 80), Vector2(2, 600), STRUCTURE, 3.0)
		draw_line(Vector2(1278, 80), Vector2(1278, 600), STRUCTURE, 3.0)

func _draw_platform() -> void:
	var platform := get_node_or_null("Platform") as StaticBody2D
	if platform == null:
		return
	var shape := platform.get_node("CollisionShape2D").shape as RectangleShape2D
	var bounds := Rect2(platform.position - shape.size / 2.0, shape.size)
	draw_rect(bounds, Color("344650"))
	draw_line(bounds.position, bounds.position + Vector2(bounds.size.x, 0), Color("A8B6BF"), 2.0)
	for x in range(12, roundi(bounds.size.x), 32):
		draw_line(bounds.position + Vector2(x, 3), bounds.position + Vector2(x - 8, bounds.size.y - 2), Color(VECTOR, 0.28), 2.0)
	draw_line(bounds.position + Vector2(0, bounds.size.y), bounds.end, Color(DARK), 2.0)

func _draw_hud_background() -> void:
	draw_rect(Rect2(0, 0, 1280, 78), DARK)
	draw_line(Vector2(0, 78), Vector2(1280, 78), Color(VECTOR, 0.45), 1.0)
	draw_rect(Rect2(46, 20, 5, 37), VECTOR)
	draw_string(ThemeDB.fallback_font, Vector2(64, 38), tr("VECTOR SHIFT"), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, PLAYER)
	draw_string(ThemeDB.fallback_font, Vector2(65, 59), tr(location_name), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, VECTOR)
	var objective := get_node_or_null("CombatRoom")
	if objective != null:
		var heading := tr("ROOM %02d") % objective.room_number
		if objective.room_total > 0:
			heading += " / %02d" % objective.room_total
		draw_string(ThemeDB.fallback_font, Vector2(1000, 35), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, PLAYER)
		var status := tr("COMPLETE") if objective.room_is_cleared else tr("TRIAL ACTIVE")
		draw_string(ThemeDB.fallback_font, Vector2(1000, 57), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, VECTOR)
		for i in range(objective.room_total if objective.room_total > 0 else 4):
			draw_rect(Rect2(1136 + i * 22, 22, 15, 5), VECTOR if i < objective.room_number else STRUCTURE)
	var pulse := 0.55 + 0.25 * sin(elapsed * 2.0)
	draw_circle(Vector2(1228, 54), 3.0, Color(VECTOR, pulse))
