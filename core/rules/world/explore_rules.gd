# MOD08:DOS:EXPLORE:RULE:search/crew-arithmetic/plunder/water/repair/report/locate。
# 中文版主合同优先；独立算术函数不写他域状态、不夹入英文版R16。
class_name ExploreRules
extends RefCounted

## gift：宴请一次扣首船粮食的内部单位数（中文版 gift 合同，不跨船凑数）。
const GIFT_FOOD: int = 20


static func search_score(intuition: int, luck: int, friendship: int) -> int:
	return IntOps.u8(
		IntOps.div_trunc(7 * intuition, 20) + IntOps.div_trunc(3 * luck, 20) + IntOps.u8(friendship)
	)


static func casualty_percent(swordsmanship: int, battle_level: int) -> int:
	var half: int = IntOps.div_trunc(swordsmanship, 2)
	var power: int = half + IntOps.div_trunc(IntOps.s16(half * battle_level), 25)
	return IntOps.div_trunc(100 - mini(100, IntOps.u16(power)), 2)


static func plunder_charm(charm: int) -> int:
	return IntOps.u8(charm - mini(2, IntOps.u16(charm - 50)))


static func water_after(old_water: int, barrels: int) -> int:
	return IntOps.u16((IntOps.div_trunc(IntOps.s16(old_water), 10) + barrels) * 10)


static func repair_limit(missing: int, materials: int) -> int:
	return mini(materials, IntOps.u16(IntOps.div_trunc(IntOps.s16(missing + 4), 5)))


static func report_reward(difficulty: int, coefficient: int) -> Vector2i:
	return Vector2i(
		(5 - coefficient) * (4 if difficulty == 100 else 1) * difficulty * 50,
		(15 if difficulty == 100 else 8) * difficulty
	)


## rumor真坐标无噪声，两轴向零截断到5度，不借用会消费R2的locate。
static func exact_coordinates(pos: Vector2i) -> Dictionary:
	var longitude: int = (pos.x + 1981) % 2160
	var west: bool = longitude > 1080
	if west:
		longitude = 2160 - longitude
	var latitude: int = 640 - pos.y
	return {
		"longitude": IntOps.div_trunc(IntOps.div_trunc(longitude, 6), 5) * 5,
		"latitude": IntOps.div_trunc(IntOps.div_trunc(absi(latitude) * 8, 57), 5) * 5,
		"west": west,
		"north": latitude >= 0
	}


## locate：噪声严格先经度R2后纬度R2，之后调用方才显示确认与检查余额。
static func locate(pos: Vector2i, rng: GameRng) -> Dictionary:
	var longitude: int = (pos.x + 1981) % 2160
	var lon_message: int = 128
	if longitude > 1080:
		longitude = 2160 - longitude
		lon_message = 129
	longitude = (
		(IntOps.div_trunc(IntOps.div_trunc(longitude, 6), 5) + rng.roll(2, &"world.map.longitude"))
		* 5
	)
	var latitude: int = 640 - pos.y
	var lat_message: int = 126 if latitude >= 0 else 127
	latitude = (
		(
			IntOps.div_trunc(IntOps.div_trunc(absi(latitude) * 8, 57), 5)
			+ rng.roll(2, &"world.map.latitude")
		)
		* 5
	)
	return {
		"longitude": longitude,
		"latitude": latitude,
		"longitude_message": lon_message,
		"latitude_message": lat_message
	}
