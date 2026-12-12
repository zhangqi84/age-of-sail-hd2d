# 验收：无（A2 海上定稿帧 06、22 对账缺口：暴风雨红签、罗盘乱摆、委任名单地域列与港名牌联动；盘点 2026-11-21）
# 舰队栏暴风雨签与罗盘、委任目的港名单的地域名、名单当前行取港 id。画面在实拍里核。
extends GutTest

var _hud: GameHud
var _size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), ArtResolver.new())
	_hud.set_labels(["情报", "人事", "指令", "航海"] as Array[String], true)


func after_each() -> void:
	get_tree().root.size = _size


func _ctx(voyage: VoyageControl) -> FlowContext:
	var state: GameState = GameState.new()
	state.voyage = voyage
	return FlowContext.new(state, null, null, null, null)


## 暴风雨时最左挂红字纸签带风标；与停船等其余签并存；天气结束就收。
func test_storm_tag_leads_and_clears() -> void:
	var voyage: VoyageControl = VoyageControl.new()
	var ctx: FlowContext = _ctx(voyage)
	var label: Callable = func(ref: TextRef) -> String: return String(ref.id)
	voyage.anomaly = HudStatus.STORM
	voyage.anchored = true
	var tags: Array = HudStatus.status_tags(ctx, Fleet.new(), label)
	assert_eq(tags.size(), 2)
	var storm: Array = tags[0]
	var stopped: Array = tags[1]
	assert_eq(storm, ["ui:hud.status.storm", true, &"paper_alert", "status.wind"])
	assert_eq(stopped, ["ui:sea.gauge.stopped", false])
	voyage.anomaly = 2
	assert_eq(HudStatus.status_tags(ctx, Fleet.new(), label), [["ui:sea.gauge.stopped", false]])


## 带样式与图标的签：红字、字前一枚图标；缺图标时只有字。
func test_alert_tag_draws_red_ink_and_icon() -> void:
	var holder: HBoxContainer = HBoxContainer.new()
	add_child_autofree(holder)
	var icon: ImageTexture = ImageTexture.create_from_image(
		Image.create(8, 8, false, Image.FORMAT_RGBA8)
	)
	var tag: PanelContainer = HdWidgets.tag(holder, null, "暴风雨", &"paper_alert", 1.0, icon)
	var marks: Array[Node] = tag.find_children("HdTagIcon", "TextureRect", true, false)
	assert_eq(marks.size(), 1)
	var texts: Array[Node] = tag.find_children("*", "Label", true, false)
	var text: Label = texts[0]
	assert_eq(text.text, "暴风雨")
	assert_eq(text.get_theme_color(&"font_color"), HdWidgets.TAG_INK[&"paper_alert"])
	var plain: PanelContainer = HdWidgets.tag(holder, null, "停船", &"paper", 1.0)
	assert_eq(plain.find_children("HdTagIcon", "TextureRect", true, false).size(), 0)


## 罗盘：晴天指针定在风向；暴风雨时绕风向乱摆（无风也摆），偏角不超过上限；天气结束停摆归位。
func test_compass_swings_only_in_storm() -> void:
	var bar: HdFleetBar = _hud.fleet_bar
	var voyage: VoyageControl = VoyageControl.new()
	voyage.wind_direction = 2
	voyage.wind_speed = 3
	bar.set_weather("", voyage)
	assert_false(bar.is_processing(), "晴天不逐帧")
	assert_almost_eq(bar.needle.rotation, 2 * TAU / 8.0, 0.0001)
	voyage.anomaly = HudStatus.STORM
	voyage.wind_speed = 0
	bar.set_weather("", voyage)
	assert_true(bar.needle.visible, "暴风雨无风也显示指针")
	assert_true(bar.is_processing())
	var limit: float = deg_to_rad(HdFleetBar.SWING_DEGREES) + 0.0001
	var moved: bool = false
	for step: int in 60:
		var offset: float = HdFleetBar.swing(step * 0.05)
		assert_lte(absf(offset), limit)
		moved = moved or absf(offset) > deg_to_rad(10.0)
	assert_true(moved, "确实摆起来")
	voyage.anomaly = 0
	voyage.wind_speed = 3
	bar.set_weather("", voyage)
	assert_false(bar.is_processing(), "天气结束停摆")
	assert_almost_eq(bar.needle.rotation, 2 * TAU / 8.0, 0.0001)


## 委任名单每行右侧的地域：取港口交易区名（酒馆女侍同一套原版文本）；没有交易区为空。
func test_region_name_from_trade_region() -> void:
	var state: GameState = GameState.new()
	var lisbon: PortState = PortState.new()
	lisbon.id = 0
	lisbon.trade_region_id = 0
	var lost: PortState = PortState.new()
	lost.id = 5
	lost.trade_region_id = -1
	state.ports.append(lisbon)
	state.ports.append(lost)
	var region: TextRef = AutoPilotFlow.region_name(state, 0)
	assert_not_null(region)
	assert_eq(region.id, PubText.IDS[385])
	assert_null(AutoPilotFlow.region_name(state, 5))
	assert_null(AutoPilotFlow.region_name(state, 99))


## 名单当前行取港 id：不在委任名单里为 -1。
func test_listed_port_outside_list_is_none() -> void:
	assert_eq(SeaQuickLink.listed_port(null), -1)
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	assert_eq(SeaQuickLink.listed_port(ui), -1)
