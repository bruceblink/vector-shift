extends RefCounted
## 货运线的有界布局生成。只产生坐标，不创建节点、不改变装备、敌人或物理规则。
const MAX_SEED := 2147483647
const PLAYER_X := 180
const GROUND_Y := 575
# 按现有 36 套装配的最小控制距离及场景碰撞形状保留操作余量。
const MIN_CONTROL_RANGE := 336
const CARGO_RADIUS := 16
const BRAKE_HALF_WIDTH := 45
const APPROACH_X := 430
const AIR_FIRE_RANGE := 520

static func generate(seed_value: int, patrol: bool, brake: bool) -> Dictionary:
	if seed_value < -1 or seed_value > MAX_SEED:
		return {}
	# -1 供旧隔离夹具使用，0–3 保留四种已验收布局。
	var cargo_x := 395 if patrol else 415
	var guard_x := 705 if patrol else 745
	var brake_x := (505 if patrol else 525) if brake else 0
	var air_x := 820 if patrol else 0
	var air_y := 410 if patrol else 0
	if seed_value >= 4:
		# 独立局部随机序列，不依赖奖励抽取、物理帧数或重试次数。
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value + 4294967296
		cargo_x = 385 + rng.randi_range(0, 8) * 5
		guard_x = cargo_x + 300 + rng.randi_range(0, 6) * 5
		brake_x = cargo_x + 105 + rng.randi_range(0, 2) * 5 if brake else 0
		air_x = guard_x + 105 + rng.randi_range(0, 4) * 5 if patrol else 0
		air_y = 400 + rng.randi_range(0, 4) * 5 if patrol else 0
	var layout := {"cargo_x": cargo_x, "guard_x": guard_x, "brake_x": brake_x,
		"air_x": air_x, "air_y": air_y}
	return layout if is_valid(layout, patrol, brake) else {}

# 这些几何约束是生成门禁，不是所有种子在真实输入下通关的数学证明。
static func is_valid(layout: Dictionary, patrol: bool, brake: bool) -> bool:
	if layout.size() != 5:
		return false
	for key in ["cargo_x", "guard_x", "brake_x", "air_x", "air_y"]:
		if not layout.has(key) or not layout[key] is int:
			return false
	var cargo: int = layout.cargo_x
	var guard: int = layout.guard_x
	var field: int = layout.brake_x
	var air: int = layout.air_x
	var height: int = layout.air_y
	if cargo < 385 or cargo > 425 or cargo - PLAYER_X > MIN_CONTROL_RANGE:
		return false
	if guard - cargo < 300 or guard - cargo > 330:
		return false
	if brake:
		# 货物初始不与场重叠；首次进入后仍留有 20 px 输入时序余量。
		if field - cargo < 105 or field - cargo > 115 or field + BRAKE_HALF_WIDTH >= guard - 18:
			return false
		if field - BRAKE_HALF_WIDTH - CARGO_RADIUS + 20 - PLAYER_X > MIN_CONTROL_RANGE:
			return false
	elif field != 0:
		return false
	if patrol:
		# 保留地面通道，并允许玩家靠近到已有远程射击范围。
		if air - guard < 105 or air - guard > 125 or height < 400 or height > 420:
			return false
		if Vector2(air - APPROACH_X, height - GROUND_Y).length() > AIR_FIRE_RANGE:
			return false
	elif air != 0 or height != 0:
		return false
	return true
