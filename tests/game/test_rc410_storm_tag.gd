# 验收：无（RC-410，用户 11-27 选 A：造船厂详情标题行在“新造／二手 N 号”后面带红签“不耐暴风雨”）
# 无防暴风保护的船型（船型数据 template_navigation_condition_64 为假，暴风雨伤害 ×5）新造与二手页都带签；
# 有保护的不带。签深红底、浅米字（不用白字），摆在副标题右边、不压副标题、与标题行垂直居中；1920 与 1280 都量。
extends HdReleaseTest

# 辅助函数放在用例之前（同 test_item_shop_feedback：避免单跑时的 RID 泄漏）。

var host: GameUi
var view: ShipDetailView
var original_size: Vector2i
var art: ArtResolver


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	original_size = get_window().size
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	if host != null and host.active:
		host.release_for_quit()
	get_window().size = original_size
	UiScale.configure(1.0, 100, Vector2(original_size))
	HdMenuLayout.art = art
	await get_tree().process_frame
	await super.after_each()


func _host(size: Vector2i) -> void:
	get_window().size = size
	UiScale.configure(1.0, 100, Vector2(size))
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	view = host.ship_detail


func _spec(stock: int, storm: bool) -> ShipDetailSpec:
	var spec: ShipDetailSpec = ShipDetailSpec.make_detail(TextRef.ui("shipyard.detail_cargo"), 1, 2)
	spec.ship_type = 18
	spec.stock_no = stock
	spec.durability = 34
	spec.durability_max = 34
	spec.crew_min = 5
	spec.crew_max = 20
	spec.cargo = 120
	spec.cannons = 10
	spec.price = 1400
	spec.storm_prone = storm
	spec.intro = TextRef.ui("common.confirm")
	spec.question = TextRef.ui("common.back")
	return spec


func _open(spec: ShipDetailSpec) -> void:
	var ui: GameUi = host
	var task: Callable = func() -> void: await ui.choose(spec)
	task.call()
	await wait_process_frames(3)


func _check_tag(size: Vector2i, stock: int) -> void:
	_host(size)
	await _open(_spec(stock, true))
	var tag: Label = view._storm
	assert_true(tag.is_visible_in_tree(), "%s 无保护船型带签" % size)
	assert_eq(tag.text, host.label(TextRef.ui("shipyard.detail_storm")))
	var subtitle: Rect2 = view._subtitle.get_global_rect()
	var used: float = view._subtitle.get_minimum_size().x
	var box: Rect2 = tag.get_global_rect()
	assert_gt(box.position.x, subtitle.position.x + used, "签在副标题右边，不压字")
	var title: Rect2 = view._name.get_global_rect()
	assert_almost_eq(box.get_center().y, title.get_center().y, 2.0, "与标题行垂直居中")
	var text_width: float = (
		tag
		. get_theme_font(&"font")
		. get_string_size(
			tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tag.get_theme_font_size(&"font_size")
		)
		. x
	)
	assert_gt(box.size.x, text_width, "字装得下")
	var style: StyleBoxFlat = tag.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_not_null(style)
	if style != null:
		assert_eq(style.bg_color, ShipDetailView.STORM_FILL, "深红底")
	var ink: Color = tag.get_theme_color(&"font_color")
	assert_eq(ink, ShipDetailView.STORM_INK, "浅米字，不用白字")
	assert_ne(ink, Color.WHITE)


## 真实内容里无防暴风保护、显示名最长的船型（没有真实内容返回 -1）。
func _longest_storm_type(data: GameData) -> int:
	var best: int = -1
	var widest: int = -1
	for type_id: int in 64:
		var definition: ShipTypeDef = data.ship_type(type_id)
		if definition == null or definition.template_navigation_condition_64:
			continue
		var shown: int = host.label(definition.name).length()
		if shown > widest:
			widest = shown
			best = type_id
	return best


func test_new_build_page_tags_storm_prone_ship_at_1920() -> void:
	await _check_tag(Vector2i(1920, 1080), 0)


func test_used_page_tags_storm_prone_ship_at_1280() -> void:
	await _check_tag(Vector2i(1280, 720), 3)


func test_protected_ship_has_no_tag() -> void:
	_host(Vector2i(1920, 1080))
	await _open(_spec(0, false))
	assert_false(view._storm.is_visible_in_tree(), "有防暴风保护的船型不带签")


## 主导 11-27：1280 二手页，最长船名＋“二手 第 12 条”＋红签，与右侧“立刻到手，新造要等 68 天”不重叠，
## 间距至少 8 像素；放不下时右侧那句在原位折行，不压字。
func test_longest_used_title_keeps_ready_note_clear_at_1280() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	_host(Vector2i(1280, 720))
	host.text_service = TextService.load_from(directory.path_join("text"))
	var data: GameData = GameData.load_from(directory)
	var type_id: int = _longest_storm_type(data)
	assert_gt(type_id, -1, "真实内容里有无保护船型")
	var definition: ShipTypeDef = data.ship_type(type_id)
	var spec: ShipDetailSpec = _spec(12, true)
	spec.title = definition.name
	spec.ship_type = type_id
	spec.build_days = 68
	await _open(spec)
	gut.p("最长无保护船名：%s（%d 号）" % [view._name.text, type_id])
	var note: Label = view._ready_note
	assert_false(note.text.is_empty(), "二手页写立刻到手")
	var tag: Rect2 = view._storm.get_global_rect()
	var font: Font = note.get_theme_font(&"font")
	var px: int = note.get_theme_font_size(&"font_size")
	var lines: int = note.text.split("\n").size()
	# 右对齐：字左缘是框右缘减最宽一行的字宽。
	var full: float = 0.0
	for line: String in note.text.split("\n"):
		full = maxf(full, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	var box: Rect2 = note.get_global_rect()
	var text_left: float = box.end.x - minf(full, box.size.x)
	gut.p("签右缘 %.1f，说明字左缘 %.1f，说明 %d 行" % [tag.end.x, text_left, lines])
	assert_gte(text_left - tag.end.x, 8.0, "红签与右侧说明至少隔 8 像素")
	var rule: Rect2 = view._title_bar.get_global_rect()
	assert_lte(box.end.y, rule.position.y + 0.5, "说明框不越过标题下的细线（不压属性栏）")
	var height: float = note.get_line_height() * lines
	assert_lte(height, box.size.y + 0.5, "断行后两行都在框内")
	var stats: Rect2 = view._stat_labels[0].get_global_rect()
	assert_lt(box.end.y, stats.position.y, "不压第一行属性")
