class_name AssemblyStation
extends Node2D
## 装配站的工段布局和起重设备外观。机关激活与守卫伤害均由现有物理组件结算。
enum DispatchRoute { FREIGHT, RELAY, REBOUND, CALIBRATION, CROSSFEED }
enum FreightEncounter { STANDARD, BRAKE_FIELD, MIXED_PATROL, MIXED_BRAKE }
const BAYS = ["RECEIVING / POWER FEED", "DISPATCH / FREIGHT LINE", "GANTRY CONTROL"]
const RELAY_BAY := "RELAY SERVICE BAY"
const AERIAL_BAY := "AERIAL RELAY"
const AERIAL_WALL = preload("res://assets/assembly_station/station-aerial-wall.png")
const REBOUND_BAY := "ELASTIC RETURN BAY"
const CALIBRATION_BAY := "BRAKE CALIBRATION BAY"
const CROSSFEED_BAY := "CROSSFEED BAY"
const SPLIT_BRAKE_BAY := "DUAL BRAKE BAY"
const ReboundLayout = preload("res://scripts/world/rebound_layout.gd")
const REBOUND_RAIL = preload("res://scenes/world/rebound_rail.tscn")
const ELASTIC_PUCK = preload("res://scenes/physics/elastic_puck.tscn")
const BRAKE_BAY := "DISPATCH / BRAKE FIELD"
const PATROL_BAY := "DISPATCH / MIXED PATROL"
const PATROL_BRAKE_BAY := "DISPATCH / MIXED PATROL + BRAKE"
const FreightLayout = preload("res://scripts/world/freight_layout.gd")
const BRAKING_FIELD = preload("res://scenes/world/braking_field.tscn")
const SWITCH = preload("res://scenes/world/momentum_switch.tscn")
const WARDEN = preload("res://scenes/enemies/gantry_warden.tscn")
const SfxLibrary = preload("res://scripts/audio/sfx_library.gd")
const WALL_TEXTURES = [
	preload("res://assets/assembly_station/station-receiving-wall.png"),
	preload("res://assets/assembly_station/station-wall.png"),
	preload("res://assets/assembly_station/station-gantry-control-wall.png"),
]
const DISPATCH_WALL_TEXTURES = {
	DispatchRoute.RELAY: preload("res://assets/assembly_station/station-relay-wall.png"),
	DispatchRoute.REBOUND: preload("res://assets/assembly_station/station-rebound-wall.png"),
	DispatchRoute.CALIBRATION: preload("res://assets/assembly_station/station-calibration-wall.png"),
	DispatchRoute.CROSSFEED: preload("res://assets/assembly_station/station-crossfeed-wall.png"),
}
const GANTRY_TEXTURE = preload("res://assets/assembly_station/station-gantry.png")
const DECK_TEXTURE = preload("res://assets/assembly_station/station-deck.png")
const TRACK_TEXTURE = preload("res://assets/assembly_station/station-track.png")
const HOIST_TEXTURE = preload("res://assets/assembly_station/station-hoist.png")
const CABINET_TEXTURE = preload("res://assets/assembly_station/station-cabinet.png")
const STEEL := Color("3e5059")
const RUST := Color("996748")
const LAMP := Color("e8b775")
const CARGO_LABEL_FIRST_ROW_Y := 68.0
const ROUTE_STEPS := {
	DispatchRoute.RELAY: ["CONTACT", "SWITCH", "CLEAR"],
	DispatchRoute.REBOUND: ["REBOUND", "SWITCH", "CLEAR"],
	DispatchRoute.CALIBRATION: ["BRAKE", "BOOST", "SWITCH", "CLEAR"],
	DispatchRoute.CROSSFEED: ["HIGH FEED", "GROUND FEED", "CLEAR"],
}

var receiving_bay := false
var dispatch_route := DispatchRoute.FREIGHT
var _route_stage_state := Vector4i.ZERO

static func is_valid_dispatch_route(branch: int) -> bool:
	return DispatchRoute.values().has(branch)

static func is_valid_encounter(encounter: int) -> bool:
	return encounter in [FreightEncounter.STANDARD, FreightEncounter.BRAKE_FIELD, FreightEncounter.MIXED_PATROL, FreightEncounter.MIXED_BRAKE]

# 低两位独立表示制动场与混合巡逻；固定种子 0、1 保留原布局。
static func encounter_for_seed(seed_value: int) -> FreightEncounter:
	return (seed_value & 3) as FreightEncounter if seed_value >= 0 else FreightEncounter.STANDARD

static func has_brake(encounter: int) -> bool:
	return encounter in [FreightEncounter.BRAKE_FIELD, FreightEncounter.MIXED_BRAKE]

static func has_patrol(encounter: int) -> bool:
	return encounter in [FreightEncounter.MIXED_PATROL, FreightEncounter.MIXED_BRAKE]

static func freight_route_label(encounter: int) -> String:
	match encounter:
		FreightEncounter.BRAKE_FIELD: return "Freight line / Braking field"
		FreightEncounter.MIXED_PATROL: return "Freight line / Mixed patrol"
		FreightEncounter.MIXED_BRAKE: return "Freight line / Patrol + brake"
		_: return "Freight line / Direct impact"

static func freight_instruction(encounter: int) -> String:
	match encounter:
		FreightEncounter.BRAKE_FIELD: return "The brake field slows cargo. Restore its speed with another impulse."
		FreightEncounter.MIXED_PATROL: return "Strike the ground guard with cargo. Redirect the air guard's shots."
		FreightEncounter.MIXED_BRAKE: return "Re-accelerate braked cargo, then redirect the air guard's shots."
		_: return "Clear the loading rail. Strike the guard with the freight mass."

# 首项奖励与装运房间使用同一条路线的操作说明。
static func dispatch_instruction(branch: int, encounter: int) -> String:
	match branch:
		DispatchRoute.RELAY: return "Transfer momentum, activate the switch and defeat the guard."
		DispatchRoute.REBOUND: return "Bounce the puck off the rail, activate the return switch and defeat the guard."
		DispatchRoute.CALIBRATION: return "Brake the cargo, impulse it again, pass the switch and defeat the guard."
		DispatchRoute.CROSSFEED: return "Redirect A to the high switch. Send B through the ground switch into the guard."
		_: return freight_instruction(encounter)

# 房间和奖励预览共用同一张墙面，货运线的四种遭遇保留同一座闸门。
static func dispatch_wall_texture(branch: int) -> Texture2D:
	return DISPATCH_WALL_TEXTURES.get(branch, WALL_TEXTURES[1])

# 只为货运线第二工段生成坐标；调用方验证种子与遭遇一致。
static func freight_layout(seed_value: int, encounter: int) -> Dictionary:
	if not is_valid_encounter(encounter):
		return {}
	return FreightLayout.generate(seed_value, has_patrol(encounter), has_brake(encounter))

# 在入树前放置载荷、接收器和守卫，整房重试时重新生成同一分支。
static func configure(room: Node2D, index: int, branch: int, encounter: int, layout: Dictionary) -> void:
	room.location_name = "ABANDONED ASSEMBLY STATION"
	room.wall_texture = dispatch_wall_texture(branch) if index == 1 else WALL_TEXTURES[index]
	room.deck_texture = DECK_TEXTURE
	room.ambience = SfxLibrary.Ambience.STATION
	var use_relay := index == 1 and branch == DispatchRoute.RELAY
	var use_crossfeed := index == 1 and branch == DispatchRoute.CROSSFEED
	var use_patrol := index == 1 and branch == DispatchRoute.FREIGHT and has_patrol(encounter)
	for unused in ["EnemyProjectile", "HazardZone", "Platform"]:
		room.get_node(unused).free()
	if not use_patrol:
		room.get_node("EnemyB").free()
	if not use_relay and not use_crossfeed:
		room.get_node("MassB").free()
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
	elif use_relay:
		_configure_relay_bay(room)
	elif index == 1 and branch == DispatchRoute.REBOUND:
		_configure_rebound_bay(room, layout)
	elif index == 1 and branch == DispatchRoute.CALIBRATION:
		_configure_calibration_bay(room, layout)
	elif use_crossfeed:
		_configure_crossfeed_bay(room)
	elif index == 1:
		objective.instruction = dispatch_instruction(branch, encounter)
		# 只应用经过生成门禁的坐标；布局快照用于复验，不参与战斗结算。
		room.set_meta("freight_layout", layout.duplicate())
		cargo.position = Vector2(layout.cargo_x, FreightLayout.GROUND_Y)
		var guard := room.get_node("EnemyA")
		guard.position = Vector2(layout.guard_x, FreightLayout.GROUND_Y)
		guard.behavior = guard.Behavior.GROUND_CHARGER
		guard.max_health = 28.0
		guard.enemy_label = "DISPATCH GUARD"
		cargo.label_text = "FREIGHT MASS"
		if use_patrol:
			# 新布局保留地面刚体进攻路径，悬空守卫使用已有预警、发射和碰撞机制。
			_place_air_guard(room.get_node("EnemyB"), Vector2(layout.air_x, layout.air_y))
			objective.room_name = PATROL_BAY
		if has_brake(encounter):
			# 真实减速场作用于货物；不改变守卫伤害结算、能量或通关规则。
			objective.room_name = PATROL_BRAKE_BAY if use_patrol else BRAKE_BAY
			var field := BRAKING_FIELD.instantiate() as Area2D
			field.position = Vector2(layout.brake_x, 525)
			field.brake_ratio = 0.55
			room.add_child(field)
	else:
		# 核心只接收回击的能量球，机房不放置普通货物或守卫。
		room.get_node("EnemyA").free()
		cargo.free()
		objective.instruction = "Return the orbs. At half health, jump over or redirect floor pulses."
		room.add_child(WARDEN.instantiate())
	var gantry := AssemblyStation.new()
	gantry.receiving_bay = index == 0
	if index == 1:
		gantry.dispatch_route = branch as DispatchRoute
	room.add_child(gantry)
	room.move_child(gantry, 0)

# 检修中继区要求真实刚体接触、足够线动量和实际清场；不直接修改目标进度。
static func _configure_relay_bay(room: Node2D) -> void:
	var objective := room.get_node("CombatRoom")
	objective.room_name = RELAY_BAY
	objective.require_relay = true
	objective.require_momentum_switch = true
	room.get_node("Player").position = Vector2(245, 575)
	var a := room.get_node("MassA") as RigidBody2D
	var b := room.get_node("MassB") as RigidBody2D
	var guard := room.get_node("EnemyA") as RigidBody2D
	a.position = Vector2(395, 575)
	b.position = Vector2(515, 575)
	guard.position = Vector2(620, 575)
	a.label_text = "RELAY A"
	b.label_text = "RELAY B"
	# 两行标签避开开关端盖和阈值文字，配重接触时也可分别辨认。
	a.label_baseline_y = CARGO_LABEL_FIRST_ROW_Y
	b.label_baseline_y = 81.0
	guard.enemy_label = "SERVICE GUARD"
	guard.max_health = 14.0
	for body in [a, b, guard]:
		body.gravity_scale = 0.0
		body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
		body.linear_damp = 0.0
	var receiver := SWITCH.instantiate() as Area2D
	receiver.position = Vector2(565, 575)
	room.add_child(receiver)

# 计时挑战的中继轨道比检修区更长。守卫开场即可瞄准，玩家可先处理任一侧。
static func configure_aerial_relay(room: Node2D) -> void:
	room.wall_texture = AERIAL_WALL
	var objective := room.get_node("CombatRoom")
	objective.room_name = AERIAL_BAY
	objective.instruction = "Strike A into B to power the switch. Return a shot to defeat the air guard."
	room.get_node("Player").position.x = 405
	room.get_node("MassA").position.x = 565
	room.get_node("MassB").position.x = 715
	# 开关读数下方留两行，配重经过开关时避开底部计时和重试按钮。
	room.get_node("MassA").label_baseline_y = 46.0
	room.get_node("MassB").label_baseline_y = 59.0
	var receiver := room.get_node("MomentumSwitch")
	receiver.position = Vector2(920, 552)
	receiver.assigned_cargo = room.get_node("MassB")
	receiver.require_relay = true
	receiver.switch_label = "RELAY SWITCH B"
	_place_air_guard(room.get_node("EnemyA"), Vector2(835, 396))

static func _place_air_guard(guard: RigidBody2D, point: Vector2) -> void:
	guard.position = point
	guard.gravity_scale = 0.0
	guard.max_health = 24.0
	guard.behavior = guard.Behavior.AIR_SHOOTER
	guard.enemy_label = "AIR GUARD"

# 回流舱利用已有弹性刚体和真实静态碰撞，开关须等待同一刚体反弹后通过。
static func _configure_rebound_bay(room: Node2D, layout: Dictionary) -> void:
	var objective := room.get_node("CombatRoom")
	objective.room_name = REBOUND_BAY
	objective.require_momentum_switch = true
	objective.instruction = dispatch_instruction(DispatchRoute.REBOUND, FreightEncounter.STANDARD)
	room.set_meta("rebound_layout", layout.duplicate())
	room.get_node("Player").position = Vector2(ReboundLayout.PLAYER_X, ReboundLayout.GROUND_Y)
	room.get_node("MassA").free()
	var puck := ELASTIC_PUCK.instantiate() as RigidBody2D
	puck.position = Vector2(layout.puck_x, ReboundLayout.GROUND_Y)
	# 圆盘经过回流开关时，质量标签显示在动量读数下方。
	puck.label_baseline_y = CARGO_LABEL_FIRST_ROW_Y
	room.add_child(puck)
	var rail := REBOUND_RAIL.instantiate() as StaticBody2D
	rail.position = Vector2(layout.rail_x, 542)
	room.add_child(rail)
	var guard := room.get_node("EnemyA") as RigidBody2D
	guard.position = Vector2(layout.guard_x, ReboundLayout.GROUND_Y)
	guard.gravity_scale = 0.0
	guard.max_health = 24.0
	guard.enemy_label = "RETURN GUARD"
	var receiver := SWITCH.instantiate() as Area2D
	receiver.position = Vector2(layout.switch_x, 552)
	receiver.require_rebound = true
	room.add_child(receiver)

# 制动校准舱复用已验证的制动布局；通过开关确认实际减速后的主动再加速。
static func _configure_calibration_bay(room: Node2D, layout: Dictionary) -> void:
	var objective := room.get_node("CombatRoom")
	objective.room_name = CALIBRATION_BAY
	objective.require_momentum_switch = true
	objective.instruction = dispatch_instruction(DispatchRoute.CALIBRATION, FreightEncounter.STANDARD)
	room.set_meta("calibration_layout", layout.duplicate())
	var cargo := room.get_node("MassA") as RigidBody2D
	cargo.position = Vector2(layout.cargo_x, FreightLayout.GROUND_Y)
	cargo.label_text = "CALIBRATION MASS"
	# 货物经过校准开关或靠近守卫时，质量标签使用独立一行。
	cargo.label_baseline_y = CARGO_LABEL_FIRST_ROW_Y
	var guard := room.get_node("EnemyA") as RigidBody2D
	guard.position = Vector2(layout.guard_x, FreightLayout.GROUND_Y)
	guard.gravity_scale = 0.0
	guard.max_health = 24.0
	guard.enemy_label = "CALIBRATION GUARD"
	var field := BRAKING_FIELD.instantiate() as Area2D
	field.position = Vector2(layout.brake_x, 525)
	field.brake_ratio = 0.55
	room.add_child(field)
	var receiver := SWITCH.instantiate() as Area2D
	receiver.position = Vector2(layout.cargo_x + 220, 552)
	receiver.required_momentum = 350.0
	receiver.assigned_cargo = cargo
	receiver.require_brake_recovery = true
	room.add_child(receiver)

# A 路开关高于地面行程，B 路经过地面开关后仍有空间撞击守卫。
static func _configure_crossfeed_bay(room: Node2D) -> void:
	var objective := room.get_node("CombatRoom")
	objective.room_name = CROSSFEED_BAY
	objective.instruction = dispatch_instruction(DispatchRoute.CROSSFEED, FreightEncounter.STANDARD)
	objective.require_momentum_switch = true
	objective.momentum_switch_paths.append(^"../GroundMomentumSwitch")
	room.get_node("Player").position = Vector2(520, 575)
	var high_cargo := room.get_node("MassA") as RigidBody2D
	high_cargo.position = Vector2(392, 575)
	high_cargo.label_text = "FEED A CARGO"
	var ground_cargo := room.get_node("MassB") as RigidBody2D
	ground_cargo.position = Vector2(650, 575)
	ground_cargo.mass = 1.0
	ground_cargo.gravity_scale = 0.0
	ground_cargo.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	ground_cargo.linear_damp = 0.0
	ground_cargo.label_text = "FEED B CARGO"
	var guard := room.get_node("EnemyA") as RigidBody2D
	guard.position = Vector2(945, 575)
	guard.gravity_scale = 0.0
	guard.max_health = 20.0
	guard.enemy_label = "CROSSFEED GUARD"
	var high_switch := SWITCH.instantiate() as Area2D
	high_switch.position = Vector2(256, 446)
	high_switch.assigned_cargo = high_cargo
	high_switch.switch_label = "HIGH SWITCH A"
	room.add_child(high_switch)
	var ground_switch := SWITCH.instantiate() as Area2D
	ground_switch.name = "GroundMomentumSwitch"
	ground_switch.position = Vector2(795, 552)
	ground_switch.assigned_cargo = ground_cargo
	ground_switch.switch_label = "GROUND SWITCH B"
	room.add_child(ground_switch)

# 冲刺末舱沿用双路接线。延长 B 路，在配重和开关之间留出制动后的再冲击距离。
static func configure_sprint_finale(room: Node2D) -> void:
	var objective := room.get_node("CombatRoom")
	objective.room_name = SPLIT_BRAKE_BAY
	objective.instruction = "Redirect A high. Boost B after braking to hit the switch and guard."
	var field := BRAKING_FIELD.instantiate() as Area2D
	field.position = Vector2(760, 525)
	field.brake_ratio = 0.55
	room.add_child(field)
	var receiver := room.get_node("GroundMomentumSwitch")
	receiver.position.x = 885
	receiver.required_momentum = 350.0
	receiver.require_brake_recovery = true
	room.get_node("EnemyA").position.x = 1040

func _ready() -> void:
	# 收料区通电时切换信号灯；装运区进入时电源已恢复。
	var receiver := get_parent().get_node_or_null("MomentumSwitch")
	if receiver != null:
		receiver.activated.connect(func(_body, _momentum): queue_redraw())
	_update_route_stages()

func _process(_delta: float) -> void:
	_update_route_stages()

# 只读取机关已经确认的物理状态。校准货物再次减速时，冲击资格可以撤回。
func _update_route_stages() -> void:
	if dispatch_route == DispatchRoute.FREIGHT:
		return
	var room := get_parent()
	var objective := room.get_node("CombatRoom")
	var receiver := room.get_node("MomentumSwitch")
	var switch_done := int(receiver.is_activated)
	var room_done := int(objective.room_is_cleared)
	var stage_state := Vector4i.ZERO
	match dispatch_route:
		DispatchRoute.RELAY:
			stage_state = Vector4i(int(objective.relayed), switch_done, room_done, 0)
			if receiver.require_relay:
				stage_state.z = int(objective.active_enemy_count == 0)
		DispatchRoute.REBOUND:
			var rail := room.get_node("ReboundRail")
			stage_state = Vector4i(int(rail.has_rebounded(room.get_node_or_null("ElasticPuck"))), switch_done, room_done, 0)
		DispatchRoute.CALIBRATION:
			stage_state = Vector4i(int(receiver.brake_observed), int(receiver.recovery_observed), switch_done, room_done)
		DispatchRoute.CROSSFEED:
			var ground := room.get_node("GroundMomentumSwitch")
			if ground.require_brake_recovery:
				stage_state = Vector4i(switch_done, int(ground.recovery_observed), int(ground.is_activated), room_done)
			else:
				stage_state = Vector4i(switch_done, int(ground.is_activated), room_done, 0)
	if stage_state != _route_stage_state:
		_route_stage_state = stage_state
		queue_redraw()

func _draw() -> void:
	var receiver := get_parent().get_node_or_null("MomentumSwitch")
	var online: bool = receiver == null or get_parent().get_node("CombatRoom").switch_activated
	var light := Color("65dace") if online else LAMP
	# 无配电柜的工段将吊钩放在右侧，避开减速场标签和首领的核心。
	var hook_x := 980 if receiver != null else 1115
	# 固定桁架用纹理绘制，吊车与机关状态仍由房间生成。
	draw_texture(GANTRY_TEXTURE, Vector2(44, 290))
	draw_texture_rect(HOIST_TEXTURE, Rect2(hook_x - 38, 326, 76, 116), false)
	draw_texture_rect(TRACK_TEXTURE, Rect2(44, 580, 1192, 20), false)
	draw_circle(Vector2(64, 365), 5, light)
	if receiver != null:
		# 配电柜只显示在有供电开关的房间，避免暗示其他房间存在该机关。
		draw_line(Vector2(1097, 332), Vector2(1097, 383), STEEL, 5.0)
		draw_line(Vector2(1103, 332), Vector2(1103, 383), RUST, 2.0)
		draw_texture_rect(CABINET_TEXTURE, Rect2(1068, 382, 78, 126), false)
		draw_circle(Vector2(1089, 408), 4.0, light)
		draw_circle(Vector2(1124, 408), 4.0, Color("65dace") if online else RUST)
		draw_circle(Vector2(1089, 489), 3.0, LAMP)
		draw_circle(Vector2(1107, 489), 3.0, light)
	if receiving_bay and online:
		# 和收料区墙面上的馈电设备对齐，灯只在实际通电后点亮。
		draw_rect(Rect2(637, 448, 28, 4), Color(light, 0.72))
	if dispatch_route == DispatchRoute.FREIGHT:
		var legend := "FREIGHT LINE ONLINE" if online else "POWER FEED OFFLINE"
		draw_string(ThemeDB.fallback_font, Vector2(82, 371), tr(legend), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, light)
	else:
		var steps: Array = ROUTE_STEPS[dispatch_route]
		if dispatch_route == DispatchRoute.RELAY and receiver.require_relay:
			steps = ["CONTACT", "SWITCH", "AIR GUARD"]
			_draw_aerial_power(online)
		if dispatch_route == DispatchRoute.CROSSFEED:
			var ground := get_parent().get_node("GroundMomentumSwitch")
			if ground.require_brake_recovery:
				steps = ["FEED A", "BOOST B", "FEED B", "CLEAR"]
			_draw_feed_coil(Vector2(548, 320), receiver.is_activated)
			_draw_feed_coil(Vector2(610, 317), ground.is_activated)
		_draw_route_progress(steps)
		if dispatch_route == DispatchRoute.RELAY:
			var legend := "RELAY INTERLOCK ONLINE" if online else "RELAY INTERLOCK OFFLINE"
			draw_string_outline(ThemeDB.fallback_font, Vector2(82, 371), tr(legend), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color("101922"))
			draw_string(ThemeDB.fallback_font, Vector2(82, 371), tr(legend), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, light)

# 开关供电后，地轨灯和配电柜同步变色。灯带位于战斗层后方，给瞄准线和质量标签留出空间。
func _draw_aerial_power(powered: bool) -> void:
	var tint := Color("67E3D4") if powered else LAMP
	for x in range(256, 1060, 96):
		var port := Vector2(x, 588)
		var extent := Vector2(17 if powered else 4, 0)
		# 沿灯管扩散，外层更暗，避免光圈压住配重轮缘。
		draw_set_transform(port, 0.0, Vector2(1.8, 1.0))
		for radius in range(22, 0, -2):
			var alpha := (24 - radius) * (0.0015 if powered else 0.0006)
			draw_circle(Vector2.ZERO, radius, Color(tint, alpha))
		draw_set_transform(Vector2.ZERO)
		draw_line(port - Vector2(20, 0), port + Vector2(20, 0), Color("0D202B"), 7)
		draw_line(port - extent, port + extent, tint, 2.5, true)
	if powered:
		for y in [435, 447, 459]:
			draw_line(Vector2(1085, y), Vector2(1127, y), Color(tint, 0.15), 10)
			draw_line(Vector2(1087, y), Vector2(1125, y), tint, 2)

# 与双路墙面两组铜线圈对齐。每路独立从暖色待机灯切换为青色通电灯。
func _draw_feed_coil(origin: Vector2, powered: bool) -> void:
	var color := Color("65DACE") if powered else LAMP
	var lamp := origin + Vector2(0, 124)
	for radius in [36, 24, 14, 8]:
		draw_circle(lamp, radius, Color(color, 0.035))
	draw_line(lamp - Vector2(13, 0), lamp + Vector2(13, 0), Color("0E1A22"), 7)
	draw_line(lamp - Vector2(10, 0), lamp + Vector2(10, 0), color, 3)
	if powered:
		for row in range(1, 8):
			var line := origin + Vector2(0, 14 + 13 * row)
			draw_line(line - Vector2(23, 0), line + Vector2(23, 0), Color(color, 0.16), 12)
			draw_line(line - Vector2(23, 0), line + Vector2(23, 0), Color(color, 0.75), 4)

# 阶段图放在参数面板下、桁架上方，为机关和动量文字留出空间。
func _draw_route_progress(labels: Array) -> void:
	var panel := Rect2(876, 220, 366, 62)
	draw_rect(panel, Color("16212a"))
	draw_rect(panel, STEEL, false, 1.0)
	draw_texture_rect_region(TRACK_TEXTURE, Rect2(876, 277, 366, 5), Rect2(0, 0, 366, 5))
	var step_width := panel.size.x / float(labels.size())
	for index in range(labels.size()):
		var center := panel.position + Vector2((float(index) + 0.5) * step_width, 20.0)
		var complete := _route_stage_state[index] == 1
		var stage_color := Color("65dace") if complete else Color("a9b7bb")
		if index > 0:
			var connector_color := Color("65dace") if _route_stage_state[index - 1] == 1 else STEEL
			draw_line(center - Vector2(step_width - 10, 0), center - Vector2(10, 0), connector_color, 2)
		draw_circle(center, 10, Color("26343a"))
		draw_arc(center, 10, 0, TAU, 20, stage_color, 2, true)
		if complete:
			draw_polyline(PackedVector2Array([center + Vector2(-5, 0), center + Vector2(-1, 4), center + Vector2(6, -4)]), stage_color, 2, true)
		var label_origin := center + Vector2(-step_width * 0.5, 30.0)
		draw_string(ThemeDB.fallback_font, label_origin, tr(labels[index]), HORIZONTAL_ALIGNMENT_CENTER, step_width, 13, stage_color)
