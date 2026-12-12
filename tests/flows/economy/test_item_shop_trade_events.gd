# 验收：无（用户 11-26：道具店买了没提示、看不出成没成；成交时发通知事件，界面据此出“获得 ××”短讯）
# 只通知，不改判定：买成功发 economy.item_bought，卖成功发 economy.item_sold，失败不发。
extends GutTest

var _events: Array[GameEvent] = []


func _setup() -> Array:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var bus: EventBus = EventBus.new()
	_events.clear()
	bus.emitted.connect(func(event: GameEvent) -> void: _events.append(event))
	var services: Services = Services.for_state(state, data, bus)
	return [state, services.economy as EconomyService]


func _of(type: StringName) -> Array[GameEvent]:
	return _events.filter(func(event: GameEvent) -> bool: return event.type == type)


func test_buy_emits_item_bought_with_price() -> void:
	var made: Array = _setup()
	var state: GameState = made[0]
	var economy: EconomyService = made[1]
	state.calendar.tick = 0
	state.port(0).shop_item_ids = [0]
	state.party.item_ids.fill(-1)
	economy.add_money(1000000 - economy.get_money(), &"test")
	var before: int = economy.get_money()
	assert_true(economy.buy_item(0, 0), "买得到")
	var bought: Array[GameEvent] = _of(&"economy.item_bought")
	assert_eq(bought.size(), 1, "买成功发一次")
	var data: Dictionary = bought[0].data
	var item: int = data["item_id"]
	var paid: int = data["money"]
	assert_eq(item, 0)
	assert_eq(paid, before - economy.get_money(), "带实付金额")
	assert_false(economy.buy_item(0, 0), "已持有买不了")
	assert_eq(_of(&"economy.item_bought").size(), 1, "失败不发")


func test_sell_emits_item_sold_with_gain() -> void:
	var made: Array = _setup()
	var state: GameState = made[0]
	var economy: EconomyService = made[1]
	state.party.item_ids.fill(-1)
	state.party.item_ids[0] = 0
	state.items[0].equipped = false
	state.items[0].rating_or_discovery = 1
	var before: int = economy.get_money()
	assert_true(economy.sell_item(0, 700))
	var sold: Array[GameEvent] = _of(&"economy.item_sold")
	assert_eq(sold.size(), 1, "卖成功发一次")
	var data: Dictionary = sold[0].data
	var item: int = data["item_id"]
	var gained: int = data["money"]
	assert_eq(item, 0)
	assert_eq(gained, economy.get_money() - before, "带所得金额")
	state.party.item_ids[1] = 0
	state.items[0].equipped = true
	assert_false(economy.sell_item(0, 700), "装备中卖不了")
	assert_eq(_of(&"economy.item_sold").size(), 1, "失败不发")
