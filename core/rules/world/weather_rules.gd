# MOD08:DOS-EN:WORLD:RULE:wind-season/weather-admission/weather-lifecycle/
# storm-effects/rats-scurvy；固定英文MAIN SHA 6a02745a…（共同玩法复用）。
# 中文版静态表由world.json装载；此处不保存原内存或资源偏移。
class_name WeatherRules
extends RefCounted


static func varied_wind(raw: int, rng: GameRng) -> int:
	var speed: int = mini(7, (raw & 7) + rng.roll(2, &"world.wind.speed"))
	var turn: int = rng.roll(3, &"world.wind.turn") - 1
	var vary: int = IntOps.div_trunc(rng.roll(5, &"world.wind.vary"), 4)
	var direction: int = (((raw >> 3) & 7) + turn * vary) & 7
	return speed | (direction << 3)


## Admission EN1EC D8：raw80门在最前；原DIV0在R11之后，不提前改变随机序列。
static func admission_gate(
	raw_wind: int, luck: int, figure_sum: int, active_count: int, rng: GameRng
) -> bool:
	if (raw_wind & 0x80) == 0 or rng.roll(155, &"world.weather.luck") <= luck + 50:
		return false
	var figure_roll: int = rng.roll(11, &"world.weather.figure")
	if active_count == 0:
		Diagnostics.warn(&"world.weather_empty_fleet")
		return false
	return figure_roll > IntOps.div_trunc(figure_sum, active_count)


## weather-select EN1EC58..1EDD7：失踪扫描由流程放在此调用之前。
static func admit_kind(raw_current: int, speed: int, balm_days: int, rng: GameRng) -> int:
	match raw_current & 0xc0:
		0x40:
			var roll: int = rng.roll(7, &"world.weather.storm_gate")
			return 1 if roll + 3 >= speed and balm_days == 0 else 0
		0x80:
			return 2 if rng.roll(6, &"world.weather.calm_gate") >= speed else 0
		0xc0:
			if rng.roll(10, &"world.weather.fog_gate") == 0:
				return 3 if rng.roll(6, &"world.weather.fog_speed") >= speed else 0
	return 0


## 暴风损伤/死亡判断在调用前完成；返回非粗鲁版本的结束文案ID。
## weather-lifecycle：announced门只跳过结束抽取，不能跳过暴风速度/无风清零。
static func expire(control: VoyageControl, raw_wind: int, rng: GameRng) -> int:
	var message: int = 0
	match control.anomaly:
		1:
			control.wind_speed = 7
			if not control.announced:
				var roll: int = rng.roll(8, &"world.weather.storm_end")
				if roll == 0 or (control.wind_region & 2) == 0:
					message = 360
		2:
			if not control.announced:
				if rng.roll(20, &"world.weather.calm_end") == 0 and (raw_wind & 7) != 0:
					message = 362
			control.wind_speed = 0
		3:
			if not control.announced:
				var roll: int = rng.roll(30, &"world.weather.fog_end")
				if roll == 0 or (control.wind_region & 2) == 0:
					message = 364
	if message != 0:
		control.anomaly = 0
	return message


## storm-effects EN1EE65..1EEAA；保护位是英文实例+12:40，中文版实例+10:40。
static func storm_damage(seamanship: int, nav_level: int, protected: bool, rng: GameRng) -> int:
	var divisor: int = IntOps.div_trunc(nav_level, 5) + 3
	var base: int = IntOps.div_trunc(100 - seamanship, divisor) + 1
	var damage: int = mini(10, IntOps.u16(base)) + rng.roll(2, &"world.weather.storm_damage")
	return damage if protected else damage * 5


## storm-effects EN1EEAC..1EF12：WORD unsigned max后存BYTE；零最大耐久不夹成下限。
static func damaged_condition(
	durability: int, maximum: int, rudder: int, sails: int, model_maximum: int, damage: int
) -> Dictionary:
	var new_max: int = IntOps.u8(maxi(IntOps.div_trunc(model_maximum, 4), IntOps.u16(maximum - 1)))
	var half: int = IntOps.div_trunc(damage, 2)
	return {
		"durability": mini(durability - mini(durability, damage), new_max),
		"max_durability": new_max,
		"rudder": rudder - mini(rudder, half),
		"sails": sails - mini(sails, half)
	}


## rats-scurvy：days已由午夜步骤递增；船上猫取出港缓存而不是每日重新扫描。
static func new_rats(
	days: int, present: bool, cat_cached: bool, nav_level: int, luck: int, rng: GameRng
) -> bool:
	if present or cat_cached or days <= 30:
		return false
	if rng.roll(IntOps.div_trunc(nav_level, 5) + 2, &"world.rats.navigation") != 0:
		return false
	return rng.roll(105, &"world.rats.luck") > luck


static func new_scurvy(days: int, present: bool, luck: int, rng: GameRng) -> bool:
	return not present and days > 60 and rng.roll(105, &"world.scurvy.luck") > luck


## weather-admission：全roster岗位3/5参与Luck最大值；警告人则各岗位取最后一人。
static func weather_luck(state: GameState) -> int:
	var hero: Person = state.person(state.player.hero_id)
	var luck: int = hero.luck if hero != null else 0
	for identifier: int in state.party.person_ids:
		var person: Person = state.person(identifier)
		if person != null and person.post in [Person.Post.FIRST_MATE, Person.Post.CHIEF_NAVIGATOR]:
			luck = maxi(luck, person.luck)
	return luck


static func warning_officer(state: GameState) -> Person:
	var mate: Person
	var navigator: Person
	for identifier: int in state.party.person_ids:
		var person: Person = state.person(identifier)
		if person == null:
			continue
		if person.post == Person.Post.FIRST_MATE:
			mate = person
		elif person.post == Person.Post.CHIEF_NAVIGATOR:
			navigator = person
	if navigator == null:
		return mate
	if mate == null or navigator.intuition >= mate.intuition:
		return navigator
	return mate
