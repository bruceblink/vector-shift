class_name AssemblyStation
extends Node2D
## 装配站的工段布局和起重设备外观。机关激活与守卫伤害均由现有物理组件结算。
const BAYS = ["RECEIVING / POWER FEED", "DISPATCH / FREIGHT LINE", "GANTRY CONTROL"]
const SWITCH = preload("res://scenes/world/momentum_switch.tscn")
const WARDEN = preload("res://scenes/enemies/gantry_warden.tscn")
const STEEL := Color("3e5059")
const RUST := Color("996748")
const LAMP := Color("e8b775")

# 在入树前放置载荷、接收器和守卫，整房重试时重新生成。
static func configure(room: Node2D, index: int) -> void:
	room.location_name = "ABANDONED ASSEMBLY STATION"
	for unused in ["EnemyProjectile", "EnemyB", "HazardZone", "Platform", "MassB"]:
		room.get_node(unused).free()
	room.get_node("Player").position = Vector2(180, 575)
	var cargo := room.get_node("MassA") as RigidBody2D
	cargo.position = Vector2(415, 575)
	cargo.gravity_scale = 0.0
	cargo.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	cargo.linear_damp = 0.0
	cargo.label_text = "RAIL COUNTERWEIGHT"
	var objective := room.get_node("CombatRoom")
	if index == 0:
		room.get_node("EnemyA").free()
		objective.require_momentum_switch = true
		objective.instruction = "Impulse the counterweight through the momentum switch."
		var receiver := SWITCH.instantiate() as Area2D
		receiver.position = Vector2(815, 552)
		room.add_child(receiver)
	elif index == 1:
		objective.instruction = "Clear the loading rail. Strike the guard with the freight mass."
		var guard := room.get_node("EnemyA")
		guard.position = Vector2(745, 575)
		guard.behavior = guard.Behavior.GROUND_CHARGER
		guard.max_health = 28.0
		guard.enemy_label = "DISPATCH GUARD"
		cargo.label_text = "FREIGHT MASS"
	else:
		# 核心只接收回击的能量球，机房不放置普通货物或守卫。
		room.get_node("EnemyA").free()
		cargo.free()
		objective.instruction = "Return the orbs to the core with Impulse or Redirect. Watch for a second orb at half health."
		room.add_child(WARDEN.instantiate())
	var gantry := AssemblyStation.new()
	room.add_child(gantry)
	room.move_child(gantry, 0)

func _ready() -> void:
	# 收料区通电时切换信号灯；装运区进入时电源已恢复。
	var receiver := get_parent().get_node_or_null("MomentumSwitch")
	if receiver != null:
		receiver.activated.connect(func(_body, _momentum): queue_redraw())

func _draw() -> void:
	var receiver := get_parent().get_node_or_null("MomentumSwitch")
	var online: bool = receiver == null or receiver.is_activated
	var light := Color("65dace") if online else LAMP
	var hook_x := 980 if receiver != null else 585
	# 桁架、吊车和装货轨道仅作背景，玩家可穿过。
	draw_rect(Rect2(44, 297, 1192, 34), Color("263740"))
	for x in range(48, 1190, 56):
		draw_line(Vector2(x, 329), Vector2(x + 28, 299), STEEL, 3)
		draw_line(Vector2(x + 28, 299), Vector2(x + 56, 329), STEEL, 3)
	draw_line(Vector2(44, 332), Vector2(1236, 332), RUST, 4)
	draw_rect(Rect2(hook_x - 35, 326, 70, 22), STEEL)
	for x in [hook_x - 8, hook_x + 8]:
		draw_line(Vector2(x, 348), Vector2(x, 422), STEEL, 2)
	draw_arc(Vector2(hook_x + 6, 423), 14, 0, PI, 12, RUST, 4, true)
	for x in range(58, 1230, 48):
		draw_circle(Vector2(x, 589), 7, STEEL)
	draw_line(Vector2(44, 596), Vector2(1236, 596), RUST, 3)
	draw_circle(Vector2(64, 365), 5, light)
	var legend := "FREIGHT LINE ONLINE" if online else "POWER FEED OFFLINE"
	draw_string(ThemeDB.fallback_font, Vector2(82, 371), tr(legend), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, light)
