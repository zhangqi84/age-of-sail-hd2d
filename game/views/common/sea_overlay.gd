# #125：只投影领域事件。KAO映射证据CH53068/111258（SHA5854c3fc）。
# 2026-11-02（用户批准）：海上奇异事件按 picture_id 从 shared 集取现代插图，不再要求色表绑定标记；
# 缺图时不弹灰色占位，图片框直接收起。发现物、宝箱由随后的发现物卡显示插图，这里不再另弹。
class_name SeaOverlay
extends CanvasLayer
signal info_requested
## #326：海上侧栏 MENU27/28/29 的点击入口（organization/command/menu）；MENU26 仍走 info_requested。
signal sidebar_requested(action: StringName)
## 插图框显隐（定稿帧 21：显示期间 HUD 收起左上“菜单”钮）。
signal picture_toggled(shown: bool)
## 中文26208海上侧栏第9..12行自上而下为MENU26..29；按钮列沿用该顺序。
const SIDEBAR_ACTIONS: Array[StringName] = [&"info", &"organization", &"command", &"menu"]
const IMAGE_EVENTS: Array[StringName] = [&"world.sea_event"]
## RC-397：盖住海图的整屏画面（事件插图、剧情演出）加入这个组并提供 covers_sea()；
## 海上导航叠层（航点圆环、虚线、船圈，第 8 层）据此整层收起。
const COVER_GROUP: StringName = &"sea_cover"
## 只记录、收起图片框的事件；发现物三件由发现物卡出图。
const NOTICE_EVENTS: Array[StringName] = [
	&"world.discovered",
	&"world.discovery_chest",
	&"world.discovery_card",
	&"world.weather_changed",
	&"world.port_discovered",
	&"world.lookout_notice",
	&"world.fame_changed",
	&"world.sea_view",
	&"voyage.departed",
	&"voyage.moved",
	&"voyage.arrived",
	&"voyage.landed"
]
## A2 海上定稿帧 21 画框外边长，1920 设计值。
## 用户 2026-11-20 改定稿：大图放在画面中央（不再靠右上），在对白框以上的区域里水平、垂直居中。
const HD_SIDE: float = 600.0
## HD 海上两行对白框上沿约在安全区高度的这个比例处（实拍：1920 档 864/1080=0.800，1280 档 565/720=0.785）；
## 取两档之间，画框在资源栏下沿与对白框上沿之间的垂直居中误差两档都在 4 像素内（复拍 65ff0f110：差 3、3.5）。
## 有意不跟随对白框实际矩形：插图先于正文弹出，框高随每页行数变，跟随会让画框翻页时上下跳；
## 三行正文的框更高，用例 test_centered_picture_clears_sea_dialog 核对两行、三行都不压框。
## 字号下限、对白框版式或别的语言让框变高时，要重量两档实测值并改这里。
const HD_TEXT_TOP: float = 0.795
## 画框：与全局一致的细金线框（方案乙，用户 2026-11-02），画心垫深底、1 像素内暗线。
const FRAME_BACK: Color = Color("140d08")
## 海图压暗：定稿帧 21 海面与陆地约为平时六成亮度。
const DIM: Color = Color(0, 0, 0, 0.42)
var info_button: Button
## 侧栏按钮列，下标同 SIDEBAR_ACTIONS；第 0 个即 info_button。
var sidebar_buttons: Array[Button] = []
var resolver: ArtResolver
var last_event: GameEvent
var picture: TextureRect
var protected_rect: Rect2
var preferences_rect: Rect2
var _panel: PanelContainer
var _mat: PanelContainer
var _dim: ColorRect
var _warned: Dictionary = {}
var _last_overlap_layout: Array = []


func _ready() -> void:
	layer = 0
	add_to_group(COVER_GROUP)
	for action: StringName in SIDEBAR_ACTIONS:
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		UiScale.touch_minimum(button)
		UiScale.control_font(button, 16)
		button.hide()
		add_child(button)
		if action == &"info":
			button.pressed.connect(func() -> void: info_requested.emit())
		else:
			button.pressed.connect(func() -> void: sidebar_requested.emit(action))
		sidebar_buttons.append(button)
	info_button = sidebar_buttons[0]
	# 定稿帧 21：插图显示期间海图压暗（插图与对白框不压；HUD 由 SeaMenu.quiet 压暗）。
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = DIM
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.hide()
	add_child(_dim)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_mat = PanelContainer.new()
	_mat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_mat)
	_style_frame()
	picture = TextureRect.new()
	# 插图是 512×512 的现代绘图，缩小显示用线性过滤。
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat.add_child(picture)
	_panel.hide()
	_panel.visibility_changed.connect(_on_picture_toggled)
	get_viewport().size_changed.connect(_layout)
	_layout()


## 侧栏按钮套用 UI 皮肤（羊皮纸按钮框、深褐字、选中态不用白字），与界面按钮一致、不透明。
func set_skin(skin: Theme) -> void:
	for button: Button in sidebar_buttons:
		button.theme = skin
	_layout()


func _info_visible() -> bool:
	return sidebar_buttons.any(func(button: Button) -> bool: return button.visible)


func set_info_available(available: bool) -> void:
	for button: Button in sidebar_buttons:
		button.visible = available
	_layout()


## 侧栏按钮列的整体矩形（全局坐标）。
func sidebar_rect() -> Rect2:
	var result: Rect2 = info_button.get_global_rect()
	for button: Button in sidebar_buttons:
		result = result.merge(button.get_global_rect())
	return result


func refresh_ui_scale() -> void:
	_style_frame()
	_layout()


func on_event(event: GameEvent) -> void:
	if event.type not in IMAGE_EVENTS and event.type not in NOTICE_EVENTS:
		return
	last_event = event
	if event.type in IMAGE_EVENTS:
		_show_picture(event)
	elif event.type not in [&"world.fame_changed", &"world.sea_view"]:
		clear_picture()
	# 所有文字仍由流程show_text/confirm显示；这里不追加问答或消耗随机。


func _show_picture(event: GameEvent) -> void:
	picture.texture = null
	# 资源契约：调用方给稳定 ID（如 sea_event:kraken），不从正文/实体 ID 猜图。
	var picture_id: String = event.data.get("picture_id", "")
	if resolver != null and not picture_id.is_empty():
		# hd2d.md §11.4 V0：按稳定 ID 走 shared 集。
		picture.texture = resolver.resolve(StringName(picture_id), &"shared") as Texture2D
	if picture.texture == null:
		_panel.hide()
		var key: String = String(event.type) + ":" + picture_id
		if not _warned.has(key):
			_warned[key] = true
			Diagnostics.warn(
				&"view.event_picture_unbound", {"event": event.type, "picture_id": picture_id}
			)
		return
	_style_frame()
	_panel.show()
	_layout()


## 事件插图正显示着（COVER_GROUP 约定）。
func covers_sea() -> bool:
	return _panel != null and _panel.visible


func _on_picture_toggled() -> void:
	_dim.visible = _panel.visible
	picture_toggled.emit(_panel.visible)


func clear_picture() -> void:
	picture.texture = null
	_panel.hide()


func set_protected_rect(value: Rect2) -> void:
	protected_rect = value
	_layout()


func set_preferences_rect(value: Rect2) -> void:
	preferences_rect = value
	_layout()


func _layout() -> void:
	if not is_instance_valid(_panel):
		return
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	# 现代入口：原版侧栏四行（MENU26..29）自上而下排成一列，同宽；整列在安全区中部避让偏好和
	# 事件图片，不复制DOS侧栏像素框。视窗太矮时依次退为 2×2、一行，最后夹在安全区内。
	var cell: Vector2 = Vector2.ZERO
	for button: Button in sidebar_buttons:
		button.reset_size()
		cell = cell.max(button.size)
	var gap: float = UiScale.px(8)
	var count: int = sidebar_buttons.size()
	var best: Vector2 = safe.position
	var least: float = INF
	var columns: int = 1
	var column: Vector2 = Vector2.ZERO
	for across: int in [1, 2, count]:
		var down: int = ceili(float(count) / across)
		var shape: Vector2 = Vector2(
			cell.x * across + gap * (across - 1), cell.y * down + gap * (down - 1)
		)
		var right: float = safe.end.x - shape.x - gap
		var candidates: Array[Vector2] = [
			Vector2(right, safe.position.y + (safe.size.y - shape.y) * 0.5),
			Vector2(right, safe.end.y - shape.y - gap),
			Vector2(safe.position.x + gap, safe.position.y + (safe.size.y - shape.y) * 0.5)
		]
		for point: Vector2 in candidates:
			var rect: Rect2 = Rect2(point, shape)
			if not safe.encloses(rect) or rect.intersects(preferences_rect):
				continue
			var overlap: float = rect.intersection(protected_rect).get_area()
			if overlap < least:
				least = overlap
				best = point
				columns = across
				column = shape
		if least < INF:
			break
	if least == INF:
		columns = count
		column = Vector2(cell.x * count + gap * (count - 1), cell.y)
		best = Vector2(
			clampf(safe.end.x - column.x - gap, safe.position.x, safe.end.x),
			clampf(safe.end.y - column.y - gap, safe.position.y, safe.end.y)
		)
	for index: int in count:
		sidebar_buttons[index].size = cell
		sidebar_buttons[index].position = (
			best + Vector2((cell.x + gap) * (index % columns), (cell.y + gap) * (index / columns))
		)
	var geometry: Array = [safe, protected_rect, preferences_rect, column]
	if least > 0.0 and geometry != _last_overlap_layout:
		Diagnostics.warn(&"ui.sea_info_button_overlap")
	_last_overlap_layout = geometry
	_layout_picture(safe)


## 插图画框（用户 2026-11-20：大图放画面中央）：画框固定在安全区中线这一列，区域是安全区顶到 HD 对白框
## 上沿（HD_TEXT_TOP）。压在这一列上方的占用区（顶栏等）把上沿往下推、压在下方的把下沿往上推，然后在剩下的
## 高度里垂直居中。左右两侧的占用区（齿轮、舰队栏）不在这一列里就不挪画框。边长不超过 HD_SIDE，
## 高度不够时跟着缩，太小就收起。插图是事件演出的主角，不再避让船位。
func _layout_picture(safe: Rect2) -> void:
	var margin: float = UiScale.px(16)
	var k: float = UiScale.factor / 1.5
	var top: float = safe.position.y + margin
	var bottom: float = safe.position.y + safe.size.y * HD_TEXT_TOP - margin
	var side: float = minf(HD_SIDE * k, safe.size.x - margin * 2.0)
	var blocked: Array[Rect2] = [preferences_rect]
	blocked.append_array(GameHud.reserved_rects())
	if _info_visible():
		blocked.append(sidebar_rect())
	var middle: float = safe.get_center().x
	for other: Rect2 in blocked:
		if other.size == Vector2.ZERO:
			continue
		if other.end.x <= middle - side * 0.5 or other.position.x >= middle + side * 0.5:
			continue
		if other.get_center().y < (top + bottom) * 0.5:
			top = maxf(top, other.end.y + margin)
		else:
			bottom = minf(bottom, other.position.y - margin)
	side = minf(side, bottom - top)
	if side < _panel.get_combined_minimum_size().x + UiScale.px(64):
		_panel.hide()
		return
	var center: Vector2 = Vector2(middle, (top + bottom) * 0.5)
	_panel.position = (center - Vector2(side, side) * 0.5).round()
	_panel.size = Vector2(side, side).round()


func _style_frame() -> void:
	var mat: StyleBoxFlat = StyleBoxFlat.new()
	mat.bg_color = FRAME_BACK
	# 定稿帧 21：HD 皮肤套棕色木画框（dialog.frame，自带内金线）；缺切图时退回细金线框。
	if resolver != null and HdWidgets.has_cut(resolver, "dialog.frame"):
		var wood: StyleBoxTexture = UiSkin.box(resolver, &"hd2d.dialog.frame")
		for side: int in 4:
			wood.set_content_margin(side, wood.get_texture_margin(side))
		_panel.add_theme_stylebox_override(&"panel", wood)
		_mat.add_theme_stylebox_override(&"panel", mat)
		return
	var frame: HdPanelStyle = HdPanelStyle.new()
	frame.k = UiScale.factor / 1.5
	frame.set_content_margin_all(UiScale.px(10))
	_panel.add_theme_stylebox_override(&"panel", frame)
	mat.border_color = HdPanelStyle.INNER
	mat.set_border_width_all(1)
	mat.set_content_margin_all(1)
	_mat.add_theme_stylebox_override(&"panel", mat)
