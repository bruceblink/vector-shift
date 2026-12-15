extends RefCounted
## 四个原型实验房间共享已验收的物理场景；仅在入树前配置布局与目标。
const ROOM = preload("res://scenes/laboratory/motion_laboratory.tscn")
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const ELASTIC_PUCK = preload("res://scenes/physics/elastic_puck.tscn")
const MOMENTUM_SWITCH = preload("res://scenes/world/momentum_switch.tscn")
const BRAKING_FIELD = preload("res://scenes/world/braking_field.tscn")
const ROOM_NAMES = ["MOTION & REDIRECT", "DYNAMIC COMBAT", "MOMENTUM RELAY", "COMBINED TRIAL"]
const Station = preload("res://scripts/world/assembly_station.gd")

static func create(index: int, driver: Driver, station: bool = false, branch: int = Station.DispatchRoute.FREIGHT, encounter: int = Station.FreightEncounter.STANDARD, layout_seed: int = -1) -> Node2D:
	if not Station.is_valid_dispatch_route(branch) or not Station.is_valid_encounter(encounter):
		return null
	if layout_seed < -1 or layout_seed > Station.FreightLayout.MAX_SEED:
		return null
	if not station and (branch != Station.DispatchRoute.FREIGHT or encounter != Station.FreightEncounter.STANDARD or layout_seed != -1):
		return null
	if layout_seed >= 0 and Station.encounter_for_seed(layout_seed) != encounter:
		return null
	var names := Station.BAYS if station else ROOM_NAMES
	if index < 0 or index >= names.size() or driver == null or not driver.is_valid_loadout():
		return null
	var layout := {}
	if station and index == 1 and branch == Station.DispatchRoute.FREIGHT:
		layout = Station.freight_layout(layout_seed, encounter)
		if layout.is_empty():
			return null
	elif station and index == 1 and branch == Station.DispatchRoute.CALIBRATION:
		layout = Station.FreightLayout.generate(layout_seed, false, true)
		if layout.is_empty():
			return null
	elif station and index == 1 and branch == Station.DispatchRoute.REBOUND:
		layout = Station.ReboundLayout.generate(layout_seed)
		if layout.is_empty():
			return null
	var lab := ROOM.instantiate() as Node2D
	lab.get_node("VectorSystem").driver_config = driver.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Driver
	var objective := lab.get_node("CombatRoom")
	objective.room_number = index + 1
	objective.room_total = names.size()
	objective.room_name = names[index]
	lab.route_room = true
	if station:
		Station.configure(lab, index, branch, encounter, layout)
	else:
		match index:
			0:
				_configure_training(lab)
			1:
				_configure_dynamic(lab)
			2:
				_configure_relay(lab)
			3:
				_configure_combined(lab)
	# 路线的所有刚体启用形状连续碰撞检测，保留旧独立实验室的固定回归布局。
	for child in lab.get_children():
		if child is RigidBody2D:
			child.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	var projectile := lab.get_node_or_null("EnemyProjectile")
	if projectile != null:
		projectile.retire_outside_room = true
	_add_wall(lab, "LeftBoundary", Vector2(-10, 360), Vector2(20, 720))
	_add_wall(lab, "RightBoundary", Vector2(1290, 360), Vector2(20, 720))
	_add_wall(lab, "CeilingBoundary", Vector2(640, 70), Vector2(1280, 20))
	return lab

static func _configure_training(lab: Node2D) -> void:
	var objective := lab.get_node("CombatRoom")
	objective.require_training = true
	for name in ["EnemyA", "EnemyB", "EnemyProjectile", "HazardZone", "Platform", "MassB"]:
		lab.get_node(name).free()
	lab.get_node("Player").position = Vector2(250, 540)
	var body := lab.get_node("MassA") as RigidBody2D
	body.position = Vector2(520, 520)
	body.label_text = "TRAINING MASS"
	_set_free_motion(body)
	# 可选练习位于右侧，不阻断原基础教学路径。
	var puck := ELASTIC_PUCK.instantiate() as RigidBody2D
	puck.position = Vector2(960, 540)
	lab.add_child(puck)
	var field := BRAKING_FIELD.instantiate() as Area2D
	field.position = Vector2(1110, 510)
	lab.add_child(field)

static func _configure_relay(lab: Node2D) -> void:
	var objective := lab.get_node("CombatRoom")
	objective.require_relay = true
	objective.require_momentum_switch = true
	for name in ["EnemyB", "EnemyProjectile", "HazardZone", "Platform"]:
		lab.get_node(name).free()
	lab.get_node("Player").position = Vector2(200, 575)
	var a := lab.get_node("MassA") as RigidBody2D
	var b := lab.get_node("MassB") as RigidBody2D
	var enemy := lab.get_node("EnemyA") as RigidBody2D
	a.position = Vector2(350, 575)
	b.position = Vector2(470, 575)
	enemy.position = Vector2(575, 575)
	enemy.max_health = 14.0
	enemy.enemy_label = "RELAY DRONE"
	a.label_text = "RELAY A"
	b.label_text = "RELAY B"
	for body in [a, b, enemy]:
		_set_free_motion(body)
	var switch := MOMENTUM_SWITCH.instantiate() as Area2D
	switch.position = Vector2(520, 575)
	lab.add_child(switch)

static func _configure_dynamic(lab: Node2D) -> void:
	# 远距离仍可沿用既有物理攻击路线；接近守卫会触发主动冲撞。
	for name in ["EnemyA", "EnemyB"]:
		var enemy := lab.get_node(name)
		enemy.behavior = enemy.Behavior.GROUND_CHARGER
		enemy.enemy_label = "CHARGE GUARD"

static func _configure_combined(lab: Node2D) -> void:
	# 两个不同质量的刚体与危险区；保留原有接触伤害，不引入脚本击杀。
	lab.get_node("Player").position = Vector2(200, 540)
	lab.get_node("Platform").position = Vector2(650, 460)
	lab.get_node("MassA").position = Vector2(510, 530)
	lab.get_node("MassB").position = Vector2(700, 350)
	lab.get_node("EnemyA").position = Vector2(780, 530)
	var elevated := lab.get_node("EnemyB") as RigidBody2D
	elevated.position = Vector2(1060, 450)
	elevated.gravity_scale = 0.0
	elevated.max_health = 24.0
	elevated.enemy_label = "AIR GUARD"
	elevated.behavior = elevated.Behavior.AIR_SHOOTER
	lab.get_node("HazardZone").position = Vector2(1060, 580)
	lab.get_node("EnemyProjectile").position = Vector2(1140, 540)
	lab.get_node("EnemyA").enemy_label = "CHARGE GUARD"
	lab.get_node("EnemyA").behavior = lab.get_node("EnemyA").Behavior.GROUND_CHARGER

static func _set_free_motion(body: RigidBody2D) -> void:
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE

static func _add_wall(lab: Node2D, wall_name: String, point: Vector2, extent: Vector2) -> void:
	var wall := StaticBody2D.new()
	wall.name = wall_name
	wall.position = point
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = extent
	collider.shape = shape
	wall.add_child(collider)
	lab.add_child(wall)
