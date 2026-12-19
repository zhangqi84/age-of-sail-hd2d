# 海上资源条与舰队栏天气行的取数（方案乙，用户 2026-11-02；关审计缺口 6，并 FLEET-9 健康、NAV-30 风向）。
# 口径照 docs/research/sea-panel-gauges.md：水、粮每船 ÷10 截断后相加；资材、弹药为活动船合计；
# 海上天数取 party.days_at_sea；健康为 CrewRules.fleet_health（按船员加权）。
# 11-03 用户精简：资源条常驻日期、金钱、食物、淡水、海上天数；资材、弹药、健康只在低于警戒线时出现并标红，
# 平时去情报里看；航速挪进舰队栏天气行（停船时写“停船”）。航速取 VoyageService.get_actual_speed()，
# 原版只画条，这里写数、不带单位。只读，不改状态、不取随机。
class_name SeaGauges
extends RefCounted


## 资源条内容：各字段全文（日期在前）、同序图标键（空串不留图标位）、要标红的字段下标。
class Bar:
	extends RefCounted
	var fields: Array[String] = []
	var icons: Array[String] = []
	var alerts: Array[int] = []


## 资材警戒线：全舰合计少于 10 份（登陆修理 1 份修 5 点，10 份约修 50 点耐久）。
const MATERIALS_WARN: int = 10
## 弹药警戒线：任一配炮的在役船少于 10 发（海战每次炮击耗 1 发）。
const AMMUNITION_WARN: int = 10
## 健康警戒线：按船员加权的健康低于 40（低于 20 时缺粮缺水会开始减员，留一段余量）。
const HEALTH_WARN: int = 40

const ARROWS: String = "↑↗→↘↓↙←↖"
const OPPOSING := Color("9e2f24")
const HELPING := Color("28624b")
const NEUTRAL := Color("2c1d10")


static func reading(direction: int, strength: int) -> String:
	return ARROWS[direction] + str(strength) if _valid(direction, strength) else "0"


static func ink(heading: int, direction: int, strength: int) -> Color:
	if heading < 0 or heading >= 8 or not _valid(direction, strength):
		return NEUTRAL
	if opposed(heading, direction):
		return OPPOSING
	return NEUTRAL if posmod(direction - heading, 8) in [2, 6] else HELPING


static func pace(voyage: VoyageControl, speed: int, label: Callable) -> String:
	if voyage.landing_kind != 0:
		return _text(label, TextRef.ui("hud.status.landed"))
	if voyage.anchored:
		return _text(label, TextRef.ui("sea.gauge.stopped"))
	return _text(label, TextRef.ui("sea.gauge.speed", [maxi(0, speed)]))


## 资源条内容（见 Bar）。label 为 GameUi.label。
static func bar(state: GameState, date: String, label: Callable) -> Bar:
	var stock: Vector4i = Vector4i.ZERO
	var short_ammunition: bool = false
	for desc: FleetShip in SupplyRules.active(state):
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		stock += Vector4i(
			SupplyRules.shown(inventory.food),
			SupplyRules.shown(inventory.water),
			inventory.materials,
			inventory.ammunition
		)
		short_ammunition = (
			short_ammunition or (desc.cannons > 0 and inventory.ammunition < AMMUNITION_WARN)
		)
	var fields: Array[String] = [date, _text(label, DisplayFormat.purse(state.player.money))]
	var icons: Array[String] = ["status.date", "status.gold"]
	var alerts: Array[int] = []
	var names: Array[String] = ["supply.food", "supply.water"]
	var low: Array[bool] = supply_low(state)
	for index: int in names.size():
		if low[index]:
			alerts.append(fields.size())
		fields.append(_pair(label, names[index], stock[index]))
		icons.append("status.food" if index == 0 else "status.water")
	if stock.z < MATERIALS_WARN:
		alerts.append(fields.size())
		fields.append(_pair(label, "sea.gauge.materials", stock.z))
		icons.append("status.durability")
	if short_ammunition:
		alerts.append(fields.size())
		fields.append(_pair(label, "sea.gauge.ammunition", stock.w))
		icons.append("status.cannon")
	fields.append(_text(label, TextRef.ui("sea.gauge.days", [IntOps.u8(state.party.days_at_sea)])))
	icons.append("")
	var health: int = CrewRules.fleet_health(state)
	if not SupplyRules.active(state).is_empty() and health < HEALTH_WARN:
		alerts.append(fields.size())
		fields.append(_text(label, TextRef.ui("sea.gauge.health", [health])))
		icons.append("")
	var result: Bar = Bar.new()
	result.fields = fields
	result.icons = icons
	result.alerts = alerts
	return result


## 食物、淡水是否不足：按当前人数与配给还够的天数不超过 FleetService.SUPPLY_LOW_DAYS
## （通知卡片，用户 2026-11-03；原版没有这个提示）。
static func supply_low(state: GameState) -> Array[bool]:
	var result: Array[bool] = [false, false]
	if SupplyRules.active(state).is_empty():
		return result
	var on_land: bool = state.voyage.landing_kind != 0
	var rations: Array[int] = [state.party.food_percent, state.party.water_percent]
	var kinds: Array[StringName] = [&"food", &"water"]
	for index: int in kinds.size():
		var days: int = SupplyRules.days_left(state, kinds[index], rations[index], on_land)
		result[index] = days <= FleetService.SUPPLY_LOW_DAYS
	return result


static func _pair(label: Callable, name: String, amount: int) -> String:
	var title: String = label.call(TextRef.ui(name))
	return _text(label, TextRef.ui("sea.gauge.pair", [title, DisplayFormat.money(amount)]))


static func _text(label: Callable, ref: TextRef) -> String:
	var text: String = label.call(ref)
	return text


## 舰队栏天气行“航速 4 · 东北风 3 · 海流向西 1”，停船时首项写“停船”。风名按来向：航速公式里风向与航向相同为顺风，
## 所以 wind_direction 是风吹去的方向，来向是它的反方向。强度 0 或方向越界时写“无风”“无海流”（原版画“无风”图）。
static func weather(
	voyage: VoyageControl, speed: int, label: Callable, heading: int = -1
) -> String:
	var wind: String = label.call(TextRef.ui("sea.gauge.calm"))
	if _valid(voyage.wind_direction, voyage.wind_speed):
		var source: String = _direction(posmod(voyage.wind_direction + 4, 8), label)
		wind = label.call(TextRef.ui("sea.gauge.wind", [source, voyage.wind_speed]))
	var current: String = label.call(TextRef.ui("sea.gauge.still"))
	if _valid(voyage.current_direction, voyage.current_speed):
		var toward: String = _direction(voyage.current_direction, label)
		current = label.call(TextRef.ui("sea.gauge.current", [toward, voyage.current_speed]))
	if not voyage.anchored and voyage.landing_kind == 0:
		var w: Color = ink(heading, voyage.wind_direction, voyage.wind_speed)
		var c: Color = ink(heading, voyage.current_direction, voyage.current_speed)
		if w != NEUTRAL:
			wind += (
				" "
				+ _text(
					label,
					TextRef.ui("sea.gauge.headwind" if w == OPPOSING else "sea.gauge.tailwind")
				)
			)
		if c != NEUTRAL:
			current += (
				" "
				+ _text(
					label, TextRef.ui("sea.gauge.against" if c == OPPOSING else "sea.gauge.with")
				)
			)
	var tail: String = label.call(TextRef.ui("sea.gauge.weather", [wind, current]))
	var line: String = label.call(
		TextRef.ui("sea.gauge.weather", [pace(voyage, speed, label), tail])
	)
	return line


## 罗盘指针朝向（0 = 北，顺时针八方）；无风时为 -1。
static func needle(voyage: VoyageControl) -> int:
	return voyage.wind_direction if _valid(voyage.wind_direction, voyage.wind_speed) else -1


static func opposed(heading: int, direction: int) -> bool:
	return heading >= 0 and direction >= 0 and posmod(direction - heading, 8) in [3, 4, 5]


static func _valid(direction: int, strength: int) -> bool:
	return strength > 0 and direction >= 0 and direction < 8


static func _direction(direction: int, label: Callable) -> String:
	var name: String = label.call(TextRef.ui("sea.gauge.dir_%d" % direction))
	return name
