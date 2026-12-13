# #265：设施只读画面；命令和应答仍由 GameUi 持有。
class_name FacilityView
extends Control
signal settings_requested

## 图块组 3 按文化区细分店员的三个区（殖民地 ID 方案 C）。
const COLONY_REGIONS: Array[StringName] = [&"americas", &"africa", &"southeast_asia"]
## HD 名称卡片压进对话框上沿的深度（1080p 设计像素）：只压住边框，不碰正文。
const PLATE_OVERLAP: float = 16.0
## RC-208：对白框为放下整页最多再长高原高的几倍。
const MAX_GROW: float = 1.2
## 酒馆女侍胸像压出屏幕底边的比例（512 方图底边透明 4 像素再留一倍余量）。
const BARMAID_BLEED: float = 8.0 / 512.0
## A3 通-02：提示条挪到对白框上方时与像章、名牌的间距（1920 设计值）。
const HINT_GAP: float = 12.0
## 王宫君主胸像压出屏幕底边的比例（按 512 方图底边透明 4 像素再留一倍余量）。
const BUST_BLEED: float = 8.0 / 512.0
## A3 通-02：顶栏与城市同一矩形（1920 设计值，GameHud.TOP_BAR）。
const TOP_BAR: Rect2 = Rect2(16, 16, 1888, 72)

var background: TextureRect
var clerk: TextureRect
var status: PanelContainer
var dialogue: PanelContainer
## RC-210：当前对话页的标识（组合根注入 GameTextBox.page_token）。立绘关掉时那句话常还留在框里
## （旅馆闲聊选到船队里的人，说完回名单），名牌先留着原说话人，等换页或收页再退回设施称呼。
var page_token: Callable = func() -> int: return 0
var nameplate: Label
## RC-165：名牌左侧的说话人像章。
var medallion: DialogMedallion
## RC-250、RC-251：正盖着对白框的整屏子画面（UiScreen.covers_dialogue，交易柜台、造船详情）。像章和名牌
## 在更高的名牌层，会浮在面板上压住按钮和正文；留着的上一句台词也会从造船详情的对白底下透出来。
## 有它们时都收起，走后照旧。
var covers: Array[Control] = []:
	set(value):
		covers = value
		if is_instance_valid(line) and is_instance_valid(dialogue):
			# A3 ⑧ 工作台盖着时对白框底也不露（只调透明度，不动显隐判定）。
			var hidden: bool = covers.any(
				func(cover: Control) -> bool:
					return cover is UiScreen and (cover as UiScreen).hides_dialogue()
			)
			dialogue.modulate.a = 0.0 if hidden else 1.0
			_refresh_line()
			fit_area()
		_sync_nameplate()
## 正文框收起后留在对话框里的最后一句台词（原版选菜单时上一句话仍留在框里）。
var line: Label
var heading: Label
var date_label: Label
var money_label: Label
var facility_icon: TextureRect
var settings_button: Button
var compass: TextureRect
var gold: TextureRect
var shade: ColorRect
var facility: StringName
var region: int = -1
## 当前设施所在港口的文化区（culture_regions.json 的值）；酒馆酒客头像按它挑组。
var culture: StringName = &""
var submenu: bool = false
var background_id: StringName
var clerk_id: StringName
## 宿主提供玩家当前语言；独立视图仅使用调用方已给出的标题。
var heading_formatter: Callable
## HD-2D 皮肤（ui-hd2d.md §6.1）：设施顶栏替代像素状态栏。
var hd_bar: HdTopBar
## A3 通-02：左下角操作提示条。
var key_hints: HdKeyHints
## HD-2D 造船厂等的船只信息面板（§6.6）；内容由宿主经 ship_summary 提供。
var ship_info: HdShipInfo
## 选船菜单上次点的船（选项值）；回到列表时焦点还在这行。
var picked_ship: int = -1
## 宿主注入：(选项值, 菜单 id) → 摘要字典（见 HdShipInfo.show_summary），空字典表示不显示。
var ship_summary: Callable
## 当前设施菜单 id（GameUi 排版时设定）：选船菜单让出右侧给信息面板；回到设施主菜单时收起赌桌。
var current_menu: StringName:
	set(value):
		current_menu = value
		var main: bool = String(value) == "facility." + String(facility)
		if is_instance_valid(gamble) and main:
			gamble.end()
		# ART-15：进入“女侍”命令后女侍在中右出现、老板压暗，回到酒馆主菜单再收起（facilities.md §5.2）。
		if String(value).begins_with("pub.waitress"):
			_show_barmaid(true)
		elif main:
			_show_barmaid(false)
## CITY-8：酒馆赌博的牌桌子画面（盖住背景与店员，菜单与对话框仍在上面）。
var gamble: GambleTable
## ART-15：酒馆女侍立绘 modern:clerk:barmaid:<图块组>（缺图的组不显示）。
var barmaid: TextureRect
## 宿主给的女侍立绘 ID（PortraitIds.barmaid：先按这位女侍取，再退回文化区女侍）；空则按图块组取。
var barmaid_id: StringName
## 王宫君主立绘 ID：宿主 set_place 按港口当前控制国取，谒见时（palace_audience）用它代替店员。
var monarch_id: StringName
## RC-351（用户 11-21 定）：王宫进门与设施台词是大臣说的（原版 8F03），立绘、像章取大臣专用图
## modern:clerk:palace_minister:<图块组>（及 :face）；谒见国王（PalaceAudience 推近）时换成国王。
## 大臣图没入库时不显示立绘与像章，只留“大臣”名牌。
var palace_audience: bool = false:
	set = _set_palace_audience
## RC-362：当前说话人是王宫君主（晋见首句 453 在晋见菜单之前开口）；PalaceAudience 据此在首句就推近换立绘。
var monarch_speaking: bool = false
## RC-346：学者宅这一港居民的立绘键（协调器给）；居民本人就是店员且登记了专用店员图时，立绘换成专用图、
## 进门像章用他的脸（resident_clerks.json）。
var resident_portrait: StringName = &""
## RC-048：女侍出现时名牌改称女侍（宿主按语言给出；空则仍显示设施称呼）。
var barmaid_caption: String = ""
## RC-147：港口气候（port_climate.json，寒带补给港为 cold）与时段（day、dusk、night，见 lighting_for），
## 宿主在 open_facility 前设定；背景与店员取登记过的对应变体，没登记的退回原图。
var climate: StringName = &""
var lighting: StringName = &"day"
## 立绘（店员、守备兵、女侍、君主）的时段乘色：取光照预设的 sprite_tint（与城市人物同一份，
## 黄昏用 evening、夜晚用 night），白天为白色。乘在 self_modulate 上，不碰女侍出场时老板压暗的 modulate。
var light_tint: Color = Color.WHITE
## 读港口气候表；同一实例缓存校验过的描述。
var _scene_desc: Hd2dSceneDesc = Hd2dSceneDesc.new()
## RC-355：提示条是否贴右下角（盖着的整屏要求）与右缘位置。
var _hints_right: bool = false
var _hint_edge: float = 0.0
## 提示条默认左缘与当时的 k（_fit_hd 记下，对白框显隐变化时重摆用）。
var _hint_left: float = 0.0
var _hint_k: float = 1.0
## 店员像章取谁的脸；空时取 clerk_id 的脸。
var _clerk_face: StringName = &""
## RC-396：这一港居民没有专用店员图时记下他的立绘键；他开口时像章仍用通用店员的脸（与大立绘一致）。
var _stand_in: StringName = &""
## RC-351：王宫谒见切换立绘时要重取大臣图键（文化区变体按港口取）。
var _port_key: StringName = &""
var _name_layer: CanvasLayer
var _selection: String = ""
var _art: ArtResolver
var _reserved_rect: Rect2
var _settings_icon: TextureRect
var _hd_origin: Vector2
var _hd_k: float = 1.0
var _spoken: String = ""
## 契约 29：立绘说话人（DialogPortraits.speaker_changed）。有人说话时名签显示他的名字，
## 没有立绘说话人时回到设施称呼（原版 8F03 设施文本不画头像）。
var _dialog_speaker_active: bool = false
var _dialog_speaker: String = ""
var _dialog_speaker_id: StringName = &""
## RC-165：这句是旁白或结算提示，不挂名牌与像章。
var _narrating: bool = false
var _held_page: int = 0
var _held_speaker: Array = []
## 名牌的原样式与原矩形（没有像章时退回）。
var _plate_box: StyleBox
var _plate_home: Rect2
## RC-208：对白框为放下整页往上撑高了多少（像素）；版式重排时归零。
var _grown: float = 0.0
## RC-300：交过呈现区的正文框。重排（fit_area）把对白框复位后要重新交一次，否则正文框留在旧的撑高区域。
var _text_box: GameTextBox
## RC-413：换页后的重新撑高已排到本帧末尾（同帧多次换页只做一次）。
var _refit_queued: bool = false
## 羊皮纸对白框按哪个倍率缩的；换皮或换倍率时重建。
var _paper_k: float = -1.0
var _facility_caption: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	background = _picture(self, false)
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	shade = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	clerk = _picture(self, false)
	clerk.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	barmaid = _picture(self, false)
	barmaid.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	barmaid.hide()
	gamble = GambleTable.new()
	add_child(gamble)
	status = PanelContainer.new()
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(status)
	var row: HBoxContainer = HBoxContainer.new()
	status.add_child(row)
	status.minimum_size_changed.connect(fit_area, CONNECT_DEFERRED)
	facility_icon = _picture(row)
	compass = _picture(row)
	heading = _label(row)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for caption: Label in [heading]:
		caption.add_theme_color_override("font_color", Color("f6ebc8"))
	date_label = _label(row)
	gold = _picture(row)
	money_label = _label(row)
	date_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	money_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	date_label.add_theme_color_override("font_color", Color("f6ebc8"))
	money_label.add_theme_color_override("font_color", Color("f6ebc8"))
	hd_bar = HdTopBar.new()
	hd_bar.hide()
	add_child(hd_bar)
	# A3 通-02：左下角操作提示条（命令列下方），按设备换键帽，数秒后淡出。
	key_hints = HdKeyHints.new()
	key_hints.min_width = 0.0
	add_child(key_hints)
	key_hints.resized.connect(_align_hints)
	add_child(HintGuard.new(key_hints, func() -> Array[Control]: return covers))
	ship_info = HdShipInfo.new()
	add_child(ship_info)
	settings_button = Button.new()
	settings_button.name = "FacilitySettings"
	settings_button.focus_mode = Control.FOCUS_NONE
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		settings_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	settings_button.pressed.connect(settings_requested.emit)
	add_child(settings_button)
	_settings_icon = _picture(settings_button, false)
	_settings_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dialogue = PanelContainer.new()
	dialogue.visibility_changed.connect(_place_hints)
	# D2：HD 下没有台词时整个对话框收起，名牌跟着收起，不单独浮着。
	dialogue.visibility_changed.connect(_sync_nameplate)
	dialogue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dialogue)
	line = _label(self)
	line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 名牌与对白框有意叠压16px，需盖在独立文字宿主的CanvasLayer上方。
	_name_layer = CanvasLayer.new()
	var host_layer: CanvasLayer = get_canvas_layer_node()
	# 正文宿主位于11，设施名牌12；偏好/帮助/确认统一在20，不能跨到模态之上。
	_name_layer.layer = host_layer.layer + 2 if host_layer != null else 12
	add_child(_name_layer)
	nameplate = _label(_name_layer)
	nameplate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nameplate.add_theme_color_override("font_color", Color("f6ebc8"))
	# 像章压在名牌左端之上，与名牌连成一件。
	medallion = DialogMedallion.new()
	_name_layer.add_child(medallion)
	visibility_changed.connect(_sync_nameplate)
	hide()
	UiScale.listen(fit_area)


static func icon_key(kind: StringName, tileset: int) -> StringName:
	if kind in [&"harbor", &"supply_port"]:
		return &"harbor"
	if kind == &"church" and tileset == 2:
		return &"church_islamic"
	# 中国区（图块组 4）的教会画成道观（用户 2026-10-22），规则和文本不变
	if kind == &"church" and tileset == 4:
		return &"church_taoist"
	return kind


## 设施图标取 HD 图标（像素图标随像素皮肤退役删除，C1）；没登记就空着，不去解析，免得严格模式记缺图。
static func _facility_icon(art: ArtResolver, key: StringName) -> Texture2D:
	var id: StringName = StringName("ui:hd2d.icon.facility." + String(key))
	return art.resolve(id, &"shared") as Texture2D if indexed(art, id) else null


# 保留既有位置参数调用，新增文案注入只能接在尾部。
# gdlint: disable=function-arguments-number
func open_facility(
	art: ArtResolver,
	kind: StringName,
	tileset: int,
	port_title: String,
	facility_title: String,
	date: String,
	money: int,
	port_key: StringName = &"",
	speaker_caption: String = "",
	money_separator: String = ",",
	heading_caption: String = ""
) -> bool:
	var selection: String = (
		"%s:%d:%s:%s:%s:%s:%s"
		% [kind, tileset, port_key, climate, lighting, layout_scale(), resident_portrait]
	)
	if _selection != selection or _art != art:
		_selection = selection
		_art = art
		facility = kind
		region = tileset
		_port_key = port_key
		culture = (
			Hd2dSceneDesc.new().culture_region(String(port_key), &"")
			if not String(port_key).is_empty()
			else &""
		)
		background_id = background_variant(
			art,
			regional_background(art, background_key(kind, tileset, port_key), port_key),
			climate,
			lighting
		)
		background.texture = art.resolve(background_id, &"shared") as Texture2D
		gamble.set_art(art)
		gamble.set_font(UiSkinHd.font(true))
		if kind != &"palace":
			palace_audience = false
		# RC-362：换设施或重画时不沿用上一场残留的说话人，免得进门就当成君主开口。
		monarch_speaking = false
		clerk_id = (
			_palace_figure(art, tileset, port_key)
			if kind == &"palace"
			else clerk_variant(art, String(kind), tileset, port_key, climate)
		)
		_clerk_face = &""
		_stand_in = &""
		var own: StringName = _scene_desc.resident_clerk(String(resident_portrait))
		if kind != &"palace" and not own.is_empty() and indexed(art, own):
			clerk_id = own
			_clerk_face = resident_portrait
		elif not _scene_desc.resident_keeps_face(String(resident_portrait)):
			_stand_in = resident_portrait
		clerk.texture = (
			null if clerk_id.is_empty() else art.resolve(clerk_id, &"shared") as Texture2D
		)
		clerk.visible = clerk.texture != null
		var barmaid_key: StringName = (
			barmaid_id
			if not barmaid_id.is_empty()
			else clerk_key(art, "barmaid", tileset, port_key)
		)
		barmaid.texture = (
			art.resolve(barmaid_key, &"shared") as Texture2D
			if kind == &"pub" and indexed(art, barmaid_key)
			else null
		)
		_show_barmaid(false)
		facility_icon.texture = _facility_icon(art, icon_key(kind, tileset))
		_plate_box = UiSkin.box(art, &"hd2d.nameplate")
		nameplate.add_theme_stylebox_override("normal", _plate_box)
		medallion.set_art(art)
		_paper_k = -1.0
		dialogue.add_theme_stylebox_override("panel", _dialog_box(art))
		hd_bar.set_art(art)
		key_hints.set_art(art)
		ship_info.set_art(art)
	clerk.self_modulate = light_tint
	barmaid.self_modulate = light_tint
	if heading_caption.is_empty():
		heading_caption = (
			heading_formatter.call(
				TextRef.ui("facility.status.heading", [port_title, facility_title])
			)
			if heading_formatter.is_valid()
			else facility_title
		)
	heading.text = heading_caption
	date_label.text = date
	# RC-006：持有金钱按用户 10-26 定拆成金块与金币（DisplayFormat.purse），与主公情报同一格式。
	money_label.text = (
		heading_formatter.call(DisplayFormat.purse(money))
		if heading_formatter.is_valid()
		else _money_caption(money, money_separator)
	)
	# 称呼由生产组合根从设施/当前对话人的TextRef取值；视图不写死中文或猜人物。
	_facility_caption = speaker_caption
	_apply_speaker()
	visible = background.texture != null
	fit_area()
	return visible


# gdlint: enable=function-arguments-number


func close_facility() -> void:
	if _selection.is_empty() and not visible:
		return
	hide()
	_selection = ""
	background.texture = null
	clerk.texture = null
	_spoken = ""
	line.text = ""
	ship_info.hide()
	key_hints.clear()
	picked_ship = -1
	gamble.end()
	BankLedger.hide_in(self)
	barmaid.texture = null
	_show_barmaid(false)


## 宿主给出台词与正文框同一套主题、墨色；空串表示框内无字。
## 文字区按正文框主题的内边距铺在对话框上（框底由对话框自己画，这里只取边距）。
## 女侍出现时老板压暗（facilities.md §5.2）；没有女侍立绘时老板照常。
func _show_barmaid(shown: bool) -> void:
	if not is_instance_valid(barmaid):
		return
	barmaid.visible = shown and barmaid.texture != null
	clerk.modulate = Color(0.55, 0.55, 0.55) if barmaid.visible else Color.WHITE
	_apply_speaker()


## 店员与女侍的立绘 ID：modern:clerk:<kind>:<图块组>。图块组 3（殖民地，方案 C）按港口文化区细分：
## 先查 modern:clerk:<kind>:3:<文化区>（americas、africa、southeast_asia），没登记再退回 :3。
## 文化区取 content/hd2d/culture_regions.json；背景仍是 facility:<kind>_3。
static func clerk_key(
	art: ArtResolver, kind: String, tileset: int, port_key: StringName
) -> StringName:
	var base: String = "modern:clerk:%s:%d" % [kind, tileset]
	if tileset == 3 and not String(port_key).is_empty():
		var region: StringName = Hd2dSceneDesc.new().culture_region(String(port_key), &"")
		if region in COLONY_REGIONS:
			var regional: StringName = StringName(base + ":" + String(region))
			if indexed(art, regional):
				return regional
	return StringName(base)


## RC-147：店员的气候版 modern:clerk:<kind>:<图块组>_<气候>（寒带补给港的守备兵）；没登记时同 clerk_key。
static func clerk_variant(
	art: ArtResolver, kind: String, tileset: int, port_key: StringName, climate: StringName
) -> StringName:
	if not climate.is_empty():
		var id: StringName = StringName("modern:clerk:%s:%d_%s" % [kind, tileset, climate])
		if indexed(art, id):
			return id
	return clerk_key(art, kind, tileset, port_key)


## RC-351：王宫此刻的立绘——谒见时是国王，其余是大臣专用图；大臣图没入库时为空（不显示人物与像章）。
func _palace_figure(art: ArtResolver, tileset: int, port_key: StringName) -> StringName:
	if palace_audience:
		return monarch_id
	var minister: StringName = clerk_key(art, "palace_minister", tileset, port_key)
	return minister if indexed(art, minister) else &""


## RC-351：PalaceAudience 推近谒见时换国王、拉回王宫根菜单时换回大臣；立绘与像章随之更新。
func _set_palace_audience(on: bool) -> void:
	if on == palace_audience:
		return
	palace_audience = on
	if facility != &"palace" or not is_instance_valid(clerk):
		return
	clerk_id = _palace_figure(_art, region, _port_key)
	clerk.texture = (
		null if clerk_id.is_empty() or _art == null else _art.resolve(clerk_id, &"shared")
		as Texture2D
	)
	clerk.visible = clerk.texture != null
	_apply_speaker()


## 王宫君主立绘：核心按港口控制国解析出的名人头像；没有君主时为空（不显示人物）。
static func monarch_portrait(cue: StageCue) -> StringName:
	if cue == null or cue.kind != StageCue.Kind.NOTABLE or cue.face < 0:
		return &""
	return PortraitIds.kao(cue.face)


## 共享索引里是否登记了这个 ID（缺图的组不去解析，免得严格模式报缺图）。
static func indexed(art: ArtResolver, id: StringName) -> bool:
	if art == null:
		return false
	# RC-411：共享索引 130 KB，经 ArtResolver 按路径缓存，不每问一次重解析。
	var index: Dictionary = art.document(art.art_directory.path_join("shared/index.json"))
	var assets: Dictionary = index.get("assets", {})
	return assets.has(String(id))


func show_line(text: String, theme_value: Theme, ink: Color) -> void:
	_spoken = text
	line.theme = theme_value
	line.add_theme_color_override(&"font_color", ink)
	if theme_value != null:
		var area: StyleBoxEmpty = StyleBoxEmpty.new()
		var panel: StyleBox = theme_value.get_stylebox(&"panel", &"PanelContainer")
		for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			area.set_content_margin(side, panel.get_margin(side))
		area.set_content_margin(SIDE_TOP, maxf(panel.get_margin(SIDE_TOP), nameplate_clear()))
		area.set_content_margin(SIDE_LEFT, maxf(panel.get_margin(SIDE_LEFT), _medallion_clear()))
		line.add_theme_stylebox_override(&"normal", area)
	_refresh_line()


## RC-134：按 show_line 的排版试放这句台词：分了几行（支持度这类表格）就要几行都放得下；
## 单行（哪怕折行）照旧留着。对话框还没排版（尺寸为 0）时量不出来，也照旧留着。
func line_fits(text: String, theme_value: Theme, ink: Color) -> bool:
	show_line(text, theme_value, ink)
	if line.size.x <= 0.0 or line.size.y <= 0.0:
		return true
	return FacilityChrome.line_fits_grown(self, text.count("\n") + 1)


## RC-134：留下的台词框里放不下（支持度这类多行表格）就不留，免得只露头几行像还有下一页。
func fitting_line(text: String, theme_value: Theme, ink: Color) -> String:
	return text if text.is_empty() or line_fits(text, theme_value, ink) else ""


## 对话框上沿到正文要让开的高度（像素）：名称卡片压在框上沿，正文从卡片下沿再留 HD_INNER_PAD 开始。
func nameplate_clear() -> float:
	if not is_instance_valid(nameplate) or not nameplate.visible:
		return 0.0
	var overlap: float = nameplate.position.y + nameplate.size.y - dialogue.position.y
	# HD_INNER_PAD 按界面倍率换算（_hd_k 以 1080p 为 1，界面倍率为其 1.5 倍）。
	return overlap + UiSkin.HD_INNER_PAD * _hd_k * 1.5 if overlap > 0.0 else 0.0


## 逐字显示时正文在文字框里：上边让开名牌，左边让开像章（RC-165）。
func clear_text(text_box: GameTextBox) -> void:
	text_box.top_clear = nameplate_clear()
	text_box.left_clear = _medallion_clear()


## 逐字显示时把呈现区交给文字框（设施快照变了、换页时调用）。RC-208：页的行数多于框放得下的行数时（交易所行情表），
## 对白框连同名牌、像章往上撑高到放下为止，最多再高 MAX_GROW 倍原高；页变短、收页后下一帧还原。
## RC-413：按整页最终内容量，换页时一次到位；分类菜单开着时换页快照不变，靠 page_changed 补做（本帧末尾一次）。
func fit_text(text_box: GameTextBox) -> void:
	_text_box = text_box
	if not text_box.page_changed.is_connected(_page_changed):
		text_box.page_changed.connect(_page_changed)
	if _grown != 0.0:
		_grow(-_grown)
	if not visible:
		return
	if not text_box.active:
		FacilityChrome.fit_line(self)
		return
	_hand_text(text_box)
	var extra: float = text_box.overflow_height()
	if extra <= 0.0:
		return
	_grow(minf(ceilf(extra), dialogue.size.y * MAX_GROW))
	_hand_text(text_box)


func _page_changed() -> void:
	if not _refit_queued:
		_refit_queued = true
		_refit.call_deferred()


func _refit() -> void:
	_refit_queued = false
	if is_instance_valid(_text_box):
		fit_text(_text_box)


func _hand_text(text_box: GameTextBox) -> void:
	text_box.presentation_area = Rect2(dialogue.position, dialogue.size)
	clear_text(text_box)
	text_box._layout()


func _grow(delta: float) -> void:
	dialogue.position.y -= delta
	dialogue.size.y += delta
	_plate_home.position.y -= delta
	_grown += delta
	_place_medallion()


## RC-165：像章在场时正文左边让到像章右侧。
func _medallion_clear() -> float:
	if not is_instance_valid(medallion) or not medallion.visible:
		return 0.0
	return DialogMedallion.TEXT_LEFT * _hd_k


## 像章挂在对白框左上，名牌从它右侧伸出、左端藏在像章后面；没有像章时名牌回原位（§6.1.1）。
func _place_medallion() -> void:
	if not is_instance_valid(dialogue) or _plate_box == null:
		return
	var k: float = _hd_k
	if medallion.visible:
		medallion.place(dialogue.position, k)
		var plate: Rect2 = DialogMedallion.plate_rect(dialogue.position, k)
		var style: StyleBox = _plate_box.duplicate()
		style.set_content_margin(SIDE_LEFT, DialogMedallion.PLATE_HIDDEN * k)
		style.set_content_margin(SIDE_RIGHT, 0.0)
		nameplate.add_theme_stylebox_override(&"normal", style)
		nameplate.position = plate.position
		nameplate.size = plate.size
	else:
		nameplate.add_theme_stylebox_override(&"normal", _plate_box)
		nameplate.position = _plate_home.position
		nameplate.size = _plate_home.size
	# 说话人在台词印出后才换时，正文左边距跟着像章改。
	var area: StyleBoxEmpty = line.get_theme_stylebox(&"normal") as StyleBoxEmpty
	if area != null and line.theme != null:
		var panel: StyleBox = line.theme.get_stylebox(&"panel", &"PanelContainer")
		area.set_content_margin(SIDE_LEFT, maxf(panel.get_margin(SIDE_LEFT), _medallion_clear()))
	_place_hints()  # C3：框撑高、像章出现后提示条跟着让到最高点上方


## 船只信息面板：选中某船时显示其摘要；value 为菜单选项值（船 uid）。
func show_ship(value: int, menu_id: StringName) -> void:
	var summary: Dictionary = ship_summary.call(value, menu_id) if ship_summary.is_valid() else {}
	ship_info.show_summary(summary, _hd_origin, _hd_k)


func _refresh_line() -> void:
	line.text = _spoken
	line.position = dialogue.position
	line.size = dialogue.size
	line.visible = dialogue.visible and not line.text.is_empty() and covers.is_empty()


func set_submenu(value: bool) -> void:
	submenu = value
	shade.visible = value
	fit_area()


## 满幅确认稿优先安全容纳；80%共同收缩，125/150%超出安全区的部分统一夹取。
## 字号和触点的物理点下限另行保留，长菜单用滚动承接，不改变规则选项。
func design_area() -> Rect2:
	var design: Rect2 = DisplayLayout.design_rect(get_viewport().get_visible_rect().size)
	var size: Vector2 = design.size * minf(UiScale.user_factor, 1.0)
	return Rect2(design.get_center() - size * 0.5, size)


func layout_scale() -> float:
	return design_area().size.x / 1280.0


func fit_area() -> void:
	if not is_instance_valid(background) or not visible or background.texture == null:
		return
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var design: Rect2 = design_area()
	if not design.has_area():
		return
	var origin: Vector2 = design.position
	var scale: float = layout_scale()
	background.position = Vector2.ZERO
	background.size = viewport
	shade.position = Vector2.ZERO
	shade.size = viewport
	gamble.position = Vector2.ZERO
	gamble.size = viewport
	_fit_hd(origin, scale)
	# RC-300：_fit_hd 把撑高的对白框复位（_grown 清零），宿主这一帧可能因快照没变不再交区域；
	# 这里补交，正文不留在旧区域浮到框上方。
	if is_instance_valid(_text_box):
		fit_text(_text_box)


## 对话框：不透明羊皮纸（A3 通-02，纸面板 panel.s，按界面倍率重缩，见 _paper_dialog）；
## 缺切图时退回细金线框（方案乙，用户 2026-11-02）。
func _dialog_box(art: ArtResolver) -> StyleBox:
	if HdWidgets.has_cut(art, "panel.s"):
		return HdPaper.panel(art, _hd_k, Vector2.ZERO)
	return UiSkinHd.thin(art, &"hd2d.dialog.frame")


## 羊皮纸对白框随界面倍率重缩（只在倍率变了时重建）。
func _paper_dialog(k: float) -> void:
	if is_equal_approx(_paper_k, k) or _art == null:
		return
	_paper_k = k
	dialogue.add_theme_stylebox_override("panel", _dialog_box(_art))


## ui-hd2d.md §6.1：版式按 1920×1080 的矩形写，k 把 1920 像素换算成当前像素。
func _fit_hd(origin: Vector2, scale: float) -> void:
	var k: float = scale / 1.5
	_hd_origin = origin
	_hd_k = k
	_paper_dialog(k)
	status.hide()
	hd_bar.show()
	# A3 通-02：与城市（A2）同一条满宽羊皮纸顶栏，同样按安全区与界面倍率摆，右端让出偏好齿轮一格；
	# 左端是设施图标＋“港名－设施名”。
	hd_bar.parchment = true
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	var bar_k: float = UiScale.factor / 1.5
	hd_bar.position = safe.position + TOP_BAR.position * bar_k
	hd_bar.size = Vector2(
		safe.size.x - TOP_BAR.position.x * 2.0 * bar_k - PreferenceGear.slot_width(),
		TOP_BAR.size.y * bar_k
	)
	var right: Array[String] = [date_label.text, money_label.text]
	var icon_keys: Array[String] = [
		"facility." + String(FacilityChrome.bar_icon(facility, region)),
		"status.date",
		"status.gold"
	]
	hd_bar.set_fields(heading.text, right, {}, icon_keys)
	# #416 第二轮：HD 下不用顶栏外的齿轮，偏好入口由宿主放在与港口一致的位置。
	settings_button.hide()
	# 半身立绘放置正方形，超出画面的部分裁掉；下半身由对话框压住。
	clerk.position = origin + Vector2(1152, 196) * k
	clerk.size = Vector2(880, 880) * k
	if facility == &"palace":
		clerk.position = origin + Vector2(520, 196) * k
	# 用户 2026-11-08：立绘只画到腰，截断边不能露出来。店员下沿不全在对话框里，至少落到屏幕底边；
	# 设计区在 16:10、4:3 等窗口里上下居中，底下会空出一条，整张下移补上。
	# 主导 11-17 君主胸像、11-21 店员普查：店员图都是 512 方胸像，底下有 4～7 行透明；对白框下沿到屏幕底边
	# 还有一条缝（设计 24 像素），截断线会从缝里露出来。一律按 BUST_BLEED 把下沿压出屏幕底边
	# （君主胸像推近 1.25 倍、以下沿为轴时也不露截断边和底下的地毯）。
	clerk.position.y = maxf(
		clerk.position.y, get_viewport_rect().size.y - clerk.size.y * (1.0 - BUST_BLEED)
	)
	# 主导 11-19：定稿帧 10 女侍在老板左前方、不压老板，三档一致；脸中线落在设计稿 1045 列（帧 10 约 1060）。
	barmaid.position = origin + Vector2(660, 216) * k
	barmaid.size = Vector2(760, 760) * k
	# A3 酒-10（主导 11-18，立绘下沿必须遮住）：女侍菜单下对白框可能空着，胸像（512 方图，底下约 4 像素透明）
	# 下沿要压出屏幕底边。头顶位置不动、以中线为轴放大，构图同定稿帧 10。
	var reach: float = (get_viewport_rect().size.y - barmaid.position.y) / (1.0 - BARMAID_BLEED)
	if reach > barmaid.size.y:
		barmaid.position.x -= (reach - barmaid.size.x) * 0.5
		barmaid.size = Vector2(reach, reach)
	# §6.1 通用位置。主导 11-19：酒馆也用标准右侧窄框（与招募卡帧 04、王宫、交易所一致），
	# 不再照定稿帧 10 加宽，左下角留给提示条与短讯；女侍、店员立绘压在框后。
	dialogue.position = origin + Vector2(752, 872) * k
	dialogue.size = Vector2(1152, 184) * k
	nameplate.add_theme_font_override(&"font", UiSkinHd.font(true))
	nameplate.add_theme_font_size_override(&"font_size", ceili(UiSkinHd.MENU_SIZE * scale))
	nameplate.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nameplate.size = Vector2(240, 52) * k
	# 用户 10-29：卡片只压住对话框边框（PLATE_OVERLAP），不盖正文；卡片按字形撑高时整体往上长。
	var plate_height: float = maxf(nameplate.size.y, nameplate.get_combined_minimum_size().y)
	nameplate.position = Vector2(
		origin.x + 776 * k, dialogue.position.y - plate_height + PLATE_OVERLAP * k
	)
	_plate_home = Rect2(nameplate.position, nameplate.size)
	_grown = 0.0
	_place_medallion()
	# 提示条在命令列下方左下角；万一与对白框（含像章、名牌）相交，贴到对白框上方：
	# 左缘与对白框对齐，底边离像章、名牌上沿留 HINT_GAP。
	_hint_left = origin.x + 24.0 * k
	_hint_k = k
	_hints_right = covers.any(
		func(cover: Control) -> bool: return cover is UiScreen and (cover as UiScreen).hints_right()
	)
	_hint_edge = DisplayLayout.safe_rect(get_viewport_rect().size).end.x - 24.0 * k
	_place_hints()
	shade.visible = submenu
	BankLedger.fit(self)


## 提示条摆在命令列下方左下角；只在对白框真的显示时，万一与对白框相交才贴到对白框上方。RC-451：设施名单
## （闲聊等）没有台词、对白框不显示，150% 时提示条却按对白框位置被抬到画面中部，压在人物卡下面。
func _place_hints() -> void:
	if _hint_left <= 0.0 or not is_instance_valid(key_hints) or not is_instance_valid(dialogue):
		return
	if not is_instance_valid(nameplate) or not is_instance_valid(medallion):
		return
	key_hints.fit_left(
		DisplayLayout.safe_rect(get_viewport_rect().size), UiScale.factor / 1.5, _hint_left
	)
	var box: Rect2 = Rect2(dialogue.position, dialogue.size).merge(nameplate.get_rect())
	if medallion.visible:
		box = box.merge(medallion.get_rect())
	# 整屏子画面盖着对白框时（covers），提示条不必让到对白框上方。
	if covers.is_empty() and dialogue.visible and key_hints.get_rect().intersects(box):
		key_hints.position = Vector2(
			dialogue.position.x, box.position.y - key_hints.size.y - HINT_GAP * _hint_k
		)
	_align_hints()


## 盖着的整屏要求时（UiScreen.hints_right），提示条右缘贴安全区右边；提示内容换了宽度变了也跟着贴。
func _align_hints() -> void:
	if _hints_right:
		key_hints.position.x = roundf(_hint_edge - key_hints.size.x)
	var guard: HintGuard = get_node_or_null(^"HintGuard") as HintGuard
	if guard != null:
		guard.settle(key_hints.position, _hint_k)


## 王宫路径由shared/index稳定港口alias映射；代码不携带城市ID分支。
static func background_key(
	kind: StringName, tileset: int, port_key: StringName = &""
) -> StringName:
	if kind == &"palace":
		return StringName("facility:palace:" + String(port_key))
	return StringName("facility:%s_%d" % [kind, tileset])


## RC-360：背景按港口文化区细分——<底图>:<文化区>（如 facility:supply_port_3:china）登记了就用它，没登记
## 退回原底图。图块组 3 的补给港里有中、日、南欧文化区的港（旅顺、北海道、贝尔格莱德），原底图是热带棕榈茅屋，
## 与街景对不上。王宫底图本来就按港取，不再细分。气候、时段后缀加在细分后的底图上。
static func regional_background(
	art: ArtResolver, base: StringName, port_key: StringName
) -> StringName:
	if String(port_key).is_empty() or String(base).begins_with("facility:palace:"):
		return base
	var culture: StringName = Hd2dSceneDesc.new().culture_region(String(port_key), &"")
	if culture.is_empty():
		return base
	var regional: StringName = StringName(String(base) + ":" + String(culture))
	return regional if indexed(art, regional) else base


## RC-147：背景的气候与时段变体 <底图>_<气候>_<时段>、<底图>_<气候>、<底图>_<时段>，取第一个登记过的；
## 白天不加时段后缀。气候优先于时段：寒带只缺夜景时用寒带白天图，不退回热带夜景。
static func background_variant(
	art: ArtResolver, base: StringName, climate: StringName, time: StringName
) -> StringName:
	var suffixes: Array[String] = []
	var timed: bool = not time.is_empty() and time != &"day"
	if not climate.is_empty():
		if timed:
			suffixes.append("_%s_%s" % [climate, time])
		suffixes.append("_" + String(climate))
	if timed:
		suffixes.append("_" + String(time))
	for suffix: String in suffixes:
		var id: StringName = StringName(String(base) + suffix)
		if indexed(art, id):
			return id
	return base


## 宿主在 open_facility 前按当前设施与钟点设定女侍立绘、王宫君主、climate、lighting（宿主快照含钟点，过时段会重画）。
## RC-147：寒带补给港换寒带背景与守备兵；背景随规则色表的时段换黄昏、夜景。缺服务的独立宿主按白天。
func set_place(art: ArtResolver, ctx: FlowContext, current: FacilitySession, tileset: int) -> void:
	barmaid_id = PortraitIds.pub_barmaid(art, ctx, current, tileset)
	var world: WorldService = ctx.services.world as WorldService if ctx.services != null else null
	var owner: int = world.get_port_owner(current.port_id) if world != null else -1
	monarch_id = monarch_portrait(StageResolver.palace_monarch(ctx.state, owner))
	climate = _scene_desc.port_climate(String(ctx.data.key_of(&"ports", current.port_id)))
	lighting = &"day"
	if ctx.services != null and ctx.services.city != null and ctx.services.calendar != null:
		lighting = lighting_for(
			ctx.services.city.get_palette_selection(ctx.services.calendar.get_clock())
		)
	light_tint = tint_for(_scene_desc, lighting)
	BankLedger.attach(self, ctx)


## 时段 → 立绘乘色：白天白色，黄昏取光照预设 evening、夜晚取 night 的 sprite_tint。
static func tint_for(desc: Hd2dSceneDesc, time: StringName) -> Color:
	if time == &"day" or time.is_empty():
		return Color.WHITE
	var preset_key: StringName = &"evening" if time == &"dusk" else &"night"
	return Hd2dLightPreset.from_desc(desc.lights(), preset_key).sprite_tint


## 规则色表选择（ScenePaletteRules）→ 设施背景时段：夜晚 night、傍晚 dusk，早晨、白天与雾天用白天图。
## C4：映射只在核心一处（StageResolver.daypart）。
static func lighting_for(selection: Vector2i) -> StringName:
	return StageResolver.daypart(selection)


func set_reserved_rect(value: Rect2) -> void:
	if _reserved_rect != value:
		_reserved_rect = value
		fit_area()


func menu_area(sub: bool) -> Rect2:
	var design: Rect2 = design_area()
	if not design.has_area():
		return Rect2()
	var scale: float = layout_scale()
	# §6.1 左侧命令面板 (24,128,368,…)；§6.4 商品列表 (16,136,560,448)。
	var k: float = scale / 1.5
	if sub and (String(current_menu) in UiSkinHd.SHIP_MENUS or ship_info.visible):
		# §6.6 选船：(16,136,400,576)，放得下六字船名加序号（RC-220），信息面板在右 (432,216)。
		return Rect2(design.position + Vector2(16, 136) * k, Vector2(400, 576) * k)
	if sub:
		return Rect2(design.position + Vector2(16, 136) * k, Vector2(560, 448) * k)
	if facility == &"pub":
		# 根菜单去掉女侍标价后按七字长项收窄，保留女侍、赌博等子层原有的排版空间。
		var width: float = 368.0 if current_menu == &"facility.pub" else 488.0
		return Rect2(design.position + Vector2(40, 136) * k, Vector2(width, 560) * k)
	return Rect2(design.position + Vector2(24, 128) * k, Vector2(368, 704) * k)


func _money_caption(value: int, separator: String = ",") -> String:
	return money_caption(value, separator)


## 资金千位分隔；HD 顶栏与设施状态栏共用。
static func money_caption(value: int, separator: String = ",") -> String:
	var digits: String = str(absi(value))
	var result: String = ""
	for index: int in digits.length():
		if index > 0 and (digits.length() - index) % 3 == 0:
			result += separator
		result += digits[index]
	return ("-" if value < 0 else "") + result


func _picture(parent: Node, pixel: bool = true) -> TextureRect:
	var picture: TextureRect = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = (
		CanvasItem.TEXTURE_FILTER_NEAREST if pixel else CanvasItem.TEXTURE_FILTER_LINEAR
	)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if pixel:
		UiScale.control_minimum(picture, Vector2(40, 40))
	parent.add_child(picture)
	return picture


func _label(parent: Node) -> Label:
	var result: Label = Label.new()
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(result)
	return result


func set_dialog_speaker(active: bool, display_name: String, stable_id: StringName = &"") -> void:
	var page: int = page_token.call()
	if not active and _dialog_speaker_active and page != 0:
		_held_page = page
		_held_speaker = [active, display_name, stable_id]
		set_process(true)
		return
	_set_speaker(active, display_name, stable_id)


func _set_speaker(active: bool, display_name: String, stable_id: StringName) -> void:
	_held_page = 0
	_dialog_speaker_active = active
	_dialog_speaker = display_name
	_dialog_speaker_id = stable_id if active else &""
	monarch_speaking = active and not monarch_id.is_empty() and stable_id == monarch_id
	if monarch_speaking and facility == &"palace":
		palace_audience = true  # 同一句起换君主立绘；推近由 PalaceAudience 跟上。
	_apply_speaker()


func _process(_delta: float) -> void:
	if _held_page == 0:
		set_process(false)
		return
	var page: int = page_token.call()
	if page == _held_page:
		return
	var held: Array = _held_speaker
	_held_page = 0
	set_process(false)
	var active: bool = held[0]
	var display_name: String = held[1]
	var stable_id: StringName = held[2]
	_set_speaker(active, display_name, stable_id)


func set_narrating(value: bool) -> void:
	_narrating = value
	_sync_nameplate()


## RC-165：HD 皮肤的设施对白挂像章，DialogPortraits 不再画小立绘框。
func medallion_active() -> bool:
	return is_visible_in_tree()


## 像章里该放谁的脸：有立绘说话人放他；没有就是店员（酒馆女侍在场时是女侍）在说。
func medallion_portrait() -> StringName:
	if _dialog_speaker_active and not _dialog_speaker_id.is_empty():
		if _dialog_speaker_id == _stand_in and not clerk_id.is_empty():
			return clerk_id
		return _dialog_speaker_id
	if is_instance_valid(barmaid) and barmaid.visible and not barmaid_id.is_empty():
		return barmaid_id
	return _clerk_face if not _clerk_face.is_empty() else clerk_id


func _apply_speaker() -> void:
	if not is_instance_valid(nameplate):
		return
	var host: String = (
		barmaid_caption
		if is_instance_valid(barmaid) and barmaid.visible and not barmaid_caption.is_empty()
		else _facility_caption
	)
	# RC-123～125（方案 B）：有立绘却没有名字的说话人（如大副先说）名牌退回设施称呼，不空着；
	# 随机脸由宿主给“酒客”（RC-165），不走这里。
	var named: bool = _dialog_speaker_active and not _dialog_speaker.is_empty()
	nameplate.text = _dialog_speaker if named else host
	if is_instance_valid(medallion):
		medallion.show_face(DialogMedallion.face_for(_art, medallion_portrait()))
	_sync_nameplate()


## 独立画布不借用祖先的可见性；设施结束或剧情接管时同步收起名牌。
func _sync_nameplate() -> void:
	if is_instance_valid(nameplate):
		nameplate.visible = (
			is_visible_in_tree()
			and covers.is_empty()
			and not nameplate.text.is_empty()
			and dialogue.visible
			and not _narrating
		)
		# RC-175：有名字却没有立绘的说话人（如王宫侍从）不借店员的脸，不显示像章、正文不让位。
		var faceless: bool = (
			_dialog_speaker_active
			and not _dialog_speaker.is_empty()
			and _dialog_speaker_id.is_empty()
		)
		medallion.visible = (
			nameplate.visible
			and not faceless
			and medallion.face.texture != null
			and medallion.mask.texture != null
		)
		_place_medallion()
