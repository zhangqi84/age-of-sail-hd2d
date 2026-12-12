# 验收：无（C3：探针量不到的自绘文字里风险最大的三处，用真实数据里最长的文本量宽）
# 大事卡标题、赌桌读数牌（标签＋赌注）、海图港名纸牌：简体、繁体各取最长的那条，1280×720 与 1920×1080
# × 100/125/150% 六档下都放得下。字宽走绘制代码同一个函数（MajorCards.headline_width、GambleTable.plaque_spare、
# SeaChartLabels.box），以后加长文案、改字号或改框宽，放不下就在这里红。需 NEWKOUKAI2_DATA（港名在构建数据里）。
extends HdReleaseTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
const PERCENTS: Array[int] = [100, 125, 150]
const LOCALES: Array[StringName] = [&"zh_Hans", &"zh_Hant"]
## 赌注上限：二十一点与骰子都是 mini(500, 持有金钱)，骰子加注与议价也封在这个上限内（DiceRules.negotiate）。
const STAKE_MAX: int = 500
## 补给港改名上限 8 字（SupplyPortRenameFlow.NAME_CELLS）。
const CUSTOM_PORT: String = "圣若昂达巴拉海湾"


func _text() -> TextService:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var text_directory: String = directory.path_join("text")
	if directory.is_empty() or not TextService.has_ui_package(text_directory):
		text_directory = "res://content/text"
	return TextService.load_from(text_directory)


## 大事卡标题：文案包里所有 ui:notice.major.headline.*（MajorFeed 只从这组键取标题；新增的键自动纳入）。
func _headlines(text: TextService, locale: StringName) -> Array[String]:
	var out: Array[String] = []
	var package: Dictionary = text._packages.get(String(locale), {})
	for key: String in package:
		if key.begins_with("ui:notice.major.headline."):
			out.append(text.plain(TextRef.of(StringName(key))))
	return out


func _longest(items: Array[String], measure: Callable) -> String:
	var best: String = ""
	var width: float = -1.0
	for item: String in items:
		var value: float = measure.call(item)
		if value > width:
			width = value
			best = item
	return best


func test_major_card_headline_fits() -> void:
	var text: TextService = _text()
	for locale: StringName in LOCALES:
		text.set_locale(locale)
		var items: Array[String] = _headlines(text, locale)
		assert_gte(items.size(), 5, "%s：读到大事卡标题" % locale)
		for window: Vector2i in SIZES:
			for percent: int in PERCENTS:
				await use_size(window)
				UiScale.configure(1.0, percent, Vector2(window))
				var k: float = MajorCards.scale_k()
				var longest: String = _longest(
					items, func(item: String) -> float: return MajorCards.headline_width(item, k)
				)
				var outline: float = 2.0 * maxi(2, roundi(4 * k))
				var width: float = MajorCards.headline_width(longest, k) + outline
				var safe: Rect2 = DisplayLayout.safe_rect(Vector2(window))
				var tag: String = "%s %dx%d %d%%" % [locale, window.x, window.y, percent]
				gut.p("C3_DRAWN headline %s 「%s」 %.0f / %.0f" % [tag, longest, width, safe.size.x])
				assert_lte(width, safe.size.x, "%s：大事卡标题「%s」不出安全区" % [tag, longest])


func test_gamble_plaque_fits() -> void:
	var text: TextService = _text()
	for locale: StringName in LOCALES:
		text.set_locale(locale)
		var label: String = text.plain(TextRef.ui("pub.table.stake"))
		var value: String = text.plain(DisplayFormat.purse(STAKE_MAX))
		for window: Vector2i in SIZES:
			for percent: int in PERCENTS:
				await use_size(window)
				UiScale.configure(1.0, percent, Vector2(window))
				# 赌桌按画面高度换算（GambleTable._k：size.y / 1080），不随界面倍率。
				var k: float = window.y / 1080.0
				var spare: float = GambleTable.plaque_spare(label, value, k)
				var tag: String = "%s %dx%d %d%%" % [locale, window.x, window.y, percent]
				gut.p("C3_DRAWN plaque %s 「%s」「%s」 余 %.0f" % [tag, label, value, spare])
				assert_gte(spare, 0.0, "%s：读数牌「%s」与「%s」不相撞" % [tag, label, value])


func test_sea_chart_port_label_fits() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要 NEWKOUKAI2_DATA（港名在构建数据里）")
		return
	var data: GameData = GameData.load_from(directory)
	var state: GameState = GameState.new_game(data, 0)
	var text: TextService = _text()
	for locale: StringName in LOCALES:
		text.set_locale(locale)
		var names: Array[String] = [CUSTOM_PORT]
		for location: PortLocation in state.port_locations:
			names.append(text.plain(TextRef.of(StringName(location.name_text_id))))
		assert_gt(names.size(), 50, "%s：读到港名" % locale)
		var real: Array[String] = names.slice(1)
		var widest: String = _longest(
			real, func(item: String) -> float: return SeaChartLabels.box(item, 1.0).x
		)
		gut.p("C3_DRAWN port_data %s 最长港名「%s」（%d 个港）" % [locale, widest, real.size()])
		for window: Vector2i in SIZES:
			for percent: int in PERCENTS:
				await use_size(window)
				UiScale.configure(1.0, percent, Vector2(window))
				var safe: Rect2 = DisplayLayout.safe_rect(Vector2(window))
				var scale: float = minf(
					safe.size.x / SeaChartView.DESIGN.x, safe.size.y / SeaChartView.DESIGN.y
				)
				var longest: String = _longest(
					names, func(item: String) -> float: return SeaChartLabels.box(item, scale).x
				)
				var box: Vector2 = SeaChartLabels.box(longest, scale)
				# 放大看局部（DETAIL 区最窄）时也要整块纸牌放得进图里，否则这港名永远写不出来。
				var room: float = SeaChartView.DETAIL.size.x * scale
				var tag: String = "%s %dx%d %d%%" % [locale, window.x, window.y, percent]
				gut.p("C3_DRAWN port %s 「%s」 %.0f / %.0f" % [tag, longest, box.x, room])
				assert_lte(box.x, room, "%s：港名纸牌「%s」放得进海图" % [tag, longest])


## 内容包预设船名不得超过起名上限（ShipRules.NAME_CELLS = 7 字）：交易柜台船卡、船长变更等定宽位置按 7 字排，
## 超过会顶出卡片（C3 补量实测 9 字顶出交易柜台船卡）。官方内容包新增船时同样受这条约束（见 extensibility.md）。
func test_preset_ship_names_within_cap() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要 NEWKOUKAI2_DATA（船名在构建数据里）")
		return
	var data: GameData = GameData.load_from(directory)
	var state: GameState = GameState.new_game(data, 0)
	var text: TextService = _text()
	assert_gt(state.ships.size(), 0, "读到预设船")
	for locale: StringName in LOCALES:
		text.set_locale(locale)
		var longest: String = ""
		for ship: Ship in state.ships:
			var name: String = ship.custom_name
			if name.is_empty() and not ship.name_text_id.is_empty():
				name = text.plain(TextRef.of(StringName(ship.name_text_id)))
			if name.length() > longest.length():
				longest = name
			assert_lte(name.length(), ShipRules.NAME_CELLS, "%s：预设船名「%s」不超过上限" % [locale, name])
		gut.p("C3_DRAWN ship_name %s 最长预设船名「%s」" % [locale, longest])
