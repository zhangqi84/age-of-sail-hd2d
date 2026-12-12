# MOD10 CB4 中文15B84..15DDF；分类无随机，名望在外交扣减前计算。
class_name DiplomacyRules
extends RefCounted

const HOME_FACTORS: Array[int] = [1, 1, 2, 3, 4, -1, -1]
const TARGET_RATIOS: Array[int] = [30, 30, 10, 6, 3, 90, 60]
## 国与国关系的分档（中文15B84..：≤40 按敌对、≥60 按友好）；界面取“敌对／中立／友好”词也读这两个常量（用户 11-16 定）。
const HOSTILE_MAX: int = 40
const FRIENDLY_MIN: int = 60


static func classify(
	permit: bool, relation: int, blockade: bool, target: bool, allied: bool
) -> int:
	if not permit:
		return 0
	var value: int = 1
	if relation <= HOSTILE_MAX:
		value = 2
	if blockade:
		value = 3
	if target:
		value = 4
	if relation >= FRIENDLY_MIN:
		value = 5
	if allied:
		value = 6
	return value


static func fame(previous: int, level: int, result_factor: int, nation_factor: int) -> int:
	var gain: int = 200 + mini(level, 15) * mini(level, 30) * result_factor * nation_factor
	return mini(IntOps.u16(previous + gain), 50000)


static func target_friendship(previous: int, category: int, roll: int) -> int:
	return maxi(0, previous - IntOps.div_trunc((roll + 10) * TARGET_RATIOS[category], 30))


static func home_friendship(previous: int, category: int, roll: int, same_nation: bool) -> int:
	var delta: int = -(roll + 10) if same_nation else (roll + 5) * HOME_FACTORS[category]
	return clampi(previous + delta, 0, 200)
