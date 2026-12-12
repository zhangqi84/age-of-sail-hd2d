# 羊皮纸账册共用皮肤（用户 2026-11-04 定，切图 ui_hd2d/parchment/）：购买、付钱类界面的面板、按钮和文字样式。
# 数量框是样板，商品列表、带金额确认、造船单件画面复用这里；只管外观，不碰作答。
class_name ParchmentSkin
extends RefCounted

const INK: Color = Color("3b2416")
const MUTED: Color = Color8(110, 76, 44)
const HINT: Color = Color8(66, 40, 22)
const WOOD_TEXT: Color = Color("f0e2c4")
## 纸上的灰项字。
const OFF: Color = Color8(150, 125, 95)
## 羊皮纸按钮禁用态：深墨降透明度。
const DISABLED_ALPHA: float = 0.45
## 纸上的细线。
const LINE: Color = Color8(150, 112, 64)
## 换羊皮纸的列表（用户 2026-11-04 定 B 全改）：买卖、选船、补给等子菜单；设施根菜单保持深底。
const MENUS: PackedStringArray = [
	"market.buy.goods",
	"market.buy.ship",
	"market.sell.goods",
	"market.sell.ship",
	"item_shop.buy",
	"item_shop.sell",
	"shipyard.figurehead",
	"shipyard.material",
	"shipyard.repair.ship",
	"shipyard.sell.ship",
	"shipyard.sell.flagship",
	"shipyard.remodel.ship",
	"shipyard.cargo.ship",
	"shipyard.exchange",
	"fleet.cannon",
	"harbor.supply",
	"guild.country",
	"fortune.mates",
	"pub.crew.ship",
	# A2 城市 09：港内舰船销毁选船表（港内叶子菜单已在纸上）。
	"city.sidebar.scrap.ship",
]
## 面板内边距（1920 像素）：让开四角花饰。
const PAD: Vector2 = Vector2(48, 36)
const BODY: int = 28
const MENU_BOTTOM: float = 36.0
const MENU_MIN: float = 196.0
const RIVET_EDGE: float = 14.0
const BACK_GAP: float = 14.0
## 按钮各状态用的切图；手柄焦点用 hover（美术 #1034）。
const STATES: Array = [
	[&"normal", "normal"],
	[&"hover", "hover"],
	[&"focus", "hover"],
	[&"pressed", "pressed"],
	[&"hover_pressed", "pressed"],
	[&"disabled", "disabled"],
]


## 这个菜单在羊皮纸上时取 paper，否则取 dark。
static func ink(menu_id: StringName, dark: Color, paper: Color = INK) -> Color:
	return paper if String(menu_id) in MENUS else dark


## 列表最后一项与“返回”的间距（用户 11-04：贴在一起了；11-05 深底菜单也留）。scale 为 1280 设计单位倍率。
static func back_gap(scale: float) -> int:
	return roundi(BACK_GAP * scale / 1.5)


## 列表换纸：面板、行字和页脚“返回”；金色选中条沿用。下一次 _begin 时 HdNumberInput.restore 撤掉面板。
static func dress_menu(ui: GameUi, art: ArtResolver, k: float) -> void:
	if String(ui.menu_id) not in MENUS or art == null:
		return
	var style: StyleBoxTexture = panel(art, k)
	# 底边多留一点，翻页铆钉不压“返回”。
	style.content_margin_bottom = MENU_BOTTOM * k
	style.set_meta(&"rivet_edge", RIVET_EDGE * k)
	ui._panel.add_theme_stylebox_override(&"panel", style)
	# 面板切图九宫格四角共 192（1920 像素）：比这矮四角会被压扁。
	ui._panel.custom_minimum_size.y = MENU_MIN * k
	for row: Button in ui._buttons:
		row.add_theme_color_override(&"font_color", INK)
		row.add_theme_color_override(&"font_disabled_color", OFF)
	var back: Button = ui._facility_back
	if is_instance_valid(back) and back.get_parent() != ui._list:
		button(back, art, "step", ceili(BODY * k))
		# 留着带框类型：整行滚动控制器按它跳过，否则会把“返回”当列表行改成靠左。
		back.theme_type_variation = &"HdFramedButton"


static func box(art: ArtResolver, key: String) -> StyleBoxTexture:
	return UiSkin.box(art, StringName("hd2d.parchment." + key))


static func panel(art: ArtResolver, k: float) -> StyleBoxTexture:
	var style: StyleBoxTexture = box(art, "panel")
	style.content_margin_left = PAD.x * k
	style.content_margin_right = PAD.x * k
	style.content_margin_top = PAD.y * k
	style.content_margin_bottom = PAD.y * k
	return style


## kind 为 big、step（木钮，奶油字）或 primary（金钮，深棕字）。切图边距只管九宫格，文字按按钮居中。
static func button(target: Button, art: ArtResolver, kind: String, size: int) -> void:
	target.theme_type_variation = &""
	target.icon = null
	target.alignment = HORIZONTAL_ALIGNMENT_CENTER
	target.autowrap_mode = TextServer.AUTOWRAP_OFF
	target.clip_text = false
	for pair: Array in STATES:
		var state: StringName = pair[0]
		var style: StyleBoxTexture = box(art, "%s.%s" % [kind, pair[1]])
		style.set_content_margin_all(0)
		target.add_theme_stylebox_override(state, style)
	# 用户 11-15：羊皮纸上的按钮（金钮 primary、细框钮 quiet）一律深墨字，禁用时淡墨，不许白字或近白字；
	# 只有木钮（big、step，深木底）用奶油字。
	var paper: bool = kind in ["primary", "quiet"]
	var color: Color = INK if paper else WOOD_TEXT
	for key: StringName in [
		&"font_color",
		&"font_hover_color",
		&"font_focus_color",
		&"font_pressed_color",
		&"font_hover_pressed_color",
	]:
		target.add_theme_color_override(key, color)
	target.add_theme_color_override(
		&"font_disabled_color", Color(INK, DISABLED_ALPHA) if paper else UiSkinHd.DISABLED
	)
	target.add_theme_font_override(&"font", UiSkinHd.font(true))
	target.add_theme_font_size_override(&"font_size", size)


static func text(target: Label, color: Color, size: int, bold: bool = false) -> void:
	target.add_theme_color_override(&"font_color", color)
	target.add_theme_font_override(&"font", UiSkinHd.font(bold))
	target.add_theme_font_size_override(&"font_size", size)


## 贴图按显示尺寸缩好，给滑块这类不随控件拉伸的图标用。
static func icon(art: ArtResolver, key: String, side: float) -> Texture2D:
	var source: Texture2D = art.resolve(StringName("ui:hd2d.parchment." + key), &"shared")
	if source == null or side < 1.0:
		return source
	var image: Image = source.get_image()
	if image == null:
		return source
	if image.is_compressed():
		image.decompress()
	image.resize(roundi(side), roundi(side), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)
