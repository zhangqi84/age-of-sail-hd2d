# 验收：无（RC-208 六港物价核对，需 NEWKOUKAI2_DATA）
# RC4 贝鲁特交易所“物价”只列类别名、不出行情与买卖价；RC5 里斯本已能显示，原先对照的其他港没再测。
# 用真实数据开局状态逐港、逐类走一遍：每类都有商品行，买价都大于 0，渲染出的行情表写出了
# 每个商品的名字和价钱；菜单交互再走一次，确认选类后表追加到对话区。
extends GutTest

## 原版港口编号（中文 MAIN.EXE 432A8 起港名表，每项 22 字节）。
const PORTS: Dictionary[int, String] = {
	0: "里斯本",
	2: "伊斯坦布尔",
	13: "威尼斯",
	18: "亚历山大",
	20: "贝鲁特",
	29: "伦敦",
}

var _data: GameData
var _text: TextService
var _input: ScriptedInteraction


func before_all() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		return
	_data = GameData.load_from(directory)
	_text = TextService.load_from(directory.path_join("text"))
	_text.set_locale(_text.package_for("zh_hans"))


func _context(port_id: int, answers: Array[Dictionary]) -> FlowContext:
	var state: GameState = GameState.from_dict(_data.initial_state())
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, _data, events)
	services.economy.begin_harbor_supply(port_id)
	_input = ScriptedInteraction.new(answers, fail_test)
	return FlowContext.new(state, _data, _input, events, services)


func _plain(value: String) -> String:
	return value.replace(String.chr(0x2060), "").replace(String.chr(0xA0), " ")


func test_port_names_match_ids() -> void:
	if _data == null:
		pending("需要 NEWKOUKAI2_DATA")
		return
	for port_id: int in PORTS:
		var key: StringName = StringName("dos-zh:MAIN.EXE:byte:%08X" % (0x432A8 + port_id * 22))
		assert_eq(_text.plain(TextRef.of(key)).strip_edges(), PORTS[port_id], "港口 %d" % port_id)


func test_every_category_lists_goods_with_prices() -> void:
	if _data == null:
		pending("需要 NEWKOUKAI2_DATA")
		return
	for port_id: int in PORTS:
		var name: String = PORTS[port_id]
		var ctx: FlowContext = _context(port_id, [])
		var port: PortState = ctx.state.port(port_id)
		assert_not_null(port, name)
		if port == null:
			continue
		assert_eq(port.market_rates.size(), 10, "%s 有 10 个类别" % name)
		var sold: int = 0
		for category: int in port.market_rates.size():
			var rows: Array[Dictionary] = ctx.services.economy.market_rate_rows(port_id, category)
			assert_gt(rows.size(), 0, "%s 类别 %d 有商品行" % [name, category])
			var said: TextRef = TextRef.of(
				MarketRateFlow.MESSAGE_151,
				[MarketRateFlow.category_name(category), port.market_rates[category] + 50]
			)
			for start: int in range(0, rows.size(), MarketRateFlow.SCREEN_ROWS * 2):
				var chunk: Array[Dictionary] = rows.slice(start, start + 8)
				var shown: String = _plain(_text.format(MarketRateFlow._page(chunk, said)).text)
				assert_string_contains(shown, str(port.market_rates[category] + 50), name)
				for row: Dictionary in chunk:
					var paying: int = row["paying"]
					var asking: int = row["asking"]
					var goods_ref: TextRef = row["name"]
					var goods: String = _text.plain(goods_ref)
					assert_gt(paying, 0, "%s %s 买价" % [name, goods])
					assert_string_contains(shown, goods, "%s 表里有 %s" % [name, goods])
					assert_string_contains(shown, str(paying), "%s %s 买价" % [name, goods])
					if asking >= 0:
						sold += 1
						assert_string_contains(shown, str(asking), "%s %s 卖价" % [name, goods])
		assert_gt(sold, 0, "%s 本港有在卖的商品" % name)


func test_menu_pick_appends_table_in_each_port() -> void:
	if _data == null:
		pending("需要 NEWKOUKAI2_DATA")
		return
	for port_id: int in PORTS:
		var answers: Array[Dictionary] = [
			{"expect": "market.rate", "choose": 0},
			{"expect": "market.rate", "cancelled": true},
		]
		var ctx: FlowContext = _context(port_id, answers)
		var input: ScriptedInteraction = _input
		var result: FlowResult = await MarketRateFlow.run(ctx, port_id)
		assert_eq(result.kind, FlowResult.Kind.CANCELLED, PORTS[port_id])
		assert_eq(input.appended.size(), 1, "%s 选类后表追加到对话区" % PORTS[port_id])
		if input.appended.size() == 1:
			assert_eq(input.appended[0].id, &"ui:market.rate.table")
		assert_eq(input.remaining(), 0)
