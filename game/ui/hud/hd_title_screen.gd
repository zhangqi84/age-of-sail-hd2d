# HD-2D 标题画面（docs/art/ui-hd2d.md §6.2）：满屏标题插画、游戏名牌匾、右下版本号。
# 牌匾用 logo 图 ui:hd2d.logo.title.<语言>（字已烧进图，按界面语言选简繁）；图未入库时退回文字框。
# 菜单本身仍是 GameUi 的 app.title 菜单，由 HdMenuLayout 按 §6.2 放在画面下方居中。
# 层号 9：在场景之上、界面（10）之下；只在标题阶段显示。
class_name HdTitleScreen
extends CanvasLayer

const LAYER: int = 9
## 标题专用油画（A4 新-01，docs/art/title-opening.md）。
const BACKGROUND: StringName = &"title:menu"
const PLAQUE: Rect2 = Rect2(668, 24, 584, 232)
## 版本号右下角，右对齐到 x 1840、底边 1048（1920×1080）。
const VERSION_END: Vector2 = Vector2(1840, 1048)
const NAME_SIZE: float = 48.0
## logo 旧图 900×344（木牌）：A4 新-01 定稿帧里宽约 850（1920 设计值），横向居中、上边与牌匾位齐。
const LOGO: Vector2 = Vector2(850, 325)
## 标题标志新定稿为通栏横向卷轴（美术 11-19，nk2-art-packs/wip/title_logo/placement.json）：
## 成品图 1804×582（带右下投影）按 1600×516 显示（1920 设计值），贴顶、水平居中，左上 (168, 0)；
## 卷轴本体 (192, 4) 1536×462，下沿让开菜单面板顶（约 y 640），右端 x 1728 让开齿轮钮（x≥1815）。
## 新图 12 月初才入库（同一 id 替换旧图），所以按贴图宽高比判断：宽高比达到 SCROLL_ASPECT 才用通栏布局，
## 否则保持木牌布局，避免旧图被拉成通栏。
const SCROLL_LOGO: Vector2 = Vector2(1600, 516)
const SCROLL_LOGO_TOP: float = 0.0
## 旧木牌 900/344≈2.62，新卷轴 1804/582≈3.10，取中间值。
const SCROLL_ASPECT: float = 2.9
## RC-020：卷轴本体（含两端轴头）下沿在显示框里的位置，1920 设计值（见上：本体 (192, 4) 1536×462）。
const SCROLL_BODY_BOTTOM: float = 466.0
## RC-020：标题上弹的确认框与卷轴下沿、底部按键提示条之间留的间距（1920 设计值）。
const DIALOG_GAP: float = 32.0
## A4 结-13：主线结局回标题的短讯卡（1920 设计值，标题菜单右侧）。
const NOTICE: Rect2 = Rect2(1324, 822, 552, 92)
const NOTICE_SEAL: float = 60.0
const NOTICE_SIZE: int = 24

var background: TextureRect
var plaque: PanelContainer
var game_name: Label
var version: Label
var logo: TextureRect
## 结局前存过档回到标题时的那张短讯卡；离开标题画面就收起。
var notice: PanelContainer
## 左下操作提示条（A4 新-01）：只在标题菜单时显示。
var key_hints: HdKeyHints
var _plaque_shown: bool = true
var _art: ArtResolver
var _notice_text: Label
var _notice_seal: TextureRect


func _ready() -> void:
	layer = LAYER
	HdConfirmLayout.keep_clear = dialog_zone
	HdMenuLayout.title_span = menu_span
	background = TextureRect.new()
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	plaque = PanelContainer.new()
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plaque)
	game_name = Label.new()
	game_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	game_name.add_theme_color_override(&"font_color", UiSkinHd.TITLE)
	plaque.add_child(game_name)
	logo = TextureRect.new()
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.hide()
	add_child(logo)
	version = Label.new()
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	version.add_theme_color_override(&"font_color", UiSkinHd.SECONDARY)
	version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	version.text = "v" + str(ProjectSettings.get_setting("application/config/version", ""))
	add_child(version)
	_build_notice()
	visibility_changed.connect(
		func() -> void:
			if not visible:
				clear_notice()
	)
	key_hints = HdKeyHints.new()
	key_hints.min_width = 0.0
	key_hints.steady = true
	key_hints.follows_input = true
	add_child(key_hints)
	UiScale.listen(_layout)
	hide()


func set_art(art: ArtResolver) -> void:
	_art = art
	background.texture = art.resolve(BACKGROUND, &"shared") as Texture2D
	plaque.add_theme_stylebox_override(&"panel", UiSkinHd.panel(art))
	key_hints.set_art(art)
	_apply_logo()
	_layout()


## 按界面语言取 logo；切换语言时由宿主再调一次 set_art 或本方法。
func _apply_logo() -> void:
	var key: StringName = StringName("ui:hd2d.logo.title." + String(UiSkinHd.locale).to_lower())
	var texture: Texture2D = _art.resolve(key, &"shared") as Texture2D if _art != null else null
	logo.texture = texture
	show_plaque(_plaque_shown)


## 当前 logo 图是否为通栏卷轴（按宽高比，见 SCROLL_ASPECT）。
static func is_scroll_logo(texture: Texture2D) -> bool:
	return texture != null and texture.get_width() >= texture.get_height() * SCROLL_ASPECT


## 新卷轴图：拉伸到 1600×516 框、线性过滤、贴顶居中；旧木牌图：原布局（850×325 框内等比居中，上边与牌匾齐）。
## RC-020（主导 12-04 定方案 A，待用户看图）：标志与背景插画一样只随窗口缩放，不随界面倍率放大；
## 否则 125%、150% 下卷轴、确认框、左下提示条竖向放不下，必压一样。传入的 k 不用，按 logo_scale() 取。
func _layout_logo(safe: Rect2, _k: float) -> void:
	var k: float = logo_scale()
	if is_scroll_logo(logo.texture):
		logo.stretch_mode = TextureRect.STRETCH_SCALE
		logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		logo.size = SCROLL_LOGO * k
		logo.position = Vector2(
			safe.get_center().x - logo.size.x * 0.5, safe.position.y + SCROLL_LOGO_TOP * k
		)
		return
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
	logo.size = LOGO * k
	logo.position = Vector2(
		safe.get_center().x - logo.size.x * 0.5, safe.position.y + PLAQUE.position.y * k
	)


## 标志的缩放：只看窗口（UiScale.viewport_factor），1920×1080 时为 1。
static func logo_scale() -> float:
	return UiScale.viewport_factor / 1.5


## RC-020（用户看图：“结束游戏吗？”压住标志）：标题标志显示时，确认框只能放在这块区域里——
## 卷轴（含轴头）下沿再留 DIALOG_GAP，到左下按键提示条上沿再留 DIALOG_GAP（全局坐标）。
## 标志没显示（读档等子画面、离开标题）时返回空区，确认框照常居中。
func dialog_zone() -> Rect2:
	if not visible or not (logo.visible or plaque.visible):
		return Rect2()
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	# 间距与标志同一缩放（只随窗口），150% 倍率下也放得下。
	var k: float = logo_scale()
	var mark: float = plaque.position.y + plaque.size.y
	if logo.visible:
		mark = logo.position.y + logo.size.y
		if is_scroll_logo(logo.texture):
			mark = logo.position.y + SCROLL_BODY_BOTTOM * k
	var top: float = mark + DIALOG_GAP * k
	var bottom: float = safe.end.y
	if key_hints.visible:
		bottom = minf(bottom, key_hints.get_global_rect().position.y - DIALOG_GAP * k)
	return Rect2(safe.position.x, top, safe.size.x, maxf(0.0, bottom - top))


## RC-020：标题菜单竖向可放的范围 Vector2(上沿, 下沿)（全局坐标）。上沿同确认框（卷轴下沿＋间距）；
## 下沿为屏幕下沿－间距，菜单与左下提示条或右下版本号横向相交时改到它们上沿－间距。标志没显示时返回零。
func menu_span(panel: Rect2) -> Vector2:
	var zone: Rect2 = dialog_zone()
	if zone.position == Vector2.ZERO and zone.size == Vector2.ZERO:
		return Vector2.ZERO
	var k: float = logo_scale()
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var bottom: float = safe.end.y - DIALOG_GAP * k
	# 标题菜单最后水平居中（HdMenuLayout.hold_right），排版这一刻的 x 还没定，按居中后的横向范围比。
	var left: float = safe.get_center().x - panel.size.x * 0.5
	var right: float = left + panel.size.x
	for corner: Control in [key_hints, version]:
		if not corner.visible:
			continue
		var rect: Rect2 = corner.get_global_rect()
		if rect.position.x < right and left < rect.end.x:
			bottom = minf(bottom, rect.position.y - DIALOG_GAP * k)
	return Vector2(zone.position.y, bottom)


func _exit_tree() -> void:
	if HdConfirmLayout.keep_clear == Callable(self, &"dialog_zone"):
		HdConfirmLayout.keep_clear = Callable()
	if HdMenuLayout.title_span == Callable(self, &"menu_span"):
		HdMenuLayout.title_span = Callable()


## 游戏名牌匾（logo 图，或无图时的文字框）只在标题菜单时显示，读档等子画面收起。
func show_plaque(shown: bool) -> void:
	_plaque_shown = shown
	logo.visible = shown and logo.texture != null
	plaque.visible = shown and logo.texture == null
	key_hints.visible = shown and not key_hints.items().is_empty()


## A4 结-13：标题菜单右侧出一张羊皮纸短讯卡（红蜡封＋一句话），停在标题画面直到离开。
func show_notice(text: String) -> void:
	_notice_text.text = text
	notice.visible = not text.is_empty()
	_layout()


func clear_notice() -> void:
	if is_instance_valid(notice):
		notice.hide()
		_notice_text.text = ""


func _build_notice() -> void:
	notice = PanelContainer.new()
	notice.name = "TitleNotice"
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice.hide()
	add_child(notice)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice.add_child(row)
	_notice_seal = TextureRect.new()
	_notice_seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_notice_seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_notice_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_notice_seal)
	_notice_text = Label.new()
	_notice_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notice_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_notice_text)


func _layout_notice(safe: Rect2, k: float) -> void:
	if _art != null:
		notice.add_theme_stylebox_override(&"panel", HdWidgets.panel_style(_art, &"s", k))
		_notice_seal.texture = UiSkinHd.texture(_art, "notice.seal.loot")
	_notice_seal.custom_minimum_size = Vector2.ONE * NOTICE_SEAL * k
	(_notice_seal.get_parent() as HBoxContainer).add_theme_constant_override(
		&"separation", roundi(16 * k)
	)
	ParchmentSkin.text(_notice_text, ParchmentSkin.INK, TextFit.font_size(NOTICE_SIZE, k))
	notice.custom_minimum_size = NOTICE.size * k
	notice.reset_size()
	notice.position = Vector2(
		safe.end.x - (1920.0 - NOTICE.end.x) * k - notice.size.x,
		safe.position.y + NOTICE.position.y * k
	)


## 游戏名与提示条文字（界面语言变了由宿主再调）。
func set_texts(labeler: Callable) -> void:
	game_name.text = labeler.call(TextRef.ui("menu.app.title"))
	var select: String = labeler.call(TextRef.ui("hud.hint.select"))
	var confirm: String = labeler.call(TextRef.ui("hud.hint.confirm"))
	var click: String = labeler.call(TextRef.ui("hud.hint.left_click"))
	(
		key_hints
		. show_hints(
			{
				&"mouse": [["enter", "Enter", confirm], ["mouse_left", click, select]],
				&"keyboard": [["", "↑↓", select], ["enter", "Enter", confirm]],
				&"controller": [["", "↑↓", select], ["a", "A", confirm]],
			}
		)
	)
	show_plaque(_plaque_shown)
	_layout()


func _layout() -> void:
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var k: float = UiScale.factor / 1.5
	background.position = Vector2.ZERO
	background.size = viewport
	# 牌匾横向居中、贴上边（§5.4）。
	plaque.size = PLAQUE.size * k
	plaque.position = Vector2(
		safe.get_center().x - plaque.size.x * 0.5, safe.position.y + PLAQUE.position.y * k
	)
	_layout_logo(safe, k)
	game_name.add_theme_font_override(&"font", UiSkinHd.font(true))
	game_name.add_theme_font_size_override(&"font_size", ceili(NAME_SIZE * UiScale.factor))
	version.add_theme_font_override(&"font", UiSkinHd.font())
	version.add_theme_font_size_override(
		&"font_size", ceili(UiSkinHd.SECONDARY_SIZE * UiScale.factor)
	)
	_layout_notice(safe, k)
	key_hints.fit_left(safe, k, safe.position.x + 30.0 * k)
	version.reset_size()
	version.position = (
		safe.end - (Vector2(1920, 1080) - VERSION_END) * k - version.get_combined_minimum_size()
	)
