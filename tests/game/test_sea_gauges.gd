# 验收：无（11-02 审计缺口 6，方案乙海上资源条与天气行，用户 2026-11-02 定稿）
# 口径照 docs/research/sea-panel-gauges.md：水、粮每船 ÷10 截断后相加，资材、弹药为活动船合计，
# 海上天数、健康取核心层；资材、弹药、健康低于警戒线才出现；航速写在天气行；风名按来向（风向与航向相同为顺风）。只读，不改状态、不取随机。
extends UiWalkTest


func test_fields_read_core_values() -> void:
	if not ready_to_walk():
		return
	var state: GameState = session.ctx.state
	# 开局船还在造船厂：先给一艘在役船（同截图夹具）。
	if SupplyRules.active(state).is_empty():
		var uid: int = ShipRules.acquire(state, session.ctx.data, 10)
		for ship: FleetShip in state.player_fleet().ships:
			if ship.ship_uid == uid:
				ship.crew = 20
	var before: Dictionary = state.to_dict()
	var active: Array[FleetShip] = SupplyRules.active(state)
	assert_gt(active.size(), 0, "开局有在役船")
	var expected: Vector4i = Vector4i.ZERO
	for desc: FleetShip in active:
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		expected += Vector4i(
			IntOps.div_trunc(inventory.food, 10),
			IntOps.div_trunc(inventory.water, 10),
			inventory.materials,
			inventory.ammunition
		)
	var label: Callable = main.ui.label
	for desc: FleetShip in active:
		var stocked: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		stocked.materials = maxi(stocked.materials, SeaGauges.MATERIALS_WARN)
		stocked.ammunition = maxi(stocked.ammunition, SeaGauges.AMMUNITION_WARN)
		stocked.crew_health = maxi(stocked.crew_health, SeaGauges.HEALTH_WARN)
	before = state.to_dict()
	var bar: SeaGauges.Bar = SeaGauges.bar(state, "日期", label)
	var fields: Array[String] = bar.fields
	var icons: Array[String] = bar.icons
	assert_eq(fields.size(), 5, "平时只有日期、金钱、食物、淡水、海上天数")
	assert_eq(
		icons, ["status.date", "status.gold", "status.food", "status.water", ""] as Array[String]
	)
	assert_eq(fields[0], "日期")
	assert_eq(fields[1], main.ui.label(DisplayFormat.purse(state.player.money)))
	# 文本服务会在数字与量词间插连接符，期望值也经 label 生成。
	var names: Array[String] = ["supply.food", "supply.water"]
	for index: int in names.size():
		var title: String = label.call(TextRef.ui(names[index]))
		var amount: String = DisplayFormat.money(expected[index])
		assert_eq(fields[2 + index], _text(TextRef.ui("sea.gauge.pair", [title, amount])))
	var days: int = IntOps.u8(state.party.days_at_sea)
	assert_eq(fields[4], _text(TextRef.ui("sea.gauge.days", [days])))
	for field: String in fields:
		assert_false(field.contains("ui:"), "没有漏键：%s" % field)
	assert_eq(state.to_dict(), before, "只读")


## 资材、弹药、健康低于警戒线才出现在资源条上并标红（用户 2026-11-03 精简）。
func test_low_items_appear_in_red() -> void:
	if not ready_to_walk():
		return
	var state: GameState = session.ctx.state
	if SupplyRules.active(state).is_empty():
		var uid: int = ShipRules.acquire(state, session.ctx.data, 10)
		for ship: FleetShip in state.player_fleet().ships:
			if ship.ship_uid == uid:
				ship.crew = 20
	for desc: FleetShip in SupplyRules.active(state):
		desc.cannons = maxi(desc.cannons, 1)
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		inventory.food = 100000
		inventory.water = 100000
		inventory.materials = 0
		inventory.ammunition = 0
		inventory.crew_health = SeaGauges.HEALTH_WARN - 1
	var label: Callable = main.ui.label
	var bar: SeaGauges.Bar = SeaGauges.bar(state, "日期", label)
	var fields: Array[String] = bar.fields
	var alerts: Array[int] = bar.alerts
	assert_eq(fields.size(), 8, "资材、弹药、健康都出现")
	assert_eq(alerts, [4, 5, 7] as Array[int], "三项标红，海上天数不标")
	var health: String = _text(TextRef.ui("sea.gauge.health", [SeaGauges.HEALTH_WARN - 1]))
	assert_eq(fields[7], health)


func test_weather_names_wind_by_source_and_current_by_heading() -> void:
	if not ready_to_walk():
		return
	var voyage: VoyageControl = VoyageControl.new()
	var label: Callable = main.ui.label
	var calm_line: String = _plain(SeaGauges.weather(voyage, 4, label))
	assert_eq(calm_line, "航速 4 · 无风 · 无海流", "航速在前")
	voyage.anchored = true
	assert_eq(_plain(SeaGauges.weather(voyage, 4, label)), "停船 · 无风 · 无海流", "停船时写停船")
	voyage.anchored = false
	assert_eq(SeaGauges.needle(voyage), -1, "无风只留表盘")
	voyage.wind_direction = 5
	voyage.wind_speed = 3
	voyage.current_direction = 2
	voyage.current_speed = 1
	var wind: String = _text(
		TextRef.ui("sea.gauge.wind", [_text(TextRef.ui("sea.gauge.dir_1")), 3])
	)
	var east: String = _text(TextRef.ui("sea.gauge.dir_2"))
	var current: String = _text(TextRef.ui("sea.gauge.current", [east, 1]))
	var pace: String = _text(TextRef.ui("sea.gauge.speed", [4]))
	var tail: String = _text(TextRef.ui("sea.gauge.weather", [wind, current]))
	var expected: String = _text(TextRef.ui("sea.gauge.weather", [pace, tail]))
	assert_eq(SeaGauges.weather(voyage, 4, label), expected, "吹向西南的是东北风")
	assert_true(_plain(tail).begins_with("东北风"))
	assert_eq(SeaGauges.needle(voyage), 5, "指针指风吹去的方向")
	voyage.wind_direction = 8
	var calm: String = _text(TextRef.ui("sea.gauge.calm"))
	var still: String = _text(TextRef.ui("sea.gauge.weather", [calm, current]))
	var calm_expected: String = _text(TextRef.ui("sea.gauge.weather", [pace, still]))
	assert_eq(SeaGauges.weather(voyage, 4, label), calm_expected, "方向越界按无风")


func _text(ref: TextRef) -> String:
	return main.ui.label(ref)


## 去掉文本服务插的不可见连接符、把数字旁的 U+00A0 还原成空格，便于和手写文字比。
static func _plain(text: String) -> String:
	var result: String = ""
	for character: String in text:
		if character.unicode_at(0) == 0xA0:
			result += " "
		elif character.unicode_at(0) not in [0x2060, 0x200B, 0xFEFF]:
			result += character
	return result


## 食物、淡水按当前人数与配给只够 SUPPLY_LOW_DAYS 天以内时，资源条上那一项标红（用户 2026-11-03）。
func test_low_water_turns_red() -> void:
	if not ready_to_walk():
		return
	var state: GameState = session.ctx.state
	if SupplyRules.active(state).is_empty():
		var uid: int = ShipRules.acquire(state, session.ctx.data, 10)
		for ship: FleetShip in state.player_fleet().ships:
			if ship.ship_uid == uid:
				ship.crew = 20
	for desc: FleetShip in SupplyRules.active(state):
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		inventory.food = 100000
		inventory.water = 0
		inventory.materials = SeaGauges.MATERIALS_WARN
		inventory.ammunition = SeaGauges.AMMUNITION_WARN
		inventory.crew_health = SeaGauges.HEALTH_WARN
	var bar: SeaGauges.Bar = SeaGauges.bar(state, "日期", main.ui.label)
	assert_eq(bar.alerts, [3] as Array[int], "只有淡水标红")
	assert_eq(SeaGauges.supply_low(state), [false, true] as Array[bool])
