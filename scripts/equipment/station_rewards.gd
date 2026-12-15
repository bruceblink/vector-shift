extends RefCounted
## 局内奖励抽样：固定种子、分阶段独立随机序列、无放回。仅承诺当前引擎版本可复现。
const Driver = preload("res://scripts/equipment/vector_driver.gd")
const MAX_SEED := 2147483647
const RANDOM_SEED := -1
const INVALID_SEED := -2

# 空输入表示随机；仅接受十位以内的 ASCII 十进制数字，先验证再转换。
static func parse_seed(text: String) -> int:
	if text.is_empty():
		return RANDOM_SEED
	if text.length() > 10:
		return INVALID_SEED
	for i in range(text.length()):
		var digit := text.unicode_at(i)
		if digit < 48 or digit > 57:
			return INVALID_SEED
	var value := text.to_int()
	return value if value <= MAX_SEED else INVALID_SEED

# 契约只减少第二工段初始能量，不改变容量与储备上限。
const CONTRACT_ENERGY_FRACTION := 0.5
const POOL: Array[Driver.Upgrade] = [
	Driver.Upgrade.IMPULSE, Driver.Upgrade.RANGE, Driver.Upgrade.CAPACITY, Driver.Upgrade.EFFICIENCY,
]

static func new_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return int(rng.randi() & MAX_SEED)

# 首次抽三项；第二次从剩余三项抽两项，完成契约才开放第三项。
static func draw(seed_value: int, first: Driver.Upgrade = Driver.Upgrade.NONE, contract_earned: bool = false) -> Array[Driver.Upgrade]:
	var result: Array[Driver.Upgrade] = []
	if seed_value < 0 or seed_value > MAX_SEED or (contract_earned and first == Driver.Upgrade.NONE):
		return result
	if first != Driver.Upgrade.NONE and not Driver.is_upgrade_choice(first):
		return result
	result.assign(POOL)
	var count := 3
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if first != Driver.Upgrade.NONE:
		result.erase(first)
		# 额外候选是同一抽样序列的第三项，不刷新或替换原两项。
		count = 3 if contract_earned else 2
		# 第二阶段使用独立种子；不依赖菜单访问次数、物理帧数或全局 RNG。
		rng.seed = seed_value + 2147483648
	for i in range(result.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var item := result[i]
		result[i] = result[j]
		result[j] = item
	result.resize(count)
	return result

# 构筑名称只描述两项实际强化的组合，不授予额外数值；领取顺序不改变名称。
static func build_name(first: int, second: int) -> String:
	if not Driver.is_upgrade_choice(first) or not Driver.is_upgrade_choice(second) or first == second:
		return ""
	match [mini(first, second), maxi(first, second)]:
		[Driver.Upgrade.IMPULSE, Driver.Upgrade.RANGE]:
			return "Long-range assault"
		[Driver.Upgrade.IMPULSE, Driver.Upgrade.CAPACITY]:
			return "Sustained assault"
		[Driver.Upgrade.IMPULSE, Driver.Upgrade.EFFICIENCY]:
			return "Kinetic economy"
		[Driver.Upgrade.RANGE, Driver.Upgrade.CAPACITY]:
			return "Wide-field endurance"
		[Driver.Upgrade.RANGE, Driver.Upgrade.EFFICIENCY]:
			return "Efficient interception"
		[Driver.Upgrade.CAPACITY, Driver.Upgrade.EFFICIENCY]:
			return "Redirect endurance"
	return ""
