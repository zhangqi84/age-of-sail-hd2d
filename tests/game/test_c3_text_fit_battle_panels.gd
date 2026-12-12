# 验收：无（规划 C3 统一版式规则：海战 HUD 与指令、道具、信号、撤退子面板改走 TextFit；现代化界面）
# 目标（主导 12-07）：100% 下画面不变；125%、150% 与窄窗（4:3）下文字不溢出、不截断，部件不出窗口。
# 改前盘点（服务器无头探针）：100%～150% 道具长名把“×数量”挤出行外；150% 战况条伸出窗口右缘、命令与道具面板
# 的“返回”掉出窗口下缘、信号面板伸出右缘。这里按三种窗口 × 三档倍率逐一核对；信号面板另核与舰栏、指令框、
# 风向标、短讯两两不相交，字号不小于 100% 档（主导 12-07）。
extends GutTest

const WINDOWS: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1440, 1080)]
const PERCENTS: Array[int] = [100, 125, 150]
const LONG_ITEM: String = "亚历山大大帝之剑"
const LONG_MESSAGE: String = "敌舰 卡洛西亚·阿尔瓦雷斯的黑鹰号 受到炮击与接舷夹攻，耐久下降 12，水手减少 30"

var _window: Vector2i
var _text: TextService


func before_each() -> void:
	GameInputActions.register()
	_window = get_window().size


func after_each() -> void:
	get_window().size = _window
	UiScale.configure(1.0, 100)


func _label(ref: TextRef) -> String:
	if _text == null:
		var raw: Dictionary = JSON.parse_string(
			PackFiles.read_text("res://content/text/ui/zh_hans.json")
		)
		_text = TextService.new()
		_text._packages = {"zh_Hans": raw["entries"]}
	return _text.plain(ref)


func _hud(window: Vector2i, percent: int) -> HdBattleHud:
	get_window().size = window
	UiScale.configure(1.0, percent, Vector2(window))
	await wait_process_frames(2)
	var theme: Theme = Theme.new()
	UiSkin.apply(theme, ArtResolver.new())
	var hud: HdBattleHud = HdBattleHud.new()
	add_child_autofree(hud)
	hud.setup(ArtResolver.new(), theme, _label, 5)
	return hud


func _state(message: String) -> BattleHudState:
	var state: BattleHudState = BattleHudState.new()
	state.message = message
	return state


func _screen() -> Rect2:
	return Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(1.0)


## 面板里每个有字的可见标签、按钮：整个在窗口里、在面板里，单行字不比自己宽。
func _assert_inside(panel: Control, tag: String) -> void:
	var box: Rect2 = panel.get_global_rect().grow(1.0)
	assert_true(_screen().encloses(box), "%s 面板 %s 在窗口里" % [tag, box])
	for node: Node in panel.find_children("*", "Control", true, false):
		var control: Control = node as Control
		var text: String = ""
		if control is Label:
			text = (control as Label).text
		elif control is Button:
			text = (control as Button).text
		if text.is_empty() or not control.is_visible_in_tree():
			continue
		var rect: Rect2 = control.get_global_rect()
		assert_true(box.encloses(rect), "%s「%s」%s 在面板里" % [tag, text, rect])
		if control is Label:
			var label: Label = control as Label
			var shrunk: bool = label.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
			assert_true(not TextFit.overflows(label) or shrunk, "%s「%s」放得下或已省略" % [tag, text])


func test_message_strip_stays_on_screen() -> void:
	for window: Vector2i in WINDOWS:
		for percent: int in PERCENTS:
			var tag: String = "%s@%d" % [window, percent]
			var hud: HdBattleHud = await _hud(window, percent)
			hud.show_state(_state("敌舰 黑鹰号 受到炮击，耐久下降 12"))
			await wait_process_frames(3)
			var strip: Label = hud.message
			var k: float = UiScale.factor / 1.5
			assert_true(_screen().encloses(strip.get_global_rect()), "%s 战况条在窗口里" % tag)
			var base: int = ceili(UiSkinHd.MENU_SIZE * 1.5 * k)
			assert_eq(strip.get_theme_font_size(&"font_size"), base, "%s 短句不缩字" % tag)
			if percent == 100:
				var design: Vector2 = HdBattleHud.MESSAGE.position * k
				assert_eq(strip.position, design, "%s 100%% 位置不变" % tag)
				assert_eq(strip.size, HdBattleHud.MESSAGE.size * k, "%s 100%% 宽度不变" % tag)
			hud.show_state(_state(LONG_MESSAGE))
			await wait_process_frames(3)
			var size: int = strip.get_theme_font_size(&"font_size")
			assert_lte(size, base, "%s 长句缩字" % tag)
			assert_gte(size, 16, "%s 不低于 16 像素" % tag)
			var ellipsis: bool = strip.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
			assert_true(not TextFit.overflows(strip) or ellipsis, "%s 放不下时加省略号" % tag)
			assert_eq(strip.text, LONG_MESSAGE, "%s 文字本身不改" % tag)


func test_orders_panel_fits_every_size() -> void:
	for window: Vector2i in WINDOWS:
		for percent: int in PERCENTS:
			var tag: String = "%s@%d" % [window, percent]
			var hud: HdBattleHud = await _hud(window, percent)
			hud.show_state(_state(""))
			var lines: Array[PackedStringArray] = [
				PackedStringArray(["策略", "全力攻击"]),
				PackedStringArray(["战术", "接舷优先"]),
				PackedStringArray(["对象", "锁定 10号舰"]),
			]
			hud.orders.set_done_text("完成", "返回")
			hud.orders.show_orders("命令·10号舰", lines)
			await wait_process_frames(3)
			_assert_inside(hud.orders.panel, tag + " 命令")
			if percent == 100 and window == Vector2i(1920, 1080):
				assert_eq(hud.orders._k, hud.orders._host_k, "%s 放得下：不缩" % tag)


func test_items_panel_fits_and_long_name_keeps_count() -> void:
	for window: Vector2i in WINDOWS:
		for percent: int in PERCENTS:
			var tag: String = "%s@%d" % [window, percent]
			var hud: HdBattleHud = await _hud(window, percent)
			hud.show_state(_state(""))
			var entries: Array[Dictionary] = []
			for name: String in ["火药桶", LONG_ITEM, "圣乔治的护身符", "望远镜"]:
				entries.append({"name": name, "count": 3, "icon": null, "enabled": name != "望远镜"})
			hud.items.show_items("道具", entries, "灰色：海战中不能用", "返回")
			await wait_process_frames(3)
			_assert_inside(hud.items.panel, tag + " 道具")
			var row: Button = hud.items.rows[1]
			var line: HBoxContainer = row.get_child(0) as HBoxContainer
			var count: Label = line.get_child(2) as Label
			assert_true(
				row.get_global_rect().grow(1.0).encloses(count.get_global_rect()),
				"%s 长名那一行“×3”留在行内" % tag
			)
			var name_label: Label = line.get_child(1) as Label
			assert_eq(name_label.text, LONG_ITEM, "%s 道具名不改" % tag)
			assert_gte(name_label.get_theme_font_size(&"font_size"), 16, "%s 缩字不低于 16 像素" % tag)


## 主导 12-07：舰栏右侧放不下（150%）时整块上移到舰栏之上、保持原大小；与舰栏、指令框、风向标、短讯两两不相交；
## 面板缩放不低于 100% 档字号；短讯始终按界面倍率；100% 下位置不变。
func test_signals_panel_avoids_hud_parts() -> void:
	var texts: Array[String] = ["信号", "撤离", "队形", "姿态", "开", "关", "集结", "分散", "攻势", "守势", "对全舰队生效"]
	for window: Vector2i in WINDOWS:
		for percent: int in PERCENTS:
			var tag: String = "%s@%d" % [window, percent]
			var hud: HdBattleHud = await _hud(window, percent)
			var state: BattleHudState = _state("")
			state.own = CombatHudUnit.new()
			state.own.display_name = "轻木帆船"
			state.menu = _command_menu()
			hud.show_state(state)
			hud.signals.show_panel(texts, [false, true, false])
			hud.signals.show_toast("已下达信号：集结")
			await wait_process_frames(3)
			var k: float = UiScale.factor / 1.5
			var box: Rect2 = hud.signals.panel.get_global_rect()
			_assert_inside(hud.signals.panel, tag + " 信号")
			var own: Rect2 = hud.own_panel.get_global_rect()
			var parts: Dictionary = {
				"我方舰栏": own,
				"指令框": hud.command_panel.get_global_rect(),
				"风向标": HdBattleHud.compass_box(own, k),
				"短讯": hud.signals.toast.get_global_rect(),
			}
			for name: String in parts:
				var other: Rect2 = parts[name]
				assert_false(box.intersects(other), "%s 信号面板 %s 不压%s %s" % [tag, box, name, other])
			assert_false(
				hud.signals.title.get_global_rect().intersects(hud.command_panel.get_global_rect()),
				"%s 标题牌不压指令框" % tag
			)
			var lowest: float = k / UiScale.user_factor
			assert_gte(hud.signals._k, lowest - 0.001, "%s 字号不小于 100%% 档" % tag)
			assert_eq(
				hud.signals.toast.get_theme_font_size(&"font_size"),
				ceili(HdBattleSignals.TOAST_TEXT * k),
				"%s 短讯按界面倍率" % tag
			)
			if percent == 100:
				var left: float = HdBattleSignals.PANEL_LEFT * k
				assert_almost_eq(box.position.x, left, 0.01, "%s 100%% 位置不变" % tag)
				assert_eq(hud.signals._k, k, "%s 100%% 不缩" % tag)


func _command_menu() -> CombatHudMenu:
	var menu: CombatHudMenu = CombatHudMenu.new()
	menu.id = &"combat.command"
	for action: String in [
		"move", "attack", "information", "signal", "orders", "wait", "item", "retreat"
	]:
		var option: CombatHudOption = CombatHudOption.new()
		option.action = StringName(action)
		option.text = _label(TextRef.ui("battle.hud.action." + action))
		menu.options.append(option)
	return menu
