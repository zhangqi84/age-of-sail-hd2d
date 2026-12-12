# #326 C：中文16221/181EA/1819C海上主动开战的时刻门、候选与同胞判定，见sea-player-attack.md。
# 纯函数：不抽随机、不推进时间、不写状态。
class_name SeaAttackRules
extends RefCounted

## 15FF2：以半径2调用1819C；横距与纵距分别比较，不是曼哈顿距离。
const RADIUS: int = 2
## 16228..16234：时刻<0Fh或>=3Ch印781“夜间无法开战”。
const FIRST_TICK: int = 0x0f
const END_TICK: int = 0x3c
## 16262..16269：主角国籍为6（海盗）时不问同胞。
const PIRATE_NATION: int = 6
## 16244..16260：目标船长所属舰队序号除以10得国籍分组。
const NATION_GROUP: int = 10


static func daytime(calendar: Calendar) -> bool:
	return calendar.tick >= FIRST_TICK and calendar.tick < END_TICK


## 1819C：以主角舰队+0/+2为准，|dx|<=r且|dy|<=r；原版不按东西接缝绕回。
static func in_range(hero: Fleet, other: Fleet) -> bool:
	return (
		absi(other.world_x - hero.world_x) <= RADIUS
		and absi(other.world_y - hero.world_y) <= RADIUS
	)


## 181EA：按舰队序遍历全部舰队；活动位置位、10h未置、船长不是主角且在范围内。
## 船长须存在（Windows版43CCF0的“有效船长”；中文版活动舰队必有船长，现代按模型不变式防御）。
static func candidates(state: GameState) -> Array[Fleet]:
	var result: Array[Fleet] = []
	var hero: Fleet = state.player_fleet()
	if hero == null:
		return result
	for fleet: Fleet in NpcRules.ordered(state):
		if (
			fleet.status_condition_0
			and not fleet.status_condition_4
			and fleet.admiral_id != state.player.hero_id
			and state.person(fleet.admiral_id) != null
			and in_range(hero, fleet)
		):
			result.append(fleet)
	return result


## 16244..16269：目标人物+2C（所属舰队序号）/10等于主角国籍，且主角不是海盗。
static func compatriot(state: GameState, target: Person) -> bool:
	var hero: Person = state.person(state.player.hero_id)
	if hero == null or target == null or hero.nation_id == PIRATE_NATION:
		return false
	return IntOps.div_trunc(target.raw_fleet_index, NATION_GROUP) == hero.nation_id
