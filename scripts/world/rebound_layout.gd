extends RefCounted
## 回流舱独立布局；保持出发点、反弹板、回流开关和守卫的水平物理路径。
const MAX_SEED := 2147483647
const PLAYER_X := 155
const GROUND_Y := 575

static func generate(seed_value: int) -> Dictionary:
	if seed_value < -1 or seed_value > MAX_SEED:
		return {}
	var puck_x := 405
	var rail_gap := 220
	var switch_gap := 80
	if seed_value >= 4:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value + 6442450944
		puck_x = 395 + rng.randi_range(0, 4) * 5
		rail_gap = 210 + rng.randi_range(0, 4) * 5
		switch_gap = 75 + rng.randi_range(0, 2) * 5
	var layout := {"puck_x": puck_x, "rail_x": puck_x + rail_gap,
		"switch_x": puck_x - switch_gap, "guard_x": puck_x - switch_gap - 90}
	return layout if is_valid(layout) else {}

# 留出初始操控范围、感应区间距及守卫和玩家间距；不声称穷举通关。
static func is_valid(layout: Dictionary) -> bool:
	if layout.size() != 4:
		return false
	for key in ["puck_x", "rail_x", "switch_x", "guard_x"]:
		if not layout.has(key) or not layout[key] is int:
			return false
	var puck: int = layout.puck_x
	var rail: int = layout.rail_x
	var receiver: int = layout.switch_x
	var guard: int = layout.guard_x
	return puck >= 395 and puck <= 415 and puck - PLAYER_X <= 336 \
		and rail - puck >= 210 and rail - puck <= 230 \
		and puck - receiver >= 75 and puck - receiver <= 85 \
		and receiver - guard == 90 and guard - PLAYER_X >= 55
