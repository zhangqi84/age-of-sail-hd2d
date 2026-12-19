# A3 ②b T5 信息卡／结果卡（定稿帧 07 国家情报卡的版式）：羊皮纸卡、顶部卷轴标题、标题旁国旗或火漆，
# 段落依次为两栏、表（行首小图、红字、行尾纸签）、正文行、细线。只读，任意键或点击收起。
# 接管 InfoCardSpec；收起时交回 Choice.answer(0)。
class_name InfoCardView
extends UiScreen

## 1920 基准：设施子面板区（命令列右侧）与居中卡的宽度。
const PANEL: Rect2 = Rect2(412, 152, 716, 700)
const CENTER_WIDTH: float = 760.0
const PAD: Vector2 = Vector2(44, 36)
const CREST_SIZE: Vector2 = Vector2(72, 48)
const ICON_SIZE: Vector2 = Vector2(54, 36)
const WARN_INK: Color = Color("a02416")
## 定稿帧 09 卷轴卡：宽 556（1920 基准），整张按宽等比缩放后九宫切：上杆、下杆连火漆不变形，
## 中段纸面随内容收短（行少的签不留大片空白），最高到整张原比例；正文只放在纸面。
const SCROLL_WIDTH: float = 556.0
const SCROLL_TOP: float = 96.0
## 纸面在卷轴图里的内缩（按图宽、图高的比例）：左右、上、下（火漆顶端以上）。
const SCROLL_INSET: Vector3 = Vector3(0.17, 0.13, 0.30)
## 九宫切线（按图宽、图高的比例）：左右、上（上杆与金线）、下（金线、火漆与下杆）。
const SCROLL_SLICE: Vector3 = Vector3(0.16, 0.12, 0.29)
const SCROLL_CREST: Vector2 = Vector2(84, 84)

## 按宽缩好的卷轴图（键：原图 RID 与像素宽）；九宫切要在原尺寸上切，不能靠 StyleBox 缩放。
static var _scaled: Dictionary = {}

var _spec: InfoCardSpec
var _art: ArtResolver
var _panel: PanelContainer
var _column: VBoxContainer
## 卷轴卡展开时把设施对白框调成全透明（显隐每帧由协调器按台词重算，这里只动透明度），收卷后还原。
var _dialogue_alpha: float = -1.0
## 这张卡是不是卷轴卡（_fit 按它定宽、贴上沿）。
var _on_scroll: bool = false
var _hints: HdKeyHints


func _ready() -> void:
	# 尺寸由 _fit 按视口给（不用全屏锚点：父节点可能没有尺寸）。
	# 模态：整屏接住点击，点哪里都收起，不漏给底下的设施菜单。
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(_on_click)
	_panel = PanelContainer.new()
	_panel.name = "InfoCard"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_column = VBoxContainer.new()
	_panel.add_child(_column)
	UiScale.listen(_rebuild)
	_panel.minimum_size_changed.connect(_fit, CONNECT_DEFERRED)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is InfoCardSpec or HdMenuLayout.art == null:
		return false
	_spec = menu as InfoCardSpec
	_art = HdMenuLayout.art
	show()
	_rebuild()
	return true


func spec() -> InfoCardSpec:
	return _spec


## 卷轴卡（签文卡）就是全文：展开时对白框连同名牌、像章一起收起，不重复同一句话、不压卷轴。
func covers_dialogue() -> bool:
	return _spec != null and not _spec.backdrop.is_empty()


## 父类先把名牌、像章、留着的台词让开；这里再把对白框底调成透明或还原。
func _notification(what: int) -> void:
	if what != NOTIFICATION_VISIBILITY_CHANGED or not covers_dialogue() or host == null:
		return
	var view: FacilityView = host.facility_view
	if not is_instance_valid(view) or not is_instance_valid(view.dialogue):
		return
	if is_visible_in_tree():
		if _dialogue_alpha < 0.0:
			_dialogue_alpha = view.dialogue.modulate.a
		view.dialogue.modulate.a = 0.0
	elif _dialogue_alpha >= 0.0:
		view.dialogue.modulate.a = _dialogue_alpha
		_dialogue_alpha = -1.0


## 任意键或鼠标点击收起（确认、取消、方向键都算）。
func handle_input(event: InputEvent) -> bool:
	if event.is_echo() or not event.is_pressed():
		return false
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton:
		_dismiss()
		return true
	return false


func _on_click(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed:
		accept_event()
		_dismiss()


func _dismiss() -> void:
	if visible:
		host.submit(Choice.answer(0))


func _k() -> float:
	return UiScale.factor / 1.5


func owns_hints() -> bool:
	return visible and not (is_instance_valid(host.facility_view) and host.facility_view.visible)


func _rebuild() -> void:
	if not visible or _spec == null:
		return
	var k: float = _k()
	if _hints != null:
		_hints.hide()
	if owns_hints():
		if _hints == null:
			_hints = HdKeyHints.detail(host, _art)
			add_child(_hints)
		_hints.show()
		_hints.fit(DisplayLayout.safe_rect(get_viewport_rect().size), k)
	for child: Node in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	var style: StyleBoxTexture = ParchmentSkin.panel(_art, k)
	style.content_margin_left = PAD.x * k
	style.content_margin_right = PAD.x * k
	style.content_margin_top = PAD.y * k
	style.content_margin_bottom = PAD.y * k
	var scroll: Texture2D = _scroll_texture()
	_on_scroll = scroll != null
	if scroll != null:
		var width: int = roundi(SCROLL_WIDTH * k)
		var paper: Texture2D = _scaled_scroll(scroll, width)
		var side: Vector2 = Vector2(paper.get_width(), paper.get_height())
		style = StyleBoxTexture.new()
		style.texture = paper
		style.texture_margin_left = side.x * SCROLL_SLICE.x
		style.texture_margin_right = side.x * SCROLL_SLICE.x
		style.texture_margin_top = side.y * SCROLL_SLICE.y
		style.texture_margin_bottom = side.y * SCROLL_SLICE.z
		style.content_margin_left = side.x * SCROLL_INSET.x
		style.content_margin_right = side.x * SCROLL_INSET.x
		style.content_margin_top = side.y * SCROLL_INSET.y
		style.content_margin_bottom = side.y * SCROLL_INSET.z
	_panel.add_theme_stylebox_override(&"panel", style)
	_column.add_theme_constant_override(&"separation", roundi(14 * k))
	if _spec.title != null and scroll != null:
		# 定稿帧 09：卷轴上的标题是大号墨字，下接细线，不再套标题卷轴条。
		var heading: Label = HdWidgets.line(_column, _title_text(), 40, ParchmentSkin.INK, k, true)
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# 卷轴定宽：标题过长时缩字号，不撑宽卷轴。
		TextFit.apply(heading, TextFit.Mode.SHRINK)
		HdWidgets.rule(_column, _art, k)
	elif _spec.title != null:
		HdWidgets.title(_column, _art, _title_text(), k)
	# 定稿帧 07：本国国旗在第一组两栏的左侧；没有两栏时单独占一行。
	var crest_pending: bool = not _spec.crest.is_empty()
	for section: Dictionary in _spec.sections:
		var rows: Array = section.get("rows", [])
		match section.get("kind"):
			InfoCardSpec.PAIRS:
				var grid: GridContainer = _pairs(rows, k)
				if crest_pending and scroll == null:
					crest_pending = false
					var head: HBoxContainer = HBoxContainer.new()
					head.name = "CrestRow"
					head.add_theme_constant_override(&"separation", roundi(20 * k))
					var crest: TextureRect = _picture(str(_spec.crest), CREST_SIZE * k, "Crest")
					crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					head.add_child(crest)
					_column.remove_child(grid)
					grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					head.add_child(grid)
					_column.add_child(head)
			InfoCardSpec.TABLE:
				_table(rows, k)
			InfoCardSpec.LINES:
				_lines(rows, k)
			InfoCardSpec.CENTERED:
				_lines(rows, k, ParchmentSkin.INK, 26)
			InfoCardSpec.SIGN:
				_lines(rows, k, ParchmentSkin.MUTED, 24)
			InfoCardSpec.RULE:
				HdWidgets.rule(_column, _art, k)
	if crest_pending:
		# 卷轴卡（定稿帧 09）：运势图案在标题上方；其余卡在标题下方。
		var on_scroll: bool = scroll != null
		var crest_side: Vector2 = (SCROLL_CREST if on_scroll else CREST_SIZE) * k
		_column.add_child(_picture(str(_spec.crest), crest_side, "Crest"))
		_column.move_child(_column.get_child(_column.get_child_count() - 1), 0 if on_scroll else 1)
	_fit()


## 卷轴图按像素宽等比缩好一份（同宽复用）；缩不了时用原图。
static func _scaled_scroll(texture: Texture2D, width: int) -> Texture2D:
	var key: String = "%d:%d" % [texture.get_rid().get_id(), width]
	if _scaled.has(key):
		var cached: Texture2D = _scaled[key]
		return cached
	var image: Image = texture.get_image()
	if image == null or width <= 0:
		return texture
	if image.is_compressed():
		image.decompress()
	var height: int = maxi(1, roundi(float(width) * image.get_height() / image.get_width()))
	image.resize(width, height, Image.INTERPOLATE_LANCZOS)
	var result: ImageTexture = ImageTexture.create_from_image(image)
	_scaled[key] = result
	return result


func _scroll_texture() -> Texture2D:
	if _spec.backdrop.is_empty() or _art == null:
		return null
	return UiSkinHd.texture(_art, str(_spec.backdrop))


func _pairs(rows: Array, k: float) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.name = "Pairs"
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", roundi(24 * k))
	grid.add_theme_constant_override(&"v_separation", roundi(6 * k))
	for row: Variant in rows:
		if not row is Array:
			continue
		var cells: Array = row
		var warn: bool = cells.size() > 2 and cells[2] == true
		var caption: Label = HdWidgets.line(grid, _text(cells[0]), 26, ParchmentSkin.MUTED, k)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TextFit.apply(caption, TextFit.Mode.ELLIPSIS)
		var value: Label = HdWidgets.line(
			grid, _text(cells[1]) if cells.size() > 1 else "", 28, _ink(warn), k, true
		)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_column.add_child(grid)
	return grid


func _table(rows: Array, k: float) -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "Table"
	box.add_theme_constant_override(&"separation", roundi(8 * k))
	for index: int in rows.size():
		var item: Variant = rows[index]
		if not item is Dictionary:
			continue
		var data: Dictionary = item
		var line: HBoxContainer = HBoxContainer.new()
		line.name = "Row%d" % index
		line.add_theme_constant_override(&"separation", roundi(18 * k))
		var icon: String = str(data.get("icon", ""))
		if not icon.is_empty():
			line.add_child(_picture(icon, ICON_SIZE * k, "Icon"))
		var warn: bool = data.get("warn", false) == true
		var caption: Label = HdWidgets.line(
			line, _text(data.get("name", "")), 28, ParchmentSkin.INK, k
		)
		caption.name = "Name"
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TextFit.apply(caption, TextFit.Mode.ELLIPSIS)
		var value: Label = HdWidgets.line(
			line, _text(data.get("value", "")), 28, _ink(warn), k, true
		)
		value.name = "Value"
		value.custom_minimum_size.x = 140 * k
		var tags: Array = data.get("tags", [])
		var holder: HBoxContainer = HBoxContainer.new()
		holder.name = "Tags"
		holder.custom_minimum_size.x = 110 * k
		for tag: Variant in tags:
			HdWidgets.tag(holder, _art, _text(tag), &"paper", k)
		line.add_child(holder)
		box.add_child(line)
	_column.add_child(box)


## 标题文字；证书卡去掉道具名末尾的国别标记（InfoCardSpec.plain_title）。
func _title_text() -> String:
	var text: String = host.label(_spec.title)
	return ItemSlipPainter.plain_name(text) if _spec.plain_title else text


## centered_ink 不为透明时整段居中（证书正文、落款），不做卷轴短评的行宽均分。
func _lines(
	texts: Array, k: float, centered_ink: Color = Color.TRANSPARENT, points: int = 26
) -> void:
	var centered: bool = centered_ink.a > 0.0
	for text: Variant in texts:
		var ink: Color = centered_ink if centered else ParchmentSkin.INK
		var label: Label = HdWidgets.line(_column, _text(text), points, ink, k, true)
		TextFit.apply(label, TextFit.Mode.WRAP)
		if centered:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		elif _on_scroll:
			_balance(label, roundi(SCROLL_WIDTH * k) * (1.0 - 2.0 * SCROLL_INSET.x))


## 卷轴短评避免末行孤字（“财富/的。”）：要折行时把行宽收到各行差不多长，末行至少三四个字。
func _balance(label: Label, room: float) -> void:
	var font: Font = label.get_theme_font(&"font")
	var points: int = label.get_theme_font_size(&"font_size")
	if font == null or room <= 0.0:
		return
	var full: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var rows: int = ceili(full / room)
	if rows < 2:
		return
	# 多留一个半字宽：按字折行时行尾标点、字距取整不至于又挤出一行。
	label.custom_minimum_size.x = minf(room, ceilf(full / rows) + points * 1.5)
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func _picture(key: String, side: Vector2, node_name: String) -> TextureRect:
	var picture: TextureRect = TextureRect.new()
	picture.name = node_name
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = side
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _art != null:
		picture.texture = UiSkinHd.texture(_art, key)
	return picture


func _ink(warn: bool) -> Color:
	return WARN_INK if warn else ParchmentSkin.INK


func _text(value: Variant) -> String:
	if value is TextRef:
		var ref: TextRef = value
		return host.label(ref)
	return str(value)


## 子面板区：左上对齐设计位置，高度随内容；居中卡：屏幕正中。
func _fit() -> void:
	var screen: Rect2 = get_viewport().get_visible_rect()
	# 父节点可能没有尺寸（锚点铺不满），整屏接点击要显式铺满视口。
	global_position = screen.position
	size = screen.size
	var safe: Rect2 = DisplayLayout.safe_rect(screen.size)
	var k: float = _k()
	if _spec != null and _spec.placement == InfoCardSpec.PLACE_PANEL:
		_panel.size = Vector2(minf(PANEL.size.x * k, safe.size.x), 0)
		_panel.global_position = safe.position + PANEL.position * k
		# A3 酒-13（主导 11-19）：照根菜单画的子层（女侍菜单）比根菜单宽，卡贴它右侧让开，不压菜单。
		var column: Rect2 = _menu_column()
		if column.has_area():
			_panel.global_position.x = maxf(
				_panel.global_position.x, column.end.x + HdNumberGhost.GAP * k
			)
		return
	if _on_scroll:
		_panel.size = Vector2(roundi(SCROLL_WIDTH * k), 0)
		var top: float = minf(SCROLL_TOP * k, maxf(0.0, safe.size.y - _panel.size.y))
		_panel.global_position = Vector2(
			safe.get_center().x - _panel.size.x * 0.5, safe.position.y + top
		)
		return
	_panel.size = Vector2(minf(CENTER_WIDTH * k, safe.size.x), 0)
	_panel.global_position = safe.get_center() - _panel.size * 0.5


## 卡旁留着的命令列快照（HdNumberGhost）；没有时返回空矩形。
func _menu_column() -> Rect2:
	if host == null or not is_instance_valid(host.facility_view):
		return Rect2()
	var ghost: Control = host.facility_view.get_node_or_null(HdNumberGhost.NAME) as Control
	if ghost == null or not ghost.visible:
		return Rect2()
	return ghost.get_global_rect()
