# 验收：无（C3 文字溢出探针补量，主导 12-07 派单；平时记待定）
# P0 走查只选第一项，没走到的五屏在这里直接搭：交易所买卖柜台、船详情、情报卡、存档列表、结局履历卡。
# 文字取偏长的值（长商品名、长船名、长人名港名、长说明），按 text_overflow.cfg 的窗口与倍率量 TextOverflowCensus。
# 要跑时同 test_zz_text_overflow_*：放未入库的 tests/support/text_overflow.cfg，
# rgut --only test_zz_text_overflow_screens。
extends HdReleaseTest

const GOODS: String = "胡椒与肉豆蔻混装香料"
## 船名上限 7 字（ShipRules.NAME_CELLS）。
const SHIP: String = "圣玛丽亚孔塞桑"
const PERSON: String = "若昂・法雷尔・德・阿尔梅达"
const PORT: String = "圣若昂・达巴拉"
const LONG: String = "这艘船船体结实、货舱宽敞，适合远洋贸易；但转向迟缓，遇上暴风时要格外小心。"

var host: GameUi
var art: ArtResolver
var text: TextService
var window_size: Vector2i
var config: Array = []


func before_each() -> void:
	var configs: Array[Array] = TextOverflowCensus.configs()
	config = configs[0] if not configs.is_empty() else []
	if config.is_empty():
		return
	await super.before_each()
	GameInputActions.register()
	window_size = get_window().size
	var window: Vector2i = config[0]
	var percent: int = config[1]
	get_window().size = window
	UiScale.configure(1.0, percent, Vector2(window))
	await wait_process_frames(2)
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	text = TextService.load_from("res://content/text")
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = text


func after_each() -> void:
	if config.is_empty():
		return
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame
	await super.after_each()


## 任意文字（ui:fleet.ship 的原文就是“{0:s}”）。
static func raw(value: String) -> TextRef:
	return TextRef.ui("fleet.ship", [value])


func _measure(root: Node, screen: String) -> void:
	await wait_process_frames(6)
	var census: TextOverflowCensus = TextOverflowCensus.new()
	census.main = root
	census.test = self
	var window: Vector2i = config[0]
	census.label = "%dx%d@%d" % [window.x, window.y, config[1]]
	var first: Dictionary = census.scan(null)
	await wait_process_frames(12)
	census.keep(first, census.scan(null))
	gut.p("TOF|SCREEN|%s|%s|%d 条" % [census.label, screen, census.found.size()])
	census.finish()


func _ask(spec: MenuSpec) -> void:
	var ui: GameUi = host
	var ask: Callable = func() -> void: await ui.choose(spec)
	ask.call()


func test_trade_desk() -> void:
	if config.is_empty():
		pending("探针未开（没有 text_overflow.cfg）")
		return
	var desk: TradeDeskSpec = TradeDeskSpec.start(&"market_buy")
	desk.money = 123456789
	for index: int in 6:
		var row: TradeDeskRow = TradeDeskRow.new()
		row.key = index
		row.goods_id = index
		row.name = raw(GOODS)
		row.price = 12345
		row.rate = 138
		row.base_price = 9999
		desk.rows.append(row)
	for uid: int in [1, 2, 3]:
		var ship: TradeDeskShip = TradeDeskShip.new()
		ship.uid = uid
		ship.name = raw(SHIP)
		ship.capacity = 1800
		ship.free = 1234
		ship.slots = 5
		desk.ships.append(ship)
	desk.ship = 1
	_ask(desk)
	await _measure(host, "交易所买卖柜台")


func test_ship_detail() -> void:
	if config.is_empty():
		pending("探针未开（没有 text_overflow.cfg）")
		return
	var spec: ShipDetailSpec = ShipDetailSpec.make_detail(raw(SHIP), 3, 12)
	spec.ship_type = 10
	spec.stock_no = 2
	spec.durability = 180
	spec.durability_max = 180
	spec.crew_min = 145
	spec.crew_max = 999
	spec.cargo = 1800
	spec.cannons = 120
	spec.price = 1234567
	spec.intro = raw(LONG)
	spec.question = raw("要用 1,234,567 金币买下这艘%s吗？" % SHIP)
	_ask(spec)
	await _measure(host, "船详情")


func test_info_dossier() -> void:
	if config.is_empty():
		pending("探针未开（没有 text_overflow.cfg）")
		return
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = InfoDossierView.LORD
	spec.title = raw(PERSON)
	for index: int in 10:
		spec.fields.append(
			InformationText.labeled(&"nation", raw("与%s的友好度" % PORT), raw("120 / 100"))
		)
	assert_true(host.info_dossier.present(spec), "情报卡接管")
	await _measure(host, "情报卡")


func test_save_list() -> void:
	if config.is_empty():
		pending("探针未开（没有 text_overflow.cfg）")
		return
	var menu: SaveMenuSpec = SaveMenuSpec.new()
	menu.id = &"app.load"
	menu.title = TextRef.ui("menu.app.load")
	menu.cancellable = true
	for index: int in 8:
		var status: SaveSlotStatus = SaveSlotStatus.new()
		status.slot = "slot_%02d" % (index + 1)
		status.exists = true
		status.valid = true
		var info: SaveSlotInfo = SaveSlotInfo.new()
		info.slot = status.slot
		info.hero_id = 0
		info.hero_name = PERSON
		info.hero_full = raw(PERSON)
		info.rank_label = raw("葡萄牙王国公爵兼印度总督")
		info.date = GameDate.new()
		info.port_id = 0
		info.port_name = PORT
		info.game_time_seconds = 359999
		info.saved_at_unix = 1796000000
		info.kind = &"manual"
		info.gold = 123456789
		status.info = info
		menu.slots.append(status)
		menu.options.append(MenuOption.make(index, TextRef.ui("save.slot", [index + 1])))
	_ask(menu)
	await _measure(host, "存档列表")


func test_ending_card() -> void:
	if config.is_empty():
		pending("探针未开（没有 text_overflow.cfg）")
		return
	var root: Control = Control.new()
	root.name = "EndingCardProbe"
	root.size = get_viewport().get_visible_rect().size
	add_child_autofree(root)
	var rows: Array = []
	for index: int in 6:
		rows.append(
			{"key": "row%d" % index, "label": raw("发现的历史遗迹与珍奇物品"), "value": raw("1,234,567,890")}
		)
	var card: Dictionary = {
		"hero": 0,
		"name": raw(PERSON),
		"rank": raw("葡萄牙王国公爵兼印度总督"),
		"date": raw("1522年5月22日，%s在%s结束了漫长的航海生涯。" % [PERSON, PORT]),
		"rows": rows,
	}
	var builder: EndingCareerCard = EndingCareerCard.new()
	var labels: Callable = func(ref: TextRef) -> String: return text.plain(ref)
	# 同 EndingView._k()：只按窗口，不乘界面倍率。
	var k: float = minf(root.size.x / 1920.0, root.size.y / 1080.0)
	root.add_child(builder.build(ArtResolver.new(), labels, card, LONG + LONG, k))
	builder.place(root.size, k)
	await _measure(root, "结局履历卡")
