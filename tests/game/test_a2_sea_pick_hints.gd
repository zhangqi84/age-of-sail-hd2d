# 验收：无（A2 海上定稿帧 09、15：选格时底边的提示条；用户 2026-11-11 选定 B 版）
# 海上选格（登陆选点、侦察选格、任意点航行选目的地）期间，底边亮一条提示：开头一句说要选什么，
# 后面按设备给确认、返回；条放在舰队栏右边、不淡出，选完就收。平时海上不亮提示条。
extends GutTest

var _hud: GameHud
var _size: Vector2i


func before_each() -> void:
	_size = get_tree().root.size
	GameInputActions.ensure()
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), ArtResolver.new())
	_hud.set_labels(["情报", "人事", "指令", "航海"] as Array[String], true)
	_hud.set_goal(_word, null)
	await _resize(Vector2i(1920, 1080))
	_hud.set_phase(GameFlow.Phase.SEA)
	await wait_process_frames(2)


func after_each() -> void:
	get_tree().root.size = _size
	UiScale.configure(1.0, 100)
	await wait_process_frames(1)


func test_strip_shows_while_picking_and_hides_after() -> void:
	var hints: HdKeyHints = _hud.key_hints
	assert_false(hints.visible, "平时海上不亮提示条")
	_hud.set_sea_pick(&"voyage.landing")
	assert_true(hints.visible, "选格时亮起")
	assert_true(hints.steady, "选格期间不淡出")
	var items: Array = hints.items()
	assert_eq(items.size(), 2, "鼠标：一句话加“右键 返回”")
	assert_eq(str(items[0][2]), "ui:hud.hint.pick.landing")
	assert_eq(str(items[1][1]), "ui:preferences.hint.right_click")
	assert_eq(str(items[1][2]), "ui:preferences.hint.back")
	assert_eq(hints.find_children("Keycap", "", true, false).size(), 1, "开头那句不带键帽")
	_hud.set_sea_pick(&"")
	assert_false(hints.visible, "选完收起")
	assert_false(hints.steady)


func test_each_pick_has_its_own_line_and_device_keys() -> void:
	var hints: HdKeyHints = _hud.key_hints
	var tails: Dictionary = {
		&"voyage.landing": "landing", &"voyage.scout": "scout", &"voyage.destination": "destination"
	}
	for id: StringName in tails:
		_hud.set_sea_pick(id)
		assert_eq(str(hints.items()[0][2]), "ui:hud.hint.pick." + str(tails[id]))
	_hud.set_device(&"keyboard")
	assert_eq(_caps(hints), ["enter", "esc"], "键盘：Enter 确认、Esc 返回")
	_hud.set_device(&"controller")
	assert_eq(_caps(hints), ["a", "b"], "手柄：A 确认、B 返回")
	_hud.set_sea_pick(&"voyage.scout.panel")
	assert_false(hints.visible, "不是选格的项不亮")


## 条在舰队栏右边、贴底，不出安全区；两档尺寸都成立。
func test_strip_sits_right_of_fleet_bar() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		await _resize(size)
		_hud.set_sea_pick(&"")
		_hud.set_sea_pick(&"voyage.scout")
		await wait_process_frames(1)
		var strip: Rect2 = _hud.key_hints.get_global_rect()
		var bar: Rect2 = _hud.fleet_bar.get_global_rect()
		assert_gt(strip.position.x, bar.end.x, "%s：不压舰队栏" % size)
		assert_lte(strip.end.x, float(size.x), "%s：不出右缘" % size)
		assert_almost_eq(
			strip.end.y, bar.end.y - roundf(20. * UiScale.factor / 1.5), 1., "%s：保留提示条原底距" % size
		)
		assert_lte(strip.end.y, float(size.y))
		assert_has(_hud.occupied_rects(), strip, "算进占用区")


func _caps(hints: HdKeyHints) -> Array:
	var keys: Array = []
	for item: Array in hints.items():
		if not str(item[0]).is_empty():
			keys.append(str(item[0]))
	return keys


func _resize(size: Vector2i) -> void:
	UiScale.configure(1.0, 100, Vector2(size))
	get_tree().root.size = size
	await wait_process_frames(2)
	_hud._layout()


func _word(ref: TextRef) -> String:
	return String(ref.id)
