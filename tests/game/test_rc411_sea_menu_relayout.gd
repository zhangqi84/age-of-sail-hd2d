# 验收：无（RC-411：海上点“菜单”钮展开指令列那一帧 53～60 ms，Esc 收起也连卡几帧）
# 原因：展开、收起都走 GameHud._layout 整套重排，每次都调舰队栏 fit(k)，重建纸面样式、重设全部字号与间距
# （服务器无头实测 fit 一次约 90 ms，占整套重排九成）；指令列五行也每次重设十几项主题覆盖。
# 修复：舰队栏按 [倍率, 外观, 字体] 记依据，没变不重排；指令列每行按 [选中, 倍率, 纸面, 字体] 记依据，没变不重设。
# 这里核对依据没变时确实跳过、倍率或外观变了照常重排、港内样式盖过后回海上能恢复，画面位置不变。
extends HdReleaseTest

var _hud: GameHud


func before_each() -> void:
	await super.before_each()
	await use_size(Vector2i(1920, 1080))
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), ArtResolver.new())
	_hud.set_labels(["情报", "人事", "舰队", "指令", "航海"] as Array[String], true)
	_hud.set_phase(GameFlow.Phase.SEA)
	_hud.set_sea_status(["1522年5月17日", "金块 1", "金币 2"] as Array[String], "无风 · 无海流")
	await get_tree().process_frame


func _rows() -> Array[Button]:
	var rows: Array[Button] = _hud.command_buttons.slice(0, _hud.action_count())
	rows.append(_hud.anchor_button)
	return rows


func test_toggling_sea_menu_does_not_refit_fleet_bar() -> void:
	var basis: Array = _hud.fleet_bar._fitted
	assert_false(basis.is_empty(), "舰队栏已按当前倍率排过")
	var panel: StyleBox = _hud.fleet_bar.get_theme_stylebox(&"panel")
	for round: int in 3:
		_hud.set_sea_open(true)
		await get_tree().process_frame
		_hud.set_sea_open(false)
		await get_tree().process_frame
	assert_same(_hud.fleet_bar._fitted, basis, "开合指令列不重排舰队栏")
	assert_same(_hud.fleet_bar.get_theme_stylebox(&"panel"), panel, "纸面不重建")


func test_scale_or_art_change_still_refits_fleet_bar() -> void:
	var bar: HdFleetBar = _hud.fleet_bar
	var k: float = UiScale.factor / 1.5
	var basis: Array = bar._fitted
	bar.fit(k * 0.5)
	assert_ne(bar._fitted, basis, "倍率变了照常重排")
	var half_k: float = bar._fitted[0]
	assert_almost_eq(half_k, k * 0.5, 0.0001)
	bar.fit(k)
	var art_basis: Array = bar._fitted
	_hud.set_skin(Theme.new(), ArtResolver.new())
	assert_ne(bar._fitted, art_basis, "换外观照常重排")
	var restored_k: float = bar._fitted[0]
	assert_almost_eq(restored_k, k, 0.0001, "按当前倍率排")


func test_rows_keep_layout_and_skip_restyle_when_unchanged() -> void:
	_hud.set_sea_open(true)
	await get_tree().process_frame
	var viewport: Vector2 = _hud.get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var k: float = UiScale.factor / 1.5
	var styles: Array[StyleBox] = []
	for index: int in _rows().size():
		var row: Button = _rows()[index]
		assert_true(row.visible, "展开后第 %d 行显示" % index)
		assert_eq(Rect2(row.position, row.size), _hud.sea_menu.row_rect(index, safe, k), "行位不变")
		styles.append(row.get_theme_stylebox(&"normal"))
	_hud.set_sea_open(false)
	_hud.set_sea_open(true)
	for index: int in _rows().size():
		assert_same(_rows()[index].get_theme_stylebox(&"normal"), styles[index], "依据没变不重设")


func test_port_styles_are_replaced_when_back_at_sea() -> void:
	_hud.set_sea_open(true)
	await get_tree().process_frame
	var sea_normal: StyleBox = _hud.command_buttons[0].get_theme_stylebox(&"normal")
	_hud.set_phase(GameFlow.Phase.PORT)
	_hud.set_menu_open(true)
	await get_tree().process_frame
	assert_ne(_hud.command_buttons[0].get_theme_stylebox(&"normal"), sea_normal, "港内换成港内样式")
	_hud.set_menu_open(false)
	_hud.set_phase(GameFlow.Phase.SEA)
	_hud.set_sea_open(true)
	await get_tree().process_frame
	assert_same(_hud.command_buttons[0].get_theme_stylebox(&"normal"), sea_normal, "回海上恢复羊皮纸小钮")


## 视口尺寸变了：舰队栏依据不变（不重 fit），但位置照 _layout 每次重算，贴住新画面的左下角。
func test_viewport_resize_moves_fleet_bar_without_refit() -> void:
	var basis: Array = _hud.fleet_bar._fitted
	await use_size(Vector2i(1280, 720))
	_hud.set_sea_open(true)
	var safe: Rect2 = DisplayLayout.safe_rect(_hud.get_viewport().get_visible_rect().size)
	var k: float = UiScale.factor / 1.5
	var now_k: float = _hud.fleet_bar._fitted[0]
	var old_k: float = basis[0]
	if is_equal_approx(now_k, old_k):
		assert_same(_hud.fleet_bar._fitted, basis, "倍率没变就不重 fit")
	else:
		assert_ne(_hud.fleet_bar._fitted, basis, "倍率随尺寸变了照常重 fit")
	assert_almost_eq(
		_hud.fleet_bar.position.y + _hud.fleet_bar.size.y,
		safe.end.y - (1080.0 - GameHud.FLEET_BAR.end.y) * k,
		1.0,
		"舰队栏下沿贴住新画面"
	)


## 切换界面语言：字体对象换了，舰队栏照常重排，字体跟着换。
func test_locale_switch_refits_fleet_bar() -> void:
	var before: StringName = UiSkinHd.locale
	var basis: Array = _hud.fleet_bar._fitted
	UiSkinHd.set_locale(&"zh_Hant" if before != &"zh_Hant" else &"zh_Hans")
	_hud.set_sea_open(true)
	assert_ne(_hud.fleet_bar._fitted, basis, "换语言照常重排")
	assert_same(_hud.fleet_bar.name_label.get_theme_font(&"font"), UiSkinHd.font(true), "船名换成新语言字体")
	UiSkinHd.set_locale(before)


## 舰队内容（换船、数值）变了：不经 fit 也照常更新，跳过 fit 不吞内容。
func test_fleet_content_updates_while_fit_is_skipped() -> void:
	_hud.show_fleet(null, "圣玛利亚号", [Vector2i(30, 40), Vector2i(12, 20)] as Array[Vector2i])
	_hud.set_sea_open(true)
	var basis: Array = _hud.fleet_bar._fitted
	_hud.show_fleet(null, "新船号", [Vector2i(5, 40), Vector2i(20, 20)] as Array[Vector2i])
	_hud.set_sea_open(false)
	assert_same(_hud.fleet_bar._fitted, basis, "内容变了不必重 fit")
	assert_eq(_hud.fleet_bar.name_label.text, "新船号", "船名换了")
	assert_true(_hud.fleet_bar.bars[0].value_label.text.contains("5"), "数值换了")
