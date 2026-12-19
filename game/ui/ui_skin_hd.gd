# HD-2D 界面皮肤（B 深色木框黄铜，docs/art/ui-hd2d.md）：由 UiSkin.apply 调用。
# 切图按 2560×1440 绘制（1 设计单位 = 2 源像素），经 UiSkin 线性缩放；文字全部由引擎渲染。
# 选中项一律金色选中条加深棕字，箭头在条右端外侧指向左（§1.3）。
class_name UiSkinHd
extends RefCounted

const CREAM: Color = Color("f0e2c4")
const SECONDARY: Color = Color("beac8c")
const TITLE: Color = Color("e8c478")
const SELECTED: Color = Color("3b2416")
const DISABLED: Color = Color("968a74")
const WARNING: Color = Color("e06850")
const ROW_LINE: Color = Color("2b241d")
## 字号（1280 设计单位，§3）。
const MENU_SIZE: float = 20.0
const TITLE_SIZE: float = 24.0
const TOPBAR_SIZE: float = 20.0
const SECONDARY_SIZE: float = 16.0
const DIALOG_SIZE: float = 20.0
## 金色三角的填色与描边（取选中条中段与边框色）；选中行已不画，主角介绍卡翻页箭头还在用。
const TRIANGLE_FILL: Color = Color("cd9d47")
const TRIANGLE_EDGE: Color = Color("78501a")
## 列表行左内边距 24（1920 像素）= 16 设计单位；上下边距小于行距余量，行高由设施行距决定（§6）。
const ROW_PADDING: Vector4 = Vector4(16, 0, 12, 0)
## 行首、标题栏的图标位（§4.2，图标下一批交付）：24 设计单位见方，与文字间隔 8。
const ICON: float = 24.0
const ICON_GAP: float = 8.0
## 名字与靠右附注之间至少留的空（设计单位）。
const NOTE_GAP: float = 24.0
## 底部按钮行：按钮间距与最小宽度（1920 像素）；高度按 button_height() 取字号倍数。
const FOOTER_GAP: float = 24.0
const FOOTER_BUTTON: Vector2 = Vector2(136, 52)
## 带框按钮高度＝菜单字号 × 倍数（用户 10-29：“整个按钮高度太高了，文字上下留的空白太多”）。
## 用户 10-29 选定 A 档（1.6 倍）；B/C 留着，命令行 --button-tier=a|b|c 切换供调试。
const BUTTON_TIERS: Dictionary = {&"a": 1.6, &"b": 1.8, &"c": 2.0}
## 有表头的列表（#416 评审：交易所表头“商品／价格”两列，不加库存列）：菜单 id → 两列表头文本。
const HEADERS: Dictionary = {
	"market.buy.goods": ["market.header.goods", "market.header.price"],
	"market.sell.goods": ["market.header.goods", "market.header.price"],
}
## 界面字库是思源黑体子集（#415，简体 SC、繁体 TC，FontResolver.resolve_hd）；
## 字库缺失时才退回系统黑体。
const FONT_NAMES: PackedStringArray = ["PingFang SC", "Microsoft YaHei", "Noto Sans CJK SC"]

## 当前界面语言；由协调器在应用偏好时设定，切换后字体缓存作废。
## §4.2 图标：菜单 id → 按选项值排的图标键（“组.键”，空串不配图标）。
## 设施命令的选项值是 FacilityMenuFlow.COMMANDS 里的下标。
const MENU_ICONS: Dictionary = {
	# 回想（画廊）不是原版选项，由 HdMenuLayout 单独配 verb.recollection。
	"app.title": ["verb.load", "verb.new_game", "verb.settings", "verb.quit"],
	"sea.menu28":
	["sea.scout", "sea.negotiate", "sea.battle", "sea.formation", "sea.ration", "sea.wage"],
	"city.sidebar.menu28":
	["sea.scout", "sea.negotiate", "sea.battle", "sea.formation", "sea.ration", "sea.wage"],
	# 海上 C 版子菜单（美术 #449 清单，键名与美术 2026-10-22 对齐；未交付时留透明占位）。
	"fleet.information":
	[
		"info.fleet",
		"info.ships",
		"info.people",
		"info.lord",
		"info.cargo",
		"info.cargo_list",
		"info.discoveries",
		"info.sea_chart",
		"info.log",
		"info.port_map",
		"info.current_task"
	],
	# A2 城市 09、16 与 DEC-FLEET-MENU-SPLIT：港内与海上“人事”“舰队”“系统”同一套图标。
	"city.sidebar.menu27": ["personnel.captain", "personnel.assign"],
	"city.sidebar.fleet":
	[
		"sea.formation",
		"personnel.crew",
		"personnel.crew_ratio",
		"personnel.load",
		"personnel.scrap"
	],
	"city.sidebar.functions": ["verb.settings", "verb.save", "verb.load", "verb.quit"],
	"sea.menu27": ["personnel.captain", "personnel.assign"],
	"sea.fleet":
	[
		"sea.formation",
		"personnel.crew",
		"personnel.crew_ratio",
		"personnel.load",
		"personnel.scrap"
	],
	"sea.29":
	[
		"sail.delegate",
		"sail.anchor",
		"sail.port_call",
		"sail.landing",
		"sail.items",
		"sail.options"
	],
	"sea.46":
	[
		"sail.delegate",
		"sail.depart",
		"sail.port_call",
		"sail.landing",
		"sail.items",
		"sail.options"
	],
	# RC-141：投资、物价、闲聊、港口情报、出航、补给、停泊已向美术要图；未交付前整列留透明占位（even_icons）。
	"facility.market": ["verb.buy", "verb.sell", "verb.invest", "verb.rate"],
	"facility.pub":
	["verb.hire", "verb.dismiss", "verb.treat", "verb.meet", "verb.barmaid", "verb.gamble"],
	"facility.shipyard":
	[
		"verb.buy_ship",
		"verb.buy_used_ship",
		"verb.repair",
		"verb.sell_ship",
		"verb.refit",
		"verb.invest"
	],
	"facility.harbor": ["verb.sail", "verb.supply", "verb.moor"],
	# RC-266：“小憩”（选到几点）与就寝同用休息图标；整列要每行都有图，缺一行整列不显示。
	"facility.lodge": ["verb.gossip", "verb.port_info", "verb.rest", "verb.rest"],
	"facility.item_shop": ["verb.buy", "verb.sell"],
	"facility.supply_port": ["verb.sail", "verb.supply", "verb.rename"],
	# A3（美术 #1264）：王宫、商会、银行、教会、占卜所补齐行首图标；占卜所用四种运势图案。
	"facility.palace": ["verb.meet_ruler", "verb.defect", "verb.aid_gold", "verb.aid_ship"],
	"palace.grant": ["verb.power", "verb.privateer", "verb.tax_permit"],
	"facility.guild": ["verb.job", "verb.country_info"],
	"facility.bank": ["verb.deposit", "verb.withdraw", "verb.borrow", "verb.repay"],
	"facility.church": ["verb.pray", "verb.donate"],
	"facility.fortune": ["fortune.life", "fortune.career", "fortune.love", "fortune.mates"],
	# A3 ⑦ 酒-10（定稿帧 10）：讲述见闻、赠送礼物、调查舰队、询问消息，借现有图（发现物、道具、舰队、闲聊）。
	"pub.waitress": ["info.discoveries", "sail.items", "info.fleet", "verb.gossip"],
	# 酒-13 询问消息（任务消息、聊天、询问关系）、酒-14 赌博（二十一点、骰子）：借现有图。
	"pub.waitress.topic": ["verb.job", "verb.gossip", "fortune.love"],
	"pub.gamble": ["verb.gamble", "verb.gamble"],
	# A3 码-05 船坞寄存、取回、交换：借停泊、出航、买二手船图标。
	"harbor.moor": ["verb.moor", "verb.sail", "verb.buy_used_ship"],
	# A3 船-12：改造四行的命令图标（美术 11-21 派单；未入库时整列不显示）。
	"shipyard.remodel": ["verb.figurehead", "verb.cannon", "verb.cabin", "verb.rename"],
}
## A3 设施根菜单末行“离开”（通-02）：门图标与标题画面“退出”同一张。
const LEAVE_ICON: String = "verb.quit"
## 选船菜单：旁边显示船只信息面板（§6.6）。
const SHIP_MENUS: PackedStringArray = [
	"shipyard.repair.ship",
	"shipyard.sell.ship",
	"shipyard.sell.flagship",
	"shipyard.remodel.ship",
	"shipyard.cargo.ship",
	"shipyard.exchange",
	"pub.crew.ship",
]
## 商品行：选项文本 id → 商品 id 所在参数位。行首用逐个商品的图标 goods.<数据键>，缺图（扩展包）
## 退回所属类别 goods_category.<类别>（§4.2，R9）。
const GOODS_ARGS: Dictionary = {"ui:market.offer": 0, "ui:market.cargo": 1}

## 商品 id → 类别（goods.category），由协调器按当前数据注入；未注入时商品行不配图标。
## 丙级系统框（用户 2026-11-03 定稿“甲 金线深底”，效果图 local/notice-cards/c/c_a_*）的共用样式。
const PRIMARY_FILL: Color = Color("d8ae55")
const PRIMARY_HOVER: Color = Color("ebc56c")
const PRIMARY_EDGE: Color = Color("f3d98f")
const PRIMARY_INK: Color = Color("3b2416")
const SECONDARY_FILL: Color = Color(0.1, 0.08, 0.06, 0.92)
const GOLD_LINE: Color = Color("b8893c")
## 警示标题（灰显原因“暂时不能用”、数量上限小签的圆点）。
const ALERT: Color = Color("e0874a")

static var goods_category: Callable
## 商品 id → 数据键（如 original:goods:15），由协调器注入；未注入时只用类别图标。
static var goods_key: Callable
## 当前界面语言；由协调器在应用偏好时设定，切换后字体缓存作废。
static var locale: StringName = &"zh_Hans"
static var _fonts: Dictionary[bool, Font] = {}
static var _serifs: Dictionary[bool, Font] = {}
static var _blank: Dictionary[int, Texture2D] = {}
## 美术目录 → 清单里已有的切图 id 集合；图标按清单判断有无，缺图不进 ArtResolver 的缺图诊断。
static var _manifest_ids: Dictionary[String, Dictionary] = {}
## 原版靠字间半角空格在等宽字里对齐（“继 续 航 海 进 度”）；HD 版式显示时去掉两个汉字之间的
## 半角空格。全角空格是名称与数值等字段的分隔，保留。
static var _cjk_gap: RegEx = RegEx.create_from_string(
	"(?<=[\\x{3400}-\\x{9fff}]) +(?=[\\x{3400}-\\x{9fff}])"
)
static var _amount: RegEx = RegEx.create_from_string("^(.*?)[\\s　]+([0-9][0-9,]*)$")
## 当前档，命令行 --button-tier= 设定（UiSkin.configure_from_args）。
static var button_tier: StringName = &"a"


static func set_locale(value: StringName) -> void:
	# 启动与切换界面语言都经这里：窗口标题跟着换简繁（协调器已到 1000 行上限，挂在这里）。
	WindowTitle.apply(value)
	if value != locale:
		locale = value
		_fonts.clear()
		_serifs.clear()


static func font(bold: bool = false) -> Font:
	if not _fonts.has(bold):
		var resolved: Font = FontResolver.new().resolve_hd(locale, bold)
		if resolved != null:
			_fonts[bold] = resolved
			return resolved
		var system: SystemFont = SystemFont.new()
		system.font_names = FONT_NAMES
		system.font_weight = 700 if bold else 500
		system.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_fonts[bold] = system
	return _fonts[bold]


## 羊皮纸类卡片（委托卡、乙级短讯卡、甲级大事卡）用的宋体（思源宋体子集 NK2 Han Serif，用户 2026-11-03 定）。
## 字库缺失时退回界面黑体。
static func serif(bold: bool = false) -> Font:
	if not _serifs.has(bold):
		var resolved: Font = FontResolver.new().resolve_hd(locale, bold, "hd_serif")
		_serifs[bold] = resolved if resolved != null else font(bold)
	return _serifs[bold]


## 图标位的透明占位：按当前倍率见方，同尺寸复用。
static func blank_icon() -> Texture2D:
	var side: int = maxi(1, roundi(UiScale.px(ICON)))
	if not _blank.has(side):
		var image: Image = Image.create(side, side, false, Image.FORMAT_RGBA8)
		_blank[side] = ImageTexture.create_from_image(image)
	return _blank[side]


## 主角小头像：优先用脸部裁切（original:person:<id>:face，face_156），没有再取半身立绘
## original:portrait:<id> 上部居中的方形（头肩）。
static func hero_face(art: ArtResolver, hero_id: int) -> Texture2D:
	if art == null:
		return null
	var face_key: StringName = StringName("original:person:%d:face" % hero_id)
	var face: Texture2D = art.resolve(face_key, &"shared") as Texture2D
	if face != null:
		return face
	var key: String = "original:portrait:%d" % hero_id
	return _bust_face(art.resolve(StringName(key), &"shared") as Texture2D)


## RC-043：舰队栏、海战、单挑的头像框按人物取脸。六位主角有专门的脸图（original:person:<人物号>:face）；
## 其他人按头像号（Person.portrait_selector，经 PortraitIds.person）取立绘的 face 变体，没有就裁立绘上半。
## 先用 asset_path 试探再载入，不让严格模式把“没出的变体”记成缺图。
static func person_face(art: ArtResolver, state: GameState, person_id: int) -> Texture2D:
	if art == null or person_id < 0:
		return null
	var hero: StringName = StringName("original:person:%d:face" % person_id)
	if not art.asset_path(hero, &"shared").is_empty():
		return art.resolve(hero, &"shared") as Texture2D
	var target: Person = state.person(person_id) if state != null else null
	if target == null:
		return null
	var portrait: StringName = PortraitIds.person(target, target.nation_id)
	var face: StringName = StringName(String(portrait) + ":face")
	if not art.asset_path(face, &"shared").is_empty():
		return art.resolve(face, &"shared") as Texture2D
	if art.asset_path(portrait, &"shared").is_empty():
		return null
	return _bust_face(art.resolve(portrait, &"shared") as Texture2D)


## 立绘上半居中裁成方形的脸框。
static func _bust_face(bust: Texture2D) -> Texture2D:
	if bust == null:
		return null
	var crop: AtlasTexture = AtlasTexture.new()
	crop.atlas = bust
	var side: float = bust.get_width() * 0.5
	crop.region = Rect2((bust.get_width() - side) * 0.5, 0, side, side)
	return crop


## §4.2 图标 ui:hd2d.icon.<组>.<键>；key 为“组.键”。清单里没有（尚未交付）就返回 null。
## group：icon（48 源像素）或 icon_lg（96 源像素，海上左侧面板主命令）。
static func icon(art: ArtResolver, key: String, group: String = "icon") -> Texture2D:
	if art == null or key.is_empty():
		return null
	var directory: String = art.art_directory
	if not _manifest_ids.has(directory):
		var ids: Dictionary = {}
		var manifest: Dictionary = ArtResolver._object(directory.path_join(UiSkin.HD_MANIFEST))
		for row: Variant in manifest.get("assets", []):
			if row is Dictionary:
				var entry: Dictionary = row
				var id: String = str(entry.get("id", ""))
				ids[id] = true
		_manifest_ids[directory] = ids
	if not _manifest_ids[directory].has(group + "." + key):
		return null
	return texture(art, group + "." + key)


## 图标位：有图就放图，缺图留同尺寸透明占位（不用文字或临时图形顶替）。
static func icon_or_blank(art: ArtResolver, key: String) -> Texture2D:
	var found: Texture2D = icon(art, key)
	return found if found != null else blank_icon()


## 商品图标：先取本商品，再退回所属类别（§4.2，R9）。
static func goods_icon(art: ArtResolver, goods_id: int) -> Texture2D:
	var keys: Array[String] = []
	if goods_key.is_valid():
		var data_key: String = goods_key.call(goods_id)
		keys.append("goods." + data_key.replace(":", "_"))
	if goods_category.is_valid():
		var category: int = goods_category.call(goods_id)
		keys.append("goods_category.%d" % category)
	for key: String in keys:
		var found: Texture2D = icon(art, key)
		if found != null:
			return found
	return blank_icon()


## RC-141：一列选项的图标要么全有、要么全无。有一项还没交图（如交易所的投资、物价），整列都换成
## 透明占位，免得一列里有的带图有的不带；美术补齐后自动恢复。
static func even_icons(buttons: Array[Button]) -> void:
	var blank: Texture2D = blank_icon()
	var missing: bool = false
	for button: Button in buttons:
		missing = missing or button.icon == null or button.icon == blank
	if not missing:
		return
	for button: Button in buttons:
		if button.icon != null:
			button.icon = blank


## 去掉汉字之间的对齐用半角空格与首尾空格（原版用首部全角空格居中“开始新航海”），
## 只改显示，不改文本数据。
static func tighten(text: String) -> String:
	return _cjk_gap.sub(text, "", true).strip_edges().lstrip("　").rstrip("　")


## 列表行的图标键（首选）：按菜单 id 与选项值查 MENU_ICONS；商品行为逐个商品键，没有就是类别键。
static func row_icon_key(menu_id: StringName, button: Button) -> String:
	var keys: Array[String] = row_icon_keys(menu_id, button)
	return keys[0] if not keys.is_empty() else ""


## 列表行的图标：按候选键依次取，第一个已交付的为准；都没有时留透明占位。
static func row_icon(art: ArtResolver, menu_id: StringName, button: Button) -> Texture2D:
	for key: String in row_icon_keys(menu_id, button):
		var found: Texture2D = icon(art, key)
		if found != null:
			return found
	return blank_icon()


## 候选图标键，按优先次序。选项由 GameUi 挂在行上。
static func row_icon_keys(menu_id: StringName, button: Button) -> Array[String]:
	var result: Array[String] = []
	if not button.has_meta(&"option"):
		return result
	var meta: Variant = button.get_meta(&"option")
	if not meta is MenuOption:
		return result
	var option: MenuOption = meta
	var keys: Array = MENU_ICONS.get(String(menu_id), [])
	if option.value >= 0 and option.value < keys.size():
		var key: String = keys[option.value]
		if not key.is_empty():
			result.append(key)
		return result
	var text: TextRef = option.label
	if text == null or not GOODS_ARGS.has(String(text.id)):
		return result
	var at: int = GOODS_ARGS[String(text.id)]
	if at >= text.args.size():
		return result
	var goods_id: Variant = text.args[at]
	if not goods_id is int:
		return result
	if goods_key.is_valid():
		var data_key: String = goods_key.call(goods_id)
		if not data_key.is_empty():
			result.append("goods." + data_key.replace(":", "_"))
	if goods_category.is_valid():
		var category: int = goods_category.call(goods_id)
		if category >= 0:
			result.append("goods_category.%d" % category)
	return result


## 非九宫格的单张切图（角件、箭头、端饰），按当前倍率线性缩放并缓存。
static func texture(art: ArtResolver, key: String) -> Texture2D:
	var source: Texture2D = art.resolve(StringName("ui:hd2d." + key), &"shared") as Texture2D
	return UiSkin._scaled_texture(source, UiScale.factor / 2.0, true)


static func panel(art: ArtResolver) -> HdPanelStyle:
	return thin(art, &"hd2d.panel.frame")


## 细金线框（方案乙，用户 2026-11-02）：边距取 id 对应的九宫格（panel.frame、dialog.frame），
## 只画细框不画木纹，各画面的文字位置不变。
static func thin(art: ArtResolver, id: StringName) -> HdPanelStyle:
	var style: HdPanelStyle = HdPanelStyle.new()
	style.frame = UiSkin.box(art, id)
	style.k = UiScale.factor / 1.5
	if String(id).ends_with("dialog.frame"):
		style.fill = HdPanelStyle.OPAQUE
	for side: int in 4:
		style.set_content_margin(side, style.frame.get_content_margin(side))
	return style


## 对话框用不透明底（用户 2026-11-08）：立绘只画到腰，截断边压在对话框里，半透明会透出来。
static func opaque(source: StyleBox) -> StyleBox:
	if not source is HdPanelStyle:
		return source
	var result: HdPanelStyle = (source as HdPanelStyle).copy()
	result.fill = HdPanelStyle.OPAQUE
	return result


## 选中条；不画箭头或小三角（用户 2026-10-27，ui-hd2d.md §1 第 3 条）。
## 内容边距与未选中行一致，切换焦点时文字不横跳。
static func selection(art: ArtResolver) -> MenuSelectionStyle:
	var style: MenuSelectionStyle = MenuSelectionStyle.new(UiSkin.box(art, &"hd2d.select.bar"))
	_row_margins(style)
	return style


static func apply(theme: Theme, art: ArtResolver) -> void:
	HdMenuLayout.art = art
	theme.default_font = font()
	theme.default_font_size = UiScale.font_size(MENU_SIZE)
	# 选中行不画箭头：滚动容器右边不再留边栏，选中条铺到列右端。
	theme.set_stylebox(&"panel", &"ScrollContainer", StyleBoxEmpty.new())
	theme.set_stylebox(&"panel", &"PanelContainer", panel(art))
	theme.set_color(&"font_color", &"Label", CREAM)
	FocusStyle.apply(theme)
	for type: StringName in [&"Button", &"CheckBox", &"OptionButton"]:
		var row: StyleBoxEmpty = StyleBoxEmpty.new()
		_row_margins(row)
		theme.set_stylebox(&"normal", type, row)
		theme.set_stylebox(&"disabled", type, row)
		for state: StringName in [&"focus", &"hover", &"pressed", &"hover_pressed"]:
			var selected: MenuSelectionStyle = selection(art)
			selected.suppress_when_focused = state != &"focus"
			theme.set_stylebox(state, type, selected)
		theme.set_color(&"font_color", type, CREAM)
		for state: StringName in [
			&"font_focus_color",
			&"font_hover_color",
			&"font_pressed_color",
			&"font_hover_pressed_color"
		]:
			theme.set_color(state, type, SELECTED)
		theme.set_color(&"font_disabled_color", type, DISABLED)
	_apply_framed_button(theme, art)


## 带框按钮（确定、取消、主命令列）：button.* 四态，focus 为金色亮边，字保持奶油色。
static func _apply_framed_button(theme: Theme, art: ArtResolver) -> void:
	var type: StringName = &"HdFramedButton"
	theme.set_type_variation(type, &"Button")
	for row: Array in [
		[&"normal", "normal"],
		[&"hover", "focus"],
		[&"focus", "focus"],
		[&"pressed", "pressed"],
		[&"hover_pressed", "pressed"],
		[&"disabled", "disabled"],
	]:
		var state: StringName = row[0]
		var key: String = row[1]
		var framed: StyleBoxTexture = UiSkin.box(art, StringName("hd2d.button." + key))
		# 上下内容边距归零：按钮高度只由 button_height 定，文字在框里垂直居中；左右仍是边框＋留白。
		framed.set_content_margin(SIDE_TOP, 0)
		framed.set_content_margin(SIDE_BOTTOM, 0)
		theme.set_stylebox(state, type, framed)
	for state: StringName in [
		&"font_color",
		&"font_focus_color",
		&"font_hover_color",
		&"font_pressed_color",
		&"font_hover_pressed_color"
	]:
		theme.set_color(state, type, CREAM)
	theme.set_color(&"font_disabled_color", type, DISABLED)


static func _row_margins(style: StyleBox) -> void:
	style.set_content_margin(SIDE_LEFT, UiScale.px(ROW_PADDING.x))
	style.set_content_margin(SIDE_TOP, UiScale.px(ROW_PADDING.y))
	style.set_content_margin(SIDE_RIGHT, UiScale.px(ROW_PADDING.z))
	style.set_content_margin(SIDE_BOTTOM, UiScale.px(ROW_PADDING.w))


## 设施行距（1280 设计单位）：命令面板 56（酒馆 62）、列表 50（1920 像素，§6.1、§6.4、§6.5）。
static func facility_pitch(sub: bool, facility: StringName = &"") -> float:
	if sub:
		return 50.0 / 1.5
	# 酒馆 62、造船厂 66（§6.5、§6.6），其余设施 56（1920 像素）。
	const PITCHES: Dictionary = {&"pub": 62.0, &"shipyard": 66.0}
	var pitch: float = PITCHES.get(facility, 56.0)
	return pitch / 1.5


static func facility_font() -> float:
	return MENU_SIZE


static func menu_pitch(menu_id: StringName, facility: StringName) -> float:
	return facility_pitch(not FacilityChrome.root_like(menu_id, facility), facility)


## 面板标题栏：panel.title 底、黄铜亮字 22 号 Bold、居中，高 64（1920 像素）。
## icon_key：标题前的 §4.2 图标（设施 facility.*、上级命令 verb.*）；空串或缺图时只留空位。
static func style_title(
	title: Label, art: ArtResolver, scale: float, icon_key: String = ""
) -> void:
	# 效果图标题左对齐，前面留图标位（#416 评审）。
	var mark: TextureRect = title.get_node_or_null(^"HdTitleIcon") as TextureRect
	if mark == null:
		mark = TextureRect.new()
		mark.name = "HdTitleIcon"
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.add_child(mark)
	mark.texture = icon(art, icon_key)
	title.text = tighten(title.text)
	mark.anchor_top = 0.5
	mark.anchor_bottom = 0.5
	mark.offset_left = ROW_PADDING.x * scale
	mark.offset_right = (ROW_PADDING.x + ICON) * scale
	mark.offset_top = -ICON * scale * 0.5
	mark.offset_bottom = ICON * scale * 0.5
	var bar: StyleBox = UiSkin.box(art, &"hd2d.panel.title").duplicate() as StyleBox
	bar.set_content_margin(SIDE_LEFT, (ROW_PADDING.x + ICON + ICON_GAP) * scale)
	title.add_theme_stylebox_override(&"normal", bar)
	title.add_theme_font_override(&"font", font(true))
	title.add_theme_font_size_override(&"font_size", ceili(TITLE_SIZE * scale))
	title.add_theme_color_override(&"font_color", TITLE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.custom_minimum_size.y = 64.0 / 1.5 * scale


## 原版菜单没有标题字；HD 标题栏取对应设施名或上级命令的原版文本，未登记的菜单不加标题。
static func menu_title(menu_id: StringName, facility: FacilityView) -> TextRef:
	var key: String = String(menu_id)
	if key == "facility." + String(facility.facility):
		var name_key: StringName = FacilityView.icon_key(facility.facility, facility.region)
		if facility.facility == &"supply_port":
			name_key = &"supply_port"
		return TextRef.ui("facility.name." + String(name_key))
	const PARENTS: Dictionary = {
		"market.buy.goods": "facility.market.buy",
		"market.sell.goods": "facility.market.sell",
		"shipyard.repair.ship": "facility.shipyard.repair",
		"shipyard.sell.ship": "facility.shipyard.sell",
		"shipyard.remodel.ship": "facility.shipyard.remodel",
	}
	if not PARENTS.has(key):
		return null
	var parent: String = PARENTS[key]
	return TextRef.ui(parent)


## 标题栏图标键：设施主菜单为 facility.<设施键>，商品与选船子菜单为上级命令的 verb.*。
static func title_icon_key(menu_id: StringName, facility: FacilityView) -> String:
	var key: String = String(menu_id)
	if key == "facility." + String(facility.facility):
		if facility.facility == &"supply_port":
			return "facility.harbor"
		return "facility." + String(FacilityView.icon_key(facility.facility, facility.region))
	const VERBS: Dictionary = {
		"market.buy.goods": "verb.buy",
		"market.sell.goods": "verb.sell",
		"shipyard.repair.ship": "verb.repair",
		"shipyard.sell.ship": "verb.sell_ship",
		"shipyard.remodel.ship": "verb.refit",
	}
	return VERBS.get(key, "")


## 标题栏放在滚动区外（菜单列顶部），整行滚动只管选项行。
static func lift_title(title: Label, column: VBoxContainer) -> void:
	if title.get_parent() != column:
		title.reparent(column)
		column.move_child(title, 0)
	# 在滚动区里时整行滚动可能已把它设为透明；移出后恒定可见。
	title.modulate = Color.WHITE
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE


## 重建菜单前回收移到菜单列的旧标题与表头；仍在列表里的随列表一起清理。
static func drop_title(title: Label, column: VBoxContainer) -> void:
	if is_instance_valid(title) and title.get_parent() == column:
		column.remove_child(title)
		title.queue_free()
	if not is_instance_valid(column):
		return
	for extra: String in [
		"HdHeader",
		"HdCellHeader",
		"HdSaveTabs",
		"HdSaveButtons",
		"HdConfirmButtons",
		"HdConfirmRule",
		"HdSubFooter",
		"HdSaveFooter",
		# RC-348、RC-349：结局前保存的说明行；不回收会留在后面的标题菜单与确认问句里。
		"HdSaveNote",
		# 海上“航海”面板的说明行（SeaSubPanel._notes，主导 12-07 挪到列表外）。
		SeaSubPanel.RULE_NODE,
		SeaSubPanel.NOTE_BOX,
	]:
		var node: Node = column.get_node_or_null(NodePath(extra))
		if node != null:
			column.remove_child(node)
			node.queue_free()
	# 存读档的压暗层挂在界面根上，换菜单时收起。
	var ancestor: Node = column.get_parent()
	while ancestor != null and not ancestor.has_node(^"HdDim"):
		ancestor = ancestor.get_parent()
	if ancestor != null:
		(ancestor.get_node(^"HdDim") as CanvasItem).hide()


## 表头行：放在标题栏下、滚动区上；左列与行文字对齐（行首内边距 + 图标位），右列与金额右缘对齐。
## columns 为两列文本；scale 为当前像素 / 设计单位。
static func header(column: VBoxContainer, columns: Array[String], scale: float) -> void:
	var row: HBoxContainer = column.get_node_or_null(^"HdHeader") as HBoxContainer
	if row == null:
		row = HBoxContainer.new()
		row.name = "HdHeader"
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for index: int in 2:
			var label: Label = Label.new()
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.horizontal_alignment = (
				HORIZONTAL_ALIGNMENT_LEFT if index == 0 else HORIZONTAL_ALIGNMENT_RIGHT
			)
			label.add_theme_color_override(&"font_color", SECONDARY)
			row.add_child(label)
		column.add_child(row)
	column.move_child(row, mini(1, column.get_child_count() - 1))
	var margin: StyleBoxEmpty = StyleBoxEmpty.new()
	margin.set_content_margin(SIDE_LEFT, (ROW_PADDING.x + ICON + ICON_GAP) * scale)
	margin.set_content_margin(SIDE_RIGHT, ROW_PADDING.z * scale)
	for index: int in 2:
		var label: Label = row.get_child(index) as Label
		label.text = columns[index]
		label.add_theme_stylebox_override(&"normal", margin)
		label.add_theme_font_override(&"font", font())
		label.add_theme_font_size_override(&"font_size", ceili(SECONDARY_SIZE * scale))
	# 表头行高 48（1920 像素）= 32 设计单位（§6.4）。
	row.custom_minimum_size.y = 32.0 * scale


## 设施列表行：行首图标位（透明占位），行尾金额拆出右对齐。
## 用户 2026-10-21：列表行尾的金额（如商品价格）放在行最右端、右对齐。原版文本是“名称　数字”
## 一个字符串；只在显示时拆开，选项值与原文（tooltip）不变。
static func dress_row(button: Button, menu_id: StringName, art: ArtResolver) -> void:
	button.icon = row_icon(art, menu_id, button)
	button.add_theme_constant_override(&"h_separation", roundi(UiScale.px(ICON_GAP)))
	HdRowCells.dress(button, ParchmentSkin.ink(menu_id, CREAM), SELECTED, DISABLED)
	# DEC-MODERNIZE（RC-068）：名字后的附注（如“（已在船队）”）靠右用次要色另画，不挤掉名字。
	var note: String = button.get_meta(&"note_text", "")
	if not note.is_empty():
		trailing(button, "Note", note, ParchmentSkin.ink(menu_id, SECONDARY, ParchmentSkin.MUTED))
		_fit_note(button, note)
		return
	var amount: Label = button.get_node_or_null(^"Amount") as Label
	if amount == null:
		var found: RegExMatch = _amount.search(button.text)
		if found == null:
			return
		button.text = found.get_string(1)
		amount = trailing(button, "Amount", found.get_string(2), ParchmentSkin.ink(menu_id, CREAM))
	amount.offset_right = -UiScale.px(ROW_PADDING.z)
	amount.add_theme_font_size_override(&"font_size", button.get_theme_font_size(&"font_size"))


## RC-271：行宽留够“名字＋附注”，面板随之加宽；否则附注靠右画会压到名字上（换炮的射程、威力）。
static func _fit_note(button: Button, note: String) -> void:
	var font: Font = button.get_theme_font(&"font")
	var size: int = button.get_theme_font_size(&"font_size")
	var text: float = font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var tail: float = font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var frame: float = UiScale.px(ROW_PADDING.x + ICON + ICON_GAP + ROW_PADDING.z + NOTE_GAP)
	button.custom_minimum_size.x = maxf(button.custom_minimum_size.x, text + tail + frame)


## 行内靠右的附加文字（金额、附注）：选中时用选中字色，灰项用禁用色，其余用 idle。
static func trailing(button: Button, key: String, text: String, idle: Color) -> Label:
	var tail: Label = button.get_node_or_null(NodePath(key)) as Label
	if tail == null:
		tail = Label.new()
		tail.name = key
		tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		button.add_child(tail)
		# 常态色存在标签上（不闭包捕获）：后来换常态色（设施羊皮纸深墨）时，焦点换色跟着用新值。
		var recolor: Callable = func() -> void:
			if not is_instance_valid(tail):
				return
			var base: Color = tail.get_meta(&"idle_ink", idle)
			tail.add_theme_color_override(
				&"font_color",
				DISABLED if button.disabled else (SELECTED if button.has_focus() else base)
			)
		tail.set_meta(&"recolor", recolor)
		button.focus_entered.connect(recolor)
		button.focus_exited.connect(recolor)
	tail.set_meta(&"idle_ink", idle)
	var refresh: Callable = tail.get_meta(&"recolor")
	refresh.call()
	tail.text = text
	tail.offset_right = -UiScale.px(ROW_PADDING.z)
	tail.add_theme_font_size_override(&"font_size", button.get_theme_font_size(&"font_size"))
	return tail


## 面板底部按钮行（用户 10-28：“不是应该在画面的正下方，一个在左一个在右吗？”）：整行水平居中，
## 间距 FOOTER_GAP；按钮等宽，取这组里最长文字加留白，不小于 FOOTER_BUTTON（1920 像素）。
## 主操作在左、返回或取消在右，由调用方按这个顺序传入。读档、数量框、确认框、设置等共用。
static func footer_row(row: HBoxContainer, buttons: Array[Button], scale: float) -> void:
	var k: float = scale / 1.5
	var height: float = button_height(scale)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", roundi(FOOTER_GAP * k))
	var width: float = FOOTER_BUTTON.x * k
	# RC-306：reparent 会让按钮暂时出树，带走键盘焦点；挪完把焦点还给原来那个按钮，
	# 否则是／否小窗、读档确认没有焦点，Return、空格都答不了。
	var viewport: Viewport = row.get_viewport()
	var focused: Control = viewport.gui_get_focus_owner() if viewport != null else null
	var index: int = 0
	for button: Button in buttons:
		if not is_instance_valid(button):
			continue
		if button.get_parent() != row:
			if button.get_parent() == null:
				row.add_child(button)
			else:
				button.reparent(row)
		row.move_child(button, index)
		index += 1
		style_back(button, scale)
		# 触控最小尺寸的逻辑标记会在缩放刷新时把尺寸改回去，等宽按钮行自己定尺寸。
		button.remove_meta(&"ui_logical_minimum")
		button.custom_minimum_size = Vector2.ZERO
		width = maxf(width, button.get_combined_minimum_size().x)
	for button: Button in buttons:
		if is_instance_valid(button):
			button.custom_minimum_size = Vector2(width, height)
	var lost: bool = viewport != null and viewport.gui_get_focus_owner() == null
	if lost and focused is Button and buttons.has(focused) and focused.is_inside_tree():
		focused.grab_focus()


## 大文字框面板：边框宽度外留半行字高（UiSkin.HD_TEXT_PAD），四边一致；其余面板仍是 HD_INNER_PAD。
static func text_panel(source: StyleBox) -> StyleBox:
	# HdPanelStyle 的脚本字段不随 duplicate() 复制，用它自己的 copy()。
	var result: StyleBox = (
		(source as HdPanelStyle).copy() if source is HdPanelStyle else source.duplicate()
		as StyleBox
	)
	var frame: StyleBoxTexture = (
		(source as HdPanelStyle).frame if source is HdPanelStyle else source as StyleBoxTexture
	)
	if frame == null:
		return result
	for side: int in 4:
		result.set_content_margin(
			side, frame.get_texture_margin(side) + roundi(UiScale.px(UiSkin.HD_TEXT_PAD))
		)
	return result


## 面板上沿内容边距至少 top（像素），其余三边不变；用于让开压在框上沿的名称卡片。
static func clear_top(source: StyleBox, top: float) -> StyleBox:
	var result: StyleBox = (
		(source as HdPanelStyle).copy() if source is HdPanelStyle else source.duplicate()
		as StyleBox
	)
	result.set_content_margin(SIDE_TOP, maxf(source.get_margin(SIDE_TOP), top))
	return result


## 纯图标的带框按钮（右上角齿轮）：图标自带留白，内容边距退回边框宽度，图标不因 HD_INNER_PAD 缩小。
static func icon_only(button: Button) -> void:
	for state: StringName in [
		&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"
	]:
		var source: StyleBoxTexture = button.get_theme_stylebox(state) as StyleBoxTexture
		if source == null:
			continue
		var tight: StyleBoxTexture = source.duplicate() as StyleBoxTexture
		for side: int in 4:
			tight.set_content_margin(side, tight.get_texture_margin(side))
		button.add_theme_stylebox_override(state, tight)


## 用户 2026-10-21：“返回”做成带框按钮（按钮 136×52，1920 像素）；10-28 起和其他底部按钮一样水平居中。
static func style_back(back: Button, scale: float) -> void:
	back.theme_type_variation = &"HdFramedButton"
	if back.has_meta(&"plain_row_focus"):
		# 整行滚动控制器先前写入的纯文字样式要撤掉，带框按钮才看得见框。
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			back.remove_theme_stylebox_override(state)
		back.remove_meta(&"plain_row_focus")
	if back.has_meta(&"whole_row_color"):
		# 还在列表里时被整行显隐判成框外、设成全透明并屏蔽鼠标；迁成页脚后要还原，否则看不见也点不到。
		back.modulate = back.get_meta(&"whole_row_color")
		back.mouse_filter = back.get_meta(&"frame_button_mouse", back.get_meta(&"whole_row_mouse"))
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	# RC-148：返回键先在列表里时会被当作列表行配图标位、开裁字；带默认自动换行时“返回”会折成两行，
	# 按钮高度固定，“回”字被挤到框外。带框按钮一律不配图标、不裁字、不折行，宽度按文字撑开。
	back.icon = null
	back.clip_text = false
	back.autowrap_mode = TextServer.AUTOWRAP_OFF
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.custom_minimum_size = Vector2(FOOTER_BUTTON.x * scale / 1.5, button_height(scale))


## A3 通-02：设施根菜单末行“离开”。与命令行同一套纸面行样式（悬停浅纸、焦点金条由整行滚动控制器给），
## 左侧门图标，height 为行高。先前若按带框“返回”配过四态框，这里撤掉。
static func style_leave(back: Button, text: String, art: ArtResolver, height: float) -> void:
	if back.theme_type_variation == &"HdFramedButton":
		back.theme_type_variation = &""
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			back.remove_theme_stylebox_override(state)
		back.remove_meta(&"plain_row_focus")
	if back.has_meta(&"whole_row_color"):
		# 同 style_back：在列表里被整行显隐设成透明、屏蔽鼠标的，迁成页脚后还原。
		back.modulate = back.get_meta(&"whole_row_color")
		back.mouse_filter = back.get_meta(&"frame_button_mouse", back.get_meta(&"whole_row_mouse"))
	back.text = text
	back.icon = icon_or_blank(art, LEAVE_ICON)
	back.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	back.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)
	back.add_theme_constant_override(&"h_separation", roundi(UiScale.px(ICON_GAP)))
	back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	back.clip_text = true
	back.autowrap_mode = TextServer.AUTOWRAP_OFF
	back.size_flags_horizontal = Control.SIZE_FILL
	back.custom_minimum_size = Vector2(0.0, height)
	back.set_meta(&"facility_leave", true)


## 系统是/否两钮按焦点着色（用户 2026-11-19 定“焦点在哪个，哪个就是金色”）：焦点钮金底深棕字，
## 其余深底金细边奶油字；焦点进出时整组重着色。按钮每次建菜单都是新的，处理函数直接挂在钮上。
static func style_choices_by_focus(buttons: Array[Button], scale: float) -> void:
	var group: Array[Button] = buttons.duplicate()
	for button: Button in group:
		if not button.has_meta(&"choice_scale"):
			MenuFocus.follow_pointer(button)
			button.focus_entered.connect(_restyle_choices.bind(group))
			button.focus_exited.connect(_restyle_choices.bind(group))
		button.set_meta(&"choice_scale", scale)
	_restyle_choices(group)


static func _restyle_choices(group: Array[Button]) -> void:
	for button: Button in group:
		if is_instance_valid(button):
			var scale: float = button.get_meta(&"choice_scale", 1.5)
			style_choice(button, button.has_focus(), scale)


## 丙级系统框的按钮：主按钮金底深棕字，次按钮深底金细边奶油字（用户 2026-11-03 定稿“甲 金线深底”）。
## 焦点本身就是金底（11-19），不再另画白框。
static func style_choice(button: Button, primary: bool, scale: float) -> void:
	var k: float = scale / 1.5
	var states: Dictionary = {
		&"normal": PRIMARY_FILL if primary else SECONDARY_FILL,
		&"hover": PRIMARY_HOVER if primary else Color(0.18, 0.13, 0.08, 0.95),
		&"pressed": PRIMARY_FILL.darkened(0.12) if primary else SECONDARY_FILL,
		&"hover_pressed": PRIMARY_FILL.darkened(0.12) if primary else SECONDARY_FILL,
		&"disabled": Color(0.2, 0.18, 0.15, 0.8),
	}
	for state: StringName in states:
		var box: StyleBoxFlat = StyleBoxFlat.new()
		box.bg_color = states[state]
		box.set_corner_radius_all(roundi(3 * k))
		box.set_border_width_all(maxi(1, roundi(1.5 * k)))
		box.border_color = PRIMARY_EDGE if primary else GOLD_LINE
		button.add_theme_stylebox_override(state, box)
	button.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	var ink: Color = PRIMARY_INK if primary else CREAM
	for color: StringName in [
		&"font_color",
		&"font_hover_color",
		&"font_pressed_color",
		&"font_focus_color",
		&"font_hover_pressed_color"
	]:
		button.add_theme_color_override(color, ink)
	button.add_theme_font_override(&"font", font(true))


## 贴在数量框下的小签：深底、金细边、圆角 4；左侧橙点由调用方画在文字前。
static func tag_box(k: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(0.09, 0.07, 0.05, 0.95)
	box.border_color = GOLD_LINE
	box.set_border_width_all(1)
	box.set_corner_radius_all(roundi(4 * k))
	box.content_margin_left = 14 * k
	box.content_margin_right = 14 * k
	box.content_margin_top = 4 * k
	box.content_margin_bottom = 4 * k
	return box


## 羊皮纸细条（战况条）：纸色底、深棕细边、轻投影；字用宋体墨色，由调用方设。
static func parchment_strip(k: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color("ecdcb4")
	box.border_color = Color("8a6a3a")
	box.set_border_width_all(maxi(1, roundi(1.5 * k)))
	box.set_corner_radius_all(roundi(3 * k))
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = roundi(4 * k)
	box.shadow_offset = Vector2(0, 2 * k)
	box.content_margin_left = 24 * k
	box.content_margin_right = 24 * k
	return box


## 带框按钮高度（像素）：菜单字号乘当前档倍数；scale 为界面倍率（1080p 为 1.5）。
## 有触屏时不低于 44pt 物理触控下限；桌面不加（ui-hd2d.md §5.5）。
static func button_height(scale: float) -> float:
	var ratio: float = BUTTON_TIERS.get(button_tier, BUTTON_TIERS[&"a"])
	var touch: float = 44.0 * UiScale.device_factor if UiScale.touch_probe.call() else 0.0
	return ceilf(maxf(MENU_SIZE * scale * ratio, touch))


## 设施菜单行裁掉超长文字时才挂全文提示；没被裁时不挂，免得悬停提示盖住菜单、被拍进 L2 菜单快照。
static func clip_tooltip(button: Button) -> void:
	var full: String = button.text
	# 延后检查前菜单可能已重建、按钮已释放；直接捕获按钮会让引擎报“捕获已释放”，只记实例 id。
	var button_id: int = button.get_instance_id()
	var check: Callable = func() -> void:
		var row: Button = instance_from_id(button_id) as Button
		if row == null:
			return
		var font: Font = row.get_theme_font(&"font")
		var used: float = (
			(
				font
				. get_string_size(
					row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, row.get_theme_font_size(&"font_size")
				)
				. x
			)
			+ row.get_theme_stylebox(&"normal").get_minimum_size().x
		)
		if row.icon != null:
			used += row.icon.get_width() + row.get_theme_constant(&"h_separation")
		var amount: Label = row.get_node_or_null(^"Amount") as Label
		if amount != null:
			used += amount.get_minimum_size().x
		row.tooltip_text = full if used > row.size.x + 0.5 else ""
	button.tooltip_text = full
	check.call_deferred()
	if not button.has_meta(&"clip_tooltip"):
		button.set_meta(&"clip_tooltip", true)
		button.resized.connect(check)
