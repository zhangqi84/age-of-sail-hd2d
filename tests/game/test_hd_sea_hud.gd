# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 海上常驻层（A2 海上 B 版，用户 2026-11-11；定稿帧 01、05）：左上横向资源条，其下只留“菜单”钮，
# 点开才展开指令列；舰队栏在左下（羊皮纸、像章、海图钮、状态纸签）；子菜单打开时指令列跟着展开、
# 对应主命令金底高亮、字仍深墨；命令文字每次排版重写，不会留空白按钮。
extends GutTest

var _hud: GameHud
var _size: Vector2i


func before_each() -> void:
	# 无头测试的根窗口很小，按 1920×1080 排版才能核对左右位置。
	GameInputActions.register()
	HdFleetBar.reset_collapsed()
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), ArtResolver.new())
	_hud.set_labels(["情报", "人事", "舰队", "指令", "航海"] as Array[String], true)


func after_each() -> void:
	get_tree().root.size = _size


## 定稿尺寸（1920 像素）：资源条 x8 y8 高 64；“菜单”钮 x8 y84 200×56；指令列收起时一行都不显示；
## 舰队栏贴左下、常驻条紧贴安全区边缘。
func test_sea_layout_matches_version_b() -> void:
	_hud.set_phase(GameFlow.Phase.SEA)
	_hud.set_sea_status(_fields(), "东北风 3 · 无海流")
	var k: float = UiScale.factor / 1.5
	var safe: Rect2 = DisplayLayout.safe_rect(_hud.get_viewport().get_visible_rect().size)
	var origin: Vector2 = safe.position
	var bar: Rect2 = _hud.top_bar.get_global_rect()
	assert_true(_hud.top_bar.visible, "海上顶栏换成资源条")
	assert_almost_eq(bar.position, origin + Vector2(8, 8) * k, Vector2.ONE * 0.5)
	assert_almost_eq(bar.size.y, 64 * k, 0.5)
	var menu: Rect2 = _hud.sea_menu.button.get_global_rect()
	assert_true(_hud.sea_menu.button.visible, "平时只留菜单钮")
	assert_almost_eq(menu.position, origin + Vector2(8, 84) * k, Vector2.ONE * 0.5)
	assert_almost_eq(menu.size, Vector2(200, 56) * k, Vector2.ONE * 0.5)
	assert_eq(_hud.sea_menu.arrow.text, "▼", "收起态")
	for button: Button in _rows():
		assert_false(button.visible, "指令列收起")
	var fleet: Rect2 = _hud.fleet_bar.get_global_rect()
	assert_almost_eq(fleet.position.x, origin.x, 0.5)
	assert_almost_eq(fleet.end.y, safe.end.y, 0.5, "贴下边")
	assert_gte(fleet.size.x, HdFleetBar.WIDTH * k - 0.5, "至少紧缩定稿宽度")
	assert_eq(_hud.fleet_bar.weather_label.text, "东北风 3 · 无海流")
	var rects: Array[Rect2] = _hud.occupied_rects()
	assert_true(rects.has(menu), "菜单钮算占用区")
	assert_false(
		rects.any(
			func(rect: Rect2) -> bool: return rect.size.y > 400 * k and rect.size.x < 300 * k
		),
		"收起时不报指令列占用"
	)


## 资源条：日期作左侧字段，其余从左到右；海上天数、航速、健康不留图标位；宽度随内容，不顶齿轮。
func test_sea_status_goes_to_resource_bar() -> void:
	_hud.set_phase(GameFlow.Phase.SEA)
	var fields: Array[String] = _fields()
	_hud.set_sea_status(fields, "无风 · 无海流")
	var bar: HdTopBar = _hud.top_bar
	assert_eq(bar.left_label.text, fields[0])
	var right: Array[String] = []
	for label: Label in bar.right_labels:
		if label.visible:
			right.append(label.text)
	assert_eq(right, fields.slice(1))
	assert_eq(bar._slot_fields(), [0, 1, 2, 3] as Array[int], "日期、金钱、食物、淡水配图标，海上天数不留图标位")
	var font_size: int = bar.right_labels[0].get_theme_font_size(&"font_size")
	assert_lte(bar.needed_width(font_size), bar.size.x + 0.5, "字段排得下")
	var gear: float = PreferenceGear.slot_width()
	var safe: Rect2 = DisplayLayout.safe_rect(_hud.get_viewport().get_visible_rect().size)
	assert_lte(bar.get_global_rect().end.x, safe.end.x - gear, "不压右上齿轮")
	assert_lt(bar.size.x, safe.size.x * 0.9, "宽度随内容，不铺满")
	var last: Label = bar.right_labels[fields.size() - 2]
	assert_lte(last.get_global_rect().end.x, bar.get_global_rect().end.x - 8, "数字右侧留白")


## 补给不足（通知卡片，用户 2026-11-03）：食物、淡水字段名称不变色，只是名称本身的标签隐去、由顶栏分段重画，
## 数字变红并开呼吸光；回港后清掉。
func test_low_supply_turns_numbers_red() -> void:
	_hud.set_phase(GameFlow.Phase.SEA)
	var fields: Array[String] = _fields()
	_hud.set_sea_status(fields, "无风 · 无海流", [3] as Array[int])
	var bar: HdTopBar = _hud.top_bar
	assert_eq(bar.alerts, [3] as Array[int])
	assert_eq(bar.right_labels[2].self_modulate.a, 0.0, "淡水字段改由顶栏分段画")
	assert_eq(bar.right_labels[1].self_modulate.a, 1.0, "食物照旧")
	assert_true(bar.is_processing(), "呼吸光逐帧重画")
	var water: Label = bar.right_labels[2]
	water.text = "淡水" + String.chr(0xA0) + "0"
	assert_eq(bar._alert_cut(water.text), 3, "U+00A0 后面才是数字")
	_hud.set_phase(GameFlow.Phase.PORT)
	_hud.set_status("里斯本", ["1522年5月17日"] as Array[String])
	assert_true(bar.alerts.is_empty(), "港内不变红")
	assert_eq(bar.right_labels[2].self_modulate.a, 1.0)
	assert_false(bar.is_processing())


## 最小字号也放不下时，淡水之后的项（海上天数与告警项）挪进舰队栏天气行。
func test_narrow_bar_moves_tail_fields_to_fleet_bar() -> void:
	_hud.set_phase(GameFlow.Phase.SEA)
	var fields: Array[String] = _fields()
	fields.append("健康 30")
	for index: int in range(1, 4):
		fields[index] = fields[index] + " " + "0".repeat(120)
	_hud.set_sea_status(fields, "无风 · 无海流")
	var shown: int = 0
	for label: Label in _hud.top_bar.right_labels:
		shown += 1 if label.visible else 0
	assert_eq(shown, GameHud.SEA_BAR_FIXED - 1, "只留日期、金钱、食物、淡水")
	assert_eq(_hud.fleet_bar._extra.text, "海上 12 天 · 健康 30", "详情单列溢出项")


func test_port_keeps_top_bar_and_right_column() -> void:
	_hud.set_phase(GameFlow.Phase.PORT)
	assert_false(_hud.sea_menu.button.visible, "港内没有海上菜单钮")
	assert_true(_hud.top_bar.visible)
	var icons: Array[String] = ["status.port", "status.date"]
	_hud.set_status("里斯本", ["5月17日"] as Array[String], {}, icons)
	assert_eq(_hud.top_bar.left_label.text, "里斯本", "港内仍是港名顶栏")
	_hud.set_menu_open(true)
	var viewport: Vector2 = _hud.get_viewport().get_visible_rect().size
	assert_gt(_hud.command_buttons[0].get_global_rect().position.x, viewport.x * 0.5)


## 空白按钮回归：别处清掉文字后，下一次排版按缓存的标签补回。
func test_labels_survive_relayout() -> void:
	_hud.set_phase(GameFlow.Phase.SEA)
	for button: Button in _hud.command_buttons.slice(0, _hud.action_count()):
		button.text = ""
	_hud.set_phase(GameFlow.Phase.SEA)
	var texts: Array[String] = []
	for button: Button in _hud.command_buttons.slice(0, _hud.action_count()):
		texts.append(button.text)
	assert_eq(texts, ["情报", "人事", "舰队", "指令", "航海"] as Array[String])


## 子菜单打开（快捷键直达也一样）：指令列跟着展开，对应行金底、字仍深墨；接着开下一层（委任港名单，
## 不在根层名单里）时高亮留着；界面全关后隔几帧一起收起。
func test_submenu_marks_its_command() -> void:
	var busy: Array[bool] = [true]
	_hud.city_menu.busy = func() -> bool: return busy[0]
	_hud.set_phase(GameFlow.Phase.SEA)
	_hud.set_active_command(GameHud.command_for(&"sea.menu28"))
	var order: Button = _hud.command_buttons[3]
	var other: Button = _hud.command_buttons[1]
	assert_true(order.visible and other.visible, "指令列展开")
	assert_eq(order.get_theme_stylebox(&"normal"), order.get_theme_stylebox(&"pressed"), "选中底")
	assert_ne(order.get_theme_stylebox(&"normal"), other.get_theme_stylebox(&"normal"))
	assert_eq(order.get_theme_color(&"font_color"), ParchmentSkin.INK, "选中禁用白字")
	_hud.set_active_command(-1)
	_hud.set_active_command(GameHud.command_for(&"voyage.auto_port"))
	for frame: int in GameHud.SEA_CLEAR_FRAMES + 2:
		await get_tree().process_frame
	assert_eq(_hud.active_command, 3, "下一层菜单开着时高亮不撤")
	assert_true(order.visible)
	busy[0] = false
	for frame: int in GameHud.SEA_CLEAR_FRAMES + 2:
		await get_tree().process_frame
	assert_eq(_hud.active_command, -1)
	assert_false(order.visible, "界面全关后指令列收起")


func test_command_for_maps_sea_menus() -> void:
	assert_eq(GameHud.command_for(&"fleet.information"), 0)
	assert_eq(GameHud.command_for(&"fleet.information.ships"), 0, "情报下级仍指情报")
	assert_eq(GameHud.command_for(&"sea.menu27"), 1)
	assert_eq(GameHud.command_for(&"sea.fleet"), 2)
	assert_eq(GameHud.command_for(&"sea.menu28"), 3)
	assert_eq(GameHud.command_for(&"sea.29"), 4)
	assert_eq(GameHud.command_for(&"sea.46"), 4, "停泊时的航海菜单")
	assert_eq(GameHud.command_for(&"app.title"), -1)


## 海上“情报”面板的卷轴标题写指令名：情报菜单自带的标题是第一项“自舰队情报”，不拿来当标题。
func test_command_caption_names_the_command() -> void:
	_hud.set_phase(GameFlow.Phase.SEA)
	assert_eq(GameHud.command_caption(&"fleet.information", "自舰队情报"), "情报")
	assert_eq(GameHud.command_caption(&"sea.29", "x"), "航海")
	assert_eq(GameHud.command_caption(&"app.title", "标题"), "标题", "对不上指令的菜单原样返回")


## 舰队栏两条前补“耐久”“水手”标签；船名照给的写（多船时协调器已拼上“等 N 艘”）。
func test_fleet_bar_shows_captions() -> void:
	_hud.set_phase(GameFlow.Phase.SEA)
	var values: Array[Vector2i] = [Vector2i(120, 160), Vector2i(90, 110)]
	_hud.show_fleet(null, "圣玛丽亚号 等3艘", values, ["耐久", "水手"] as Array[String])
	assert_eq(_hud.fleet_bar.name_label.text, "圣玛丽亚号 等3艘")
	_hud.fleet_bar.set_collapsed(false)
	var durability: Label = _hud.fleet_bar.captions[0]
	var crew: Label = _hud.fleet_bar.captions[1]
	assert_eq(durability.text, "耐久")
	assert_eq(crew.text, "水手")
	assert_eq(_hud.fleet_bar.bars[0].value_label.text, "120/160", "全舰队合计")
	assert_eq(durability.get_theme_color(&"font_color"), ParchmentSkin.INK, "纸上深墨字")
	assert_eq(_hud.fleet_bar.name_label.get_theme_color(&"font_color"), ParchmentSkin.INK)


## 全舰队合计：只算在役船；水手上限取本船人员舱（FLEET-10）。
func test_fleet_totals_sum_active_ships() -> void:
	var state: GameState = _fleet_state([-1, 7, 8])
	var totals: Array[Vector2i] = HdFleetBar.totals(state, state.fleets[0])
	assert_eq(totals[0], Vector2i(2, 11), "主角不当船长时，旗舰为第一艘在役船")
	assert_eq(totals[1], Vector2i(80, 100))
	assert_eq(totals[2], Vector2i(20, 61), "上限为两艘在役船 crew_capacity 之和（30+31）")


## FLEET-10：旗舰取主角任船长的在役船，船长 id 从积载记录取。
func test_flagship_is_ship_captained_by_hero() -> void:
	var state: GameState = _fleet_state([-1, 7, 0])
	var totals: Array[Vector2i] = HdFleetBar.totals(state, state.fleets[0])
	assert_eq(totals[0], Vector2i(2, 12))
	assert_eq(HdFleetBar.captain(state, 12), 0)
	assert_eq(HdFleetBar.captain(state, 99), -1)


func _fields() -> Array[String]:
	return [
		"1522年5月17日 08:00",
		"12,345 金币",
		"食物 1,240",
		"淡水 980",
		"海上 12 天",
	]


## 三艘船：第 0 艘不在役；captains 为各船积载记录的船长（-1 表示没有积载记录）；主角 id 为 0。
func _fleet_state(captains: Array[int]) -> GameState:
	var state: GameState = GameState.new()
	state.player = PlayerState.new()
	state.player.hero_id = 0
	var fleet: Fleet = Fleet.new()
	for index: int in captains.size():
		var ship: Ship = Ship.new()
		ship.uid = 10 + index
		ship.crew_capacity = 29 + index
		state.ships.append(ship)
		var member: FleetShip = FleetShip.new()
		member.ship_uid = ship.uid
		member.activity = 0 if index == 0 else 1
		member.durability = 40
		member.max_durability = 50
		member.crew = 10
		fleet.ships.append(member)
		if captains[index] >= 0:
			var inventory: ShipInventory = ShipInventory.new()
			inventory.ship_uid = ship.uid
			inventory.captain_id = captains[index]
			state.inventories.append(inventory)
	state.fleets.append(fleet)
	return state


## RC-056（线 6 11-12 实拍）：先在港内展开五项命令列（右侧），再出海只用四项；藏起来的第五个钮
## 还留着港内的位置，不能并进占用区，否则左侧命令列被拉到右缘，文字框的左缘被推到画面外（玩家看不到提示又在等确认）。
func test_hidden_port_buttons_do_not_stretch_sea_occupied_column() -> void:
	_hud.set_labels(["情报", "人事", "舰队", "指令", "随身物", "系统"] as Array[String], true)
	_hud.set_phase(GameFlow.Phase.PORT)
	_hud.set_menu_open(true)
	_hud.set_menu_open(false)
	_hud.set_labels(["情报", "人事", "舰队", "指令", "航海"] as Array[String], true)
	_hud.set_phase(GameFlow.Phase.SEA)
	var viewport: Vector2 = _hud.get_viewport().get_visible_rect().size
	for rect: Rect2 in _hud.occupied_rects():
		if rect.position.x < viewport.x * 0.25:
			assert_lt(rect.end.x, viewport.x * 0.5, "左侧占用区不越过半屏：%s" % rect)
	var left: float = TextBoxFit.left_edge(
		_hud.occupied_rects(), viewport, viewport.y * 0.55, viewport.y
	)
	assert_lt(left, viewport.x * 0.5, "海上文字框左缘在舰队栏右侧，不被推出画面")


## 补给告警样式（用户 11-24：改回定稿帧 04）：数字背后一团柔边红光，罩住整格文字，不出顶栏。
func test_alert_glow_covers_field_text_inside_bar() -> void:
	var font: Font = UiSkinHd.font()
	for k: float in [2.0 / 3.0, 1.0, 4.0 / 3.0]:
		var px: int = roundi(28 * k)
		for digits: String in ["淡水 0", "淡水 12", "食物 100"]:
			var width: float = font.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var bar_height: float = 64 * k
			var box: Rect2 = HdTopBar.alert_glow_rect(300, width, bar_height, px)
			assert_almost_eq(box.get_center().x, 300 + width * 0.5, 0.01, "%s：光以整格文字为中心" % digits)
			assert_lt(box.position.x, 300.0, "光比文字宽")
			assert_gte(box.position.y, 0.0, "光不出顶栏上沿")
			assert_lte(box.end.y, bar_height + 0.01, "光不出顶栏下沿")


## 光的四周淡到全透明，没有方块接缝。
func test_alert_glow_fades_to_nothing_at_edges() -> void:
	var ramp: Gradient = (HdTopBar._alert_glow() as GradientTexture2D).gradient
	assert_eq(ramp.sample(0.0).a, 1.0)
	assert_eq(ramp.sample(1.0).a, 0.0, "边缘全透明")


## 红字要在纸面与红光最浓处都看得清：明度差拉开。
func test_alert_ink_contrasts_with_paper_and_glow() -> void:
	var paper: Color = Color("d5bf8a")
	var lit: Color = paper.lerp(HdTopBar.ALERT_GLOW, HdTopBar.ALERT_GLOW_ALPHA.y)
	assert_gt(paper.get_luminance() - HdTopBar.ALERT_INK.get_luminance(), 0.3, "红字比纸面暗得多")
	assert_gt(lit.get_luminance() - HdTopBar.ALERT_INK.get_luminance(), 0.2, "红字比红光暗得多")


func _rows() -> Array[Button]:
	var rows: Array[Button] = _hud.command_buttons.slice(0, _hud.action_count())
	rows.append(_hud.anchor_button)
	return rows


func _label(ref: TextRef) -> String:
	return String(ref.id)


func _click(point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	get_viewport().push_input(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = point
		event.global_position = point
		get_viewport().push_input(event)
		await get_tree().process_frame
