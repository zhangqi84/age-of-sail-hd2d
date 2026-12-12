# 验收：无（A2 海上 12 定稿帧：被袭三选期间敌方开场白与提督像章挂回底部对白框；只换表现）
# 规则层经 MenuSpec.context 带 line（敌方开场白）与 speaker_id（敌方提督）；界面在三选期间把这句
# 只读留在对白框，说话人换成敌方提督，作答后收起并还原；三枚按钮让到对白框上沿之上。
extends GutTest

const ENEMY_KEY: StringName = &"original:portrait:7"

var host: GameUi
var box: GameTextBox
var layer: DialogPortraits
var interaction: GameInteraction
var art: ArtResolver
var _size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.5, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	box = GameTextBox.new()
	box.speed = 0
	add_child_autofree(box)
	layer = DialogPortraits.new()
	add_child_autofree(layer)
	layer.resolver = ArtResolver.new()
	interaction = GameInteraction.new(host, box)
	interaction.portraits = layer
	interaction.portrait_key = func(_kind: DialogPortrait.Kind, id: int) -> StringName:
		return ENEMY_KEY if id == 7 else &"original:portrait:1"
	await get_tree().process_frame


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_tree().root.size = _size
	await get_tree().process_frame


func _menu(with_line: bool) -> MenuSpec:
	var options: Array[MenuOption] = []
	for index: int in 3:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	var menu: MenuSpec = MenuSpec.new()
	menu.id = &"combat.encounter"
	menu.options = options
	if with_line:
		menu.context = {"line": TextRef.ui("common.no"), "speaker_id": 7}
	return menu


## 三选期间开场白只读留在对白框，像章换成敌方提督；作答后收起，说话人还原。
func test_line_lingers_with_enemy_speaker() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await interaction.choose(_menu(true)))
	ask.call()
	await wait_process_frames(3)
	assert_true(box.active, "开场白挂在对白框")
	assert_true(box.lingering, "只读留着，不等确认")
	assert_true(box.rendered.contains(host.label(TextRef.ui("common.no"))), "写的是开场白")
	assert_eq(layer.speaker_id(), ENEMY_KEY, "说话人是敌方提督")
	assert_eq(layer.speaker_name(), "", "三选期间不挂名牌")
	assert_eq(layer.medal_factor, GameInteraction.ECHO_MEDAL, "像章缩一档")
	host.submit(Choice.answer(1))
	await wait_process_frames(2)
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 1)
	assert_false(box.active, "作答后收起")
	assert_ne(layer.speaker_id(), ENEMY_KEY, "说话人还原")
	assert_eq(layer.medal_factor, 1.0, "像章还原")


## 菜单不带开场白时照旧不挂对白框。
func test_menu_without_line_leaves_box_closed() -> void:
	interaction.choose(_menu(false))
	await wait_process_frames(3)
	assert_false(box.active)
	host.submit(Choice.answer(0))
	await wait_process_frames(2)


## 对白框在底部时三枚按钮整排让到框上沿之上（不压字），参谋纸条仍在按钮之上。
func test_choices_clear_dialog_box() -> void:
	var view: SeaEncounterView = host.sea_encounter
	var dialog: Rect2 = Rect2(662, 812, 1236, 244)
	view.box = func() -> Rect2: return dialog
	var summary: Dictionary = {"name": "卡洛斯", "ships": []}
	view.open_card(summary, &"column", host.label)
	var menu: MenuSpec = _menu(true)
	menu.title = TextRef.ui("common.yes")
	host.choose(menu)
	await wait_process_frames(3)
	assert_true(view.visible)
	var m: float = DialogPortraits.medal_scale(Vector2(1920, 1080)) * GameInteraction.ECHO_MEDAL
	var canvas: Rect2 = DialogMedallion.CANVAS
	var medal: Rect2 = Rect2(dialog.position + canvas.position * m, canvas.size * m)
	var k: float = UiScale.factor / 1.5
	var row: Rect2 = view.buttons[0].get_global_rect().merge(view.buttons[2].get_global_rect())
	assert_almost_eq(row.size.x, SeaEncounterView.CHOICES.size.x * k, 1.0, "按钮排保持定稿宽度")
	for index: int in view.buttons.size():
		var button: Button = view.buttons[index]
		var rect: Rect2 = button.get_global_rect()
		assert_false(rect.intersects(dialog), "按钮不压对白框")
		assert_false(rect.intersects(medal), "缩一档的像章不压按钮")
		var note: Label = button.get_node_or_null(^"Note") as Label
		assert_not_null(note, "主字下有说明小字")
		assert_false(note.text.is_empty())
		var icon: Control = button.get_node_or_null(^"Icon") as Control
		assert_almost_eq(icon.size.y, SeaEncounterView.ICON_SIZE.y * k, 1.0, "图标照定稿尺寸")
		var room: float = rect.end.x - SeaEncounterView.TEXT_RIGHT * k
		assert_lte(
			note.global_position.x + note.get_combined_minimum_size().x, room + 0.5, "说明右侧留白"
		)
		var plain: StyleBox = button.get_theme_stylebox(&"normal")
		assert_ne(plain, button.get_theme_stylebox(&"focus"), "普通态与焦点态不同框")
		if HdWidgets.has_cut(HdMenuLayout.art, "sea.choice.plain"):
			assert_true(plain is StyleBoxTexture, "有素面切图就用切图")
		else:
			assert_true(plain is StyleBoxFlat, "缺切图时素面细框，不带三角与角饰")
			assert_eq((plain as StyleBoxFlat).bg_color, SeaEncounterView.PLAIN_FILL, "浅米色底")
		assert_eq(note.get_theme_color(&"font_color"), SeaEncounterView.NOTE_INK, "说明深褐")
		assert_eq(
			note.get_theme_font_size(&"font_size"),
			ceili(SeaEncounterView.NOTE_FONT * k),
			"说明照定稿 20 号（用户 11-20 特许）"
		)
		var caret: Control = button.get_node_or_null(^"Caret") as Control
		assert_not_null(caret, "有焦点金三角")
		assert_eq(caret.visible, button.has_focus(), "只有焦点那枚亮三角")
		var title: Label = button.get_node_or_null(^"Title") as Label
		assert_not_null(title, "主字标签")
		assert_lt(title.get_global_rect().end.y, note.get_global_rect().position.y + 1.0, "主字在说明之上")
		assert_almost_eq(
			rect.end.y, dialog.position.y - SeaEncounterView.BOX_GAP, 1.0, "贴框上沿 BOX_GAP"
		)
	var focused: Label = view.buttons[0].get_node(^"Title") as Label
	var plain_title: Label = view.buttons[1].get_node(^"Title") as Label
	assert_gt(
		focused.global_position.x - view.buttons[0].global_position.x,
		plain_title.global_position.x - view.buttons[1].global_position.x + 1.0,
		"焦点那枚内容右移让出三角"
	)
	var focus_box: StyleBox = view.buttons[0].get_theme_stylebox(&"focus")
	if focus_box is StyleBoxTexture:
		assert_eq(
			(focus_box as StyleBoxTexture).modulate_color, SeaEncounterView.FOCUS_TINT, "焦点底深一档"
		)
	var right: float = SeaEncounterView.CHOICES.end.x * UiScale.factor / 1.5
	var tag: Control = view.buttons[0].get_node(^"DefaultTag").get_child(0) as Control
	var outer: Rect2 = view.buttons[0].get_global_rect()
	var inset: float = SeaEncounterView.TAG_INSET * k
	assert_almost_eq(tag.get_global_rect().end.x, outer.end.x - inset, 1.0, "标签离右边 10")
	assert_almost_eq(tag.get_global_rect().position.y, outer.position.y + inset, 1.0, "标签离上边 10")
	assert_almost_eq(view.buttons[2].get_global_rect().end.x, right, 1.0, "右缘对齐设计位")
	assert_lt(view.prompt.get_global_rect().end.y, view.buttons[0].get_global_rect().position.y)
	assert_false(view.prompt.get_global_rect().intersects(view.card.get_global_rect()), "纸条不被遭遇卡压住")
	view.box = func() -> Rect2: return Rect2()
	view._place()
	assert_almost_eq(
		view.buttons[0].global_position.y, SeaEncounterView.CHOICES.position.y * k, 1.0, "没框时回设计位"
	)
	host.submit(Choice.answer(0))
	await wait_process_frames(2)


## 定稿帧 12、21、22：海上的通用文字框是羊皮纸单层框、深墨字；不在海上（港内）照旧深底。
func test_sea_text_box_is_parchment() -> void:
	var sea: Array[bool] = [true]
	box.at_sea = func() -> bool: return sea[0]
	box.present(host.format_text(TextRef.ui("common.no")))
	await wait_process_frames(2)
	assert_true(box._sea_paper(), "海上用羊皮纸")
	assert_eq(box._ink, ParchmentSkin.INK, "深墨字")
	var paper: StyleBox = box._panel.get_theme_stylebox(&"panel")
	box.dismiss()
	sea[0] = false
	box.present(host.format_text(TextRef.ui("common.no")))
	await wait_process_frames(2)
	assert_false(box._sea_paper(), "港内不变")
	assert_ne(box._ink, ParchmentSkin.INK)
	assert_ne(box._panel.get_theme_stylebox(&"panel"), paper)
	box.dismiss()
