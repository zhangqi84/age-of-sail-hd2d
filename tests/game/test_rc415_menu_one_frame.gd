# 验收：无（RC-415 界面回归；宽度跟面板的菜单打开后一帧排定，不再逐帧变宽）
# 出处：线 5 查海战“情报”悬停间歇失败时发现菜单行宽逐帧变（277→281）；线 4 打点：HdMenuLayout.fit 每次排版把整列
# 透明占位图标装回，HdMenuCenter 居中时又撤掉，装回那刻行的最小宽多出图标位、把面板撑宽，再按新宽补边，
# 海战情报 336→353 像素约 11 帧。修法：fit 里同步撤掉整列透明占位，面板停在版式宽度（海上锚定宽 336）。
extends HdReleaseTest

const SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720)]
## 海上锚定区（GameUiCoordinator 海上阶段同值）。
const SEA_ANCHOR: Rect2 = Rect2(222, 176, 336, 652)
const KEYS: Array[String] = [
	"common.confirm",
	"common.back",
	"common.yes",
	"common.no",
	"battle.hud.spoils.cargo_ship",
	"battle.hud.spoils.cargo_item",
	"common.confirm",
]

var canvas: SubViewport
var ui: GameUi
var box: GameTextBox
var coordinator: GameUiCoordinator
var _anchor: Rect2
var _hide_back: bool
var _bottom_align: bool


func before_each() -> void:
	await super.before_each()
	_anchor = HdMenuLayout.anchor
	_hide_back = HdMenuLayout.hide_back
	_bottom_align = HdMenuLayout.bottom_align


func after_each() -> void:
	if is_instance_valid(canvas):
		ui.release_for_quit()
		box.release_for_quit()
		canvas.queue_free()
	HdMenuLayout.anchor = _anchor
	HdMenuLayout.hide_back = _hide_back
	HdMenuLayout.bottom_align = _bottom_align
	await super.after_each()


func _stage(pixels: Vector2i) -> void:
	canvas = SubViewport.new()
	canvas.size = pixels
	add_child(canvas)
	ui = GameUi.new()
	box = GameTextBox.new()
	coordinator = GameUiCoordinator.new()
	canvas.add_child(ui)
	canvas.add_child(box)
	canvas.add_child(coordinator)
	coordinator.set_process(false)
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.configure(
		ui, box, store, store.load_settings(), CityFixture.package(), ArtResolver.new()
	)
	UiScale.configure(1.0, 100, Vector2(pixels))
	HdMenuLayout.anchor = SEA_ANCHOR
	HdMenuLayout.hide_back = true
	HdMenuLayout.bottom_align = false
	for frame: int in 2:
		await get_tree().process_frame


func _rects() -> Array[Rect2]:
	var choice: HdChoiceView = A3Screens.of(ui).choice
	var rects: Array[Rect2] = [choice._panel.get_global_rect()]
	for button: Button in choice.rows():
		rects.append(button.get_global_rect())
	return rects


func _open(id: StringName) -> void:
	var menu: MenuSpec = MenuSpec.make(id)
	for index: int in KEYS.size():
		menu.options.append(MenuOption.make(index, TextRef.ui(KEYS[index])))
	ui.choose(menu)


func _check(pixels: Vector2i, id: StringName) -> void:
	await _stage(pixels)
	_open(id)
	await get_tree().process_frame
	var choice: HdChoiceView = A3Screens.of(ui).choice
	assert_true(choice.visible, "海战情报由纸面选择菜单接管")
	var first: Array[Rect2] = _rects()
	assert_eq(first.size(), KEYS.size() + 1, "前提：面板与各行都在")
	for frame: int in 11:
		await get_tree().process_frame
	var label: String = "%s %s" % [pixels, id]
	assert_eq(_rects(), first, label + "：第 1 帧与第 12 帧面板、各行矩形相同")
	assert_true(choice.rows().all(func(b: Button) -> bool: return b.icon == null), "整列透明占位已撤")
	# 12-12 审查稿 18、10 已从海上锚点移出，仍要求在首帧定宽。
	var design: float = 610 if id == &"combat.information" else 1296
	var expected: float = design * UiScale.factor / 1.5
	assert_almost_eq(choice._panel.size.x, expected, 1.0, label + "：停在版式宽度，不被撑宽")


func test_combat_information_settles_in_one_frame_1920() -> void:
	await _check(SIZES[0], &"combat.information")


func test_combat_information_settles_in_one_frame_1280() -> void:
	await _check(SIZES[1], &"combat.information")


func test_combat_submenu_settles_in_one_frame() -> void:
	await _check(SIZES[0], &"combat.information.people")
