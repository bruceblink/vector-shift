extends RefCounted
## 局内奖励抽样：固定种子、分阶段独立随机序列、无放回。仅承诺当前引擎版本可复现。
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const MAX_SEED := 2147483647
const POOL: Array[Driver.Upgrade] = [
	Driver.Upgrade.IMPULSE, Driver.Upgrade.RANGE, Driver.Upgrade.CAPACITY, Driver.Upgrade.EFFICIENCY,
]

static func new_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return int(rng.randi() & MAX_SEED)

# 首次抽三项；第二次排除已领取项，从剩余三项抽两项。拒绝无效种子或已选项。
static func draw(seed_value: int, first: Driver.Upgrade = Driver.Upgrade.NONE) -> Array[Driver.Upgrade]:
	var result: Array[Driver.Upgrade] = []
	if seed_value < 0 or seed_value > MAX_SEED:
		return result
	if first != Driver.Upgrade.NONE and not Driver.is_upgrade_choice(first):
		return result
	result.assign(POOL)
	var count := 3
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if first != Driver.Upgrade.NONE:
		result.erase(first)
		count = 2
		# 第二阶段使用独立种子；不依赖菜单访问次数、物理帧数或全局 RNG。
		rng.seed = seed_value + 2147483648
	for i in range(result.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var item := result[i]
		result[i] = result[j]
		result[j] = item
	result.resize(count)
	return result
