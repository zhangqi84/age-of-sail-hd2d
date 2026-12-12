# 验收：无（规划 C3 统一版式规则，B 组：海战标签放不下的处理；现代化界面）
# 敌舰栏船名放不下按比例缩字（不低于 16 像素）、三条不挪；舰队卡全名省略并在整张卡上挂完整提示，点击照旧。
extends GutTest

const WINDOWS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
const LONG: String = "国国国国国国国"

var _window: Vector2i
var _text: TextService


func before_each() -> void:
	GameInputActions.register()
	_window = get_window().size


func after_each() -> void:
	get_window().size = _window
	UiScale.configure(1.0, 100)


func _hud(window: Vector2i) -> HdBattleHud:
	get_window().size = window
	UiScale.configure(1.0, 100, Vector2(window))
	await wait_process_frames(2)
	var theme: Theme = Theme.new()
	UiSkin.apply(theme, ArtResolver.new())
	var hud: HdBattleHud = HdBattleHud.new()
	add_child_autofree(hud)
	hud.setup(ArtResolver.new(), theme, _label, 5)
	return hud


func _label(ref: TextRef) -> String:
	if _text == null:
		var raw: Dictionary = JSON.parse_string(
			PackFiles.read_text("res://content/text/ui/zh_hans.json")
		)
		_text = TextService.new()
		_text._packages = {"zh_Hans": raw["entries"]}
	return _text.plain(ref)


func _unit(ship: String, captain: String = "") -> CombatHudUnit:
	var unit: CombatHudUnit = CombatHudUnit.new()
	unit.display_name = ship
	unit.captain_name = captain
	unit.durability = 30
	unit.max_durability = 80
	return unit


func _show(hud: HdBattleHud, ship: String) -> void:
	var state: BattleHudState = BattleHudState.new()
	state.own = _unit(ship)
	state.enemy = _unit(ship)
	hud.show_state(state)
	await wait_process_frames(3)


func test_enemy_name_shrinks_to_fit_and_keeps_bars() -> void:
	for window: Vector2i in WINDOWS:
		var hud: HdBattleHud = await _hud(window)
		await _show(hud, "黑鹰号")
		var name_label: Label = hud.enemy_panel.name_label
		var base: int = name_label.get_theme_font_size(&"font_size")
		var bar: Vector2 = hud.enemy_panel.bars[0].global_position
		var box: Rect2 = hud.enemy_panel.get_global_rect()
		await _show(hud, LONG)
		var small: int = name_label.get_theme_font_size(&"font_size")
		assert_lt(small, base, "%s 长名缩字" % window)
		assert_gte(small, 16, "%s 不低于 16 像素" % window)
		assert_false(TextFit.overflows(name_label), "%s 缩完放得下" % window)
		assert_eq(name_label.text, "敌舰 " + LONG)
		assert_eq(hud.enemy_panel.bars[0].global_position, bar, "%s 三条不挪" % window)
		assert_eq(hud.enemy_panel.get_global_rect(), box, "%s 栏不变大" % window)
		var own: int = hud.own_panel.name_label.get_theme_font_size(&"font_size")
		assert_eq(own, base, "%s 我方栏放得下，不缩" % window)
		await _show(hud, "黑鹰号")
		assert_eq(name_label.get_theme_font_size(&"font_size"), base, "%s 换回短名恢复原字号" % window)


func test_target_card_names_keep_design_size_when_they_fit() -> void:
	for window: Vector2i in WINDOWS:
		var hud: HdBattleHud = await _hud(window)
		var state: BattleHudState = BattleHudState.new()
		state.enemy = _unit(LONG, "弗朗西斯科·阿尔瓦雷斯")
		state.pick_attacking = true
		state.pick_action = 1
		hud.show_state(state)
		await wait_process_frames(3)
		var card: HdBattleTargetCard = hud.target_card
		var k: float = UiScale.factor / 1.5
		assert_almost_eq(
			card.get_global_rect().end.y,
			hud.enemy_panel.get_rect().end.y,
			1.0,
			"%s 第一次打开：卡底与敌舰栏底对齐，不往下掉" % window
		)
		assert_eq(
			card.name_label.get_theme_font_size(&"font_size"),
			ceili(HdBattleTargetCard.NAME_SIZE * k)
		)
		assert_eq(
			card.captain_label.get_theme_font_size(&"font_size"),
			ceili(HdBattleTargetCard.CAPTAIN_SIZE * k)
		)


func test_fleet_card_ellipsis_tooltip_and_click() -> void:
	for window: Vector2i in WINDOWS:
		var hud: HdBattleHud = await _hud(window)
		hud.show_state(BattleHudState.new())
		var entries: Array[Dictionary] = []
		for person: String in ["卡洛西亚·阿尔瓦雷斯", "若昂·法雷尔"]:
			entries.append({"name": person, "count": "10 艘", "side": "敌方", "ally": false})
		var picked: Array[int] = []
		hud.fleet_list.show_list("舰队", entries)
		await wait_process_frames(3)
		var card: Button = hud.fleet_list.cards[0]
		assert_eq(card.tooltip_text, "卡洛西亚·阿尔瓦雷斯", "%s 放不下：整张卡挂全名" % window)
		assert_eq(hud.fleet_list.cards[1].tooltip_text, "", "%s 放得下不挂" % window)
		assert_eq(card.size.x, ceilf(HdBattleFleetList.CARD.x * UiScale.factor / 1.5), "卡宽不变")
		for node: Node in card.find_children("*", "Label", true, false):
			var line: Label = node as Label
			assert_eq(line.mouse_filter, Control.MOUSE_FILTER_IGNORE, "标签不接鼠标")
			if line.text == "卡洛西亚·阿尔瓦雷斯":
				assert_eq(line.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS)
				var at: Vector2 = line.get_global_rect().get_center()
				var hit: Control = await RealInput.hovered(get_tree(), get_viewport(), at)
				assert_eq(hit, card, "%s 名字上悬停的是整张卡" % window)
		card.pressed.connect(func() -> void: picked.append(0))
		assert_true(await RealInput.click_control(get_tree(), card))
		assert_eq(picked, [0] as Array[int], "%s 真实点击照旧" % window)
		hud.fleet_list.close()
