# HD-2D 剧情对话框（docs/art/ui-hd2d.md §6.11）：对话框 (48, 744, 1824, 312) 贴下边；
# 名牌骑在框上边框、左缘 x 96，宽 240 高 52；说话人有头像时左侧放 192×192 头像，正文从 x 336 起，24 号字。
# 说话人由剧情演出层经 GameTextBox.set_speaker 提供；没有说话人（旁白）时不留头像与名牌。
# 只改版式，不改打字、等待与确认时序。
class_name HdStoryBox
extends RefCounted

const BOX: Rect2 = Rect2(48, 744, 1824, 312)
const NAMEPLATE: Rect2 = Rect2(96, 760, 240, 52)
const FACE: Rect2 = Rect2(88, 816, 192, 192)
const TEXT_X: float = 336.0
const NAME_SIZE: float = 18.0
## 剧情正文字号（1280 设计单位）：RC-044 用户嫌对白偏小，比通用对白（DIALOG_SIZE 20）大一档。
const STORY_SIZE: float = 24.0
## RC-126：剧情正文区至少放得下的整行数。
const MIN_ROWS: int = 3


## RC-126（RC26 实机）：撤掉剧情版式加在正文、继续行、头像上的覆盖。原来只撤框样式：正文字号仍按进剧情时的
## 倍率（1080 下 24×1.5=36 号），窗口中途改成 720 后通用框字大一档、三行放不下；▼ 也一直靠右。
static func _undo_story(box: GameTextBox) -> void:
	box._body.remove_theme_font_override(&"normal_font")
	box._body.remove_theme_font_size_override(&"normal_font_size")
	box._advance_row.size_flags_horizontal = Control.SIZE_FILL
	box.portrait.size_flags_vertical = Control.SIZE_FILL
	box.portrait.clip_contents = false
	box.portrait.custom_minimum_size = Vector2(UiScale.px(128), UiScale.px(128))
	var row: HBoxContainer = box.portrait.get_parent() as HBoxContainer
	if row != null:
		UiScale.control_constant(row, &"separation", UiSkin.SELECTION_SPACING)


## 剧情版式接管文字框布局；返回是否接管。其他版式先撤掉本版式留下的覆盖。
static func clear_story(box: GameTextBox) -> void:
	_restore_ink(box)
	var face_frame: Node = box.portrait.get_node_or_null(^"Frame")
	if face_frame != null:
		(face_frame as CanvasItem).hide()
	if box._panel.has_meta(&"hd_story"):
		box._panel.remove_meta(&"hd_story")
		box._panel.remove_theme_stylebox_override(&"panel")
		box.portrait.hide()
		_undo_story(box)
	_nameplate(box).hide()


static func fit(box: GameTextBox) -> bool:
	var story: bool = String(box.layout).begins_with("story_")
	if not story:
		clear_story(box)
		return false
	var plate: Label = _nameplate(box)
	var k: float = UiScale.factor / 1.5
	var viewport: Vector2 = box.get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var rect: Rect2 = box_rect(viewport)
	# A4 结局对白（结-04）：框落在上下遮幅之间，由结局视图按遮幅给出外框（像素）。
	if box.has_meta(&"story_band"):
		var band: Rect2 = box.get_meta(&"story_band")
		rect = band
	var face: bool = box.speaker_face != null
	var base: StyleBox = box._panel.get_theme_stylebox(&"panel")
	if box._panel.has_meta(&"hd_story"):
		box._panel.remove_theme_stylebox_override(&"panel")
		base = box._panel.get_theme_stylebox(&"panel")
	# 用户 2026-11-08：立绘只画到腰，底边压在剧情框里，框底不透明才盖得住截断边。
	var frame: StyleBox = (
		UiSkinHd.opaque(base) if base is HdPanelStyle else base.duplicate() as StyleBox
	)
	# A4 结-04：结局对白用羊皮纸框、深墨字（定稿帧）；不设 meta 的剧情照旧。
	var parchment: bool = box.get_meta(&"story_parchment", false) and HdMenuLayout.art != null
	if parchment:
		frame = HdWidgets.panel_style(HdMenuLayout.art, &"m", k)
		# 正文逐字按 normal_ink 着色：换成深墨，离开时还原原来的常态色。
		if not box.has_meta(&"story_ink_before"):
			box.set_meta(&"story_ink_before", box.normal_ink)
		box.normal_ink = ParchmentSkin.INK
	else:
		_restore_ink(box)
	# 有头像时内容从头像左缘起；旁白没有头像，正文与名牌左缘对齐。
	var left: float = (FACE.position.x if face else NAMEPLATE.position.x) - BOX.position.x
	frame.set_content_margin(SIDE_LEFT, left * k)
	frame.set_content_margin(SIDE_TOP, (FACE.position.y - BOX.position.y) * k)
	frame.set_content_margin(SIDE_RIGHT, 48.0 * k)
	frame.set_content_margin(SIDE_BOTTOM, 24.0 * k)
	box._panel.add_theme_stylebox_override(&"panel", frame)
	box._panel.set_meta(&"hd_story", true)
	box.portrait.visible = face
	box.portrait.texture = box.speaker_face
	# 头像框画在头像后面并向外扩；头像不能裁剪子节点，否则框被裁掉（#424 评审：头像要在框里）。
	# 不裁剪时 COVERED 会溢出，改为等比放进方框。
	box.portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.portrait.clip_contents = false
	box.portrait.custom_minimum_size = FACE.size * k
	box.portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_face_frame(box.portrait, k)
	# 继续三角在框右下（§6.11 (1832, 960)）。
	box._advance_row.size_flags_horizontal = Control.SIZE_SHRINK_END
	var row: HBoxContainer = box.portrait.get_parent() as HBoxContainer
	row.add_theme_constant_override(
		&"separation", roundi((TEXT_X - FACE.position.x - FACE.size.x) * k)
	)
	box._body.add_theme_font_override(&"normal_font", UiSkinHd.font())
	box._body.add_theme_font_size_override(&"normal_font_size", ceili(STORY_SIZE * UiScale.factor))
	box._body.custom_minimum_size = Vector2(240, 0) * k
	rect = _whole_lines(box, frame, rect, safe.position.y)
	box._panel.position = rect.position
	box._panel.size = rect.size
	plate.visible = not box.speaker_name.is_empty() and box._panel.visible
	plate.text = box.speaker_name
	plate.size = NAMEPLATE.size * k
	# RC-044：名牌骑在对白框上边框（效果图 B），不占正文区；框样式最小高度比设计值大时按实际高度上移。
	var plate_height: float = maxf(plate.size.y, plate.get_combined_minimum_size().y)
	plate.position = Vector2(
		rect.position.x + (NAMEPLATE.position.x - BOX.position.x) * k,
		rect.position.y - plate_height * 0.5
	)
	# A4 结-04：右侧说话人的名牌挂在框右上（名牌随说话人左右换边）。
	if box.get_meta(&"story_plate_right", false):
		plate.position.x = (rect.end.x - (NAMEPLATE.position.x - BOX.position.x) * k - plate.size.x)
	plate.add_theme_font_override(&"font", UiSkinHd.font(true))
	plate.add_theme_font_size_override(&"font_size", ceili(NAME_SIZE * UiScale.factor))
	if box.portrait.resolver != null:
		plate.add_theme_stylebox_override(
			&"normal", UiSkin.box(box.portrait.resolver, &"hd2d.nameplate")
		)
	return true


## RC-126：正文区至少放下 MIN_ROWS 整行（小窗口下设计高度只够两行多，第 3 行露半截）；不够时框向上加高，
## 下边仍贴在原位置。放下整行后剩的不足一行的高度加到下内边距里，不露半行字（同 RC-127 设施对话区）。
## 剧情框外框（像素）：按界面倍率贴安全区下边；剧情立绘的底边压在它上沿以下（StoryOverlay）。
static func box_rect(viewport: Vector2) -> Rect2:
	var k: float = UiScale.factor / 1.5
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var rect: Rect2 = Rect2(
		Vector2(
			safe.get_center().x - BOX.size.x * k * 0.5, safe.end.y - (1080.0 - BOX.position.y) * k
		),
		BOX.size * k
	)
	# RC-126：界面缩放 125%/150% 时设计宽度会超出窗口，左右收进安全区。
	if rect.size.x > safe.size.x:
		rect.position.x = safe.position.x
		rect.size.x = safe.size.x
	return rect


static func _whole_lines(box: GameTextBox, frame: StyleBox, rect: Rect2, top: float) -> Rect2:
	var font_size: int = box._body.get_theme_font_size(&"normal_font_size")
	var line: float = box._body.get_theme_font(&"normal_font").get_height(font_size)
	var spacing: float = box._body.get_theme_constant(&"line_separation")
	# 正文以外占的高度：框的上下内边距，加同列里的继续三角等控件（头像在另一列，不占正文高度）。
	var others: float = (
		frame.get_minimum_size().y
		+ box._body_column.get_combined_minimum_size().y
		- box._body.get_combined_minimum_size().y
	)
	var room: float = rect.size.y - others
	var needed: float = MIN_ROWS * line + (MIN_ROWS - 1) * spacing
	if room < needed:
		# 向上加高但不越过安全区上沿。
		var grow: float = minf(ceilf(needed - room), maxf(0.0, rect.position.y - top))
		rect.position.y -= grow
		rect.size.y += grow
		room += grow
	var rows: int = maxi(1, floori((room + spacing) / (line + spacing)))
	var spare: float = room - (rows * line + (rows - 1) * spacing)
	if spare > 0.5:
		var bottom: float = frame.get_content_margin(SIDE_BOTTOM) + floorf(spare)
		frame.set_content_margin(SIDE_BOTTOM, bottom)
	return rect


## 头像框 portrait.slot 画在头像之后（show_behind_parent），按 176 源图的内框 (14,14,148,148) 外扩。
static func _face_frame(face: TextureRect, k: float) -> void:
	var frame: TextureRect = face.get_node_or_null(^"Frame") as TextureRect
	if frame == null:
		frame = TextureRect.new()
		frame.name = "Frame"
		frame.show_behind_parent = true
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(frame)
	frame.show()
	if HdMenuLayout.art != null:
		frame.texture = UiSkinHd.texture(HdMenuLayout.art, "portrait.slot")
	var inset: float = FACE.size.x * k * 14.0 / 148.0
	frame.position = -Vector2.ONE * inset
	frame.size = FACE.size * k + Vector2.ONE * inset * 2.0


## 名牌挂在文字框画布上，随框显隐。
static func _restore_ink(box: GameTextBox) -> void:
	if box.has_meta(&"story_ink_before"):
		var before: Color = box.get_meta(&"story_ink_before")
		box.remove_meta(&"story_ink_before")
		box.normal_ink = before


## RC-072：HD 通用版式（港内、海上，layout classic）也挂名牌。原先名牌只在剧情版式里显示，城里路人、站位人物的
## 台词虽然有了说话人（city.prompt_speaker），通用版式不画名牌，RC12、RC13 复测都看不到。名牌骑在框上边框、
## 左缘与剧情版式同距，样式、字号同剧情名牌；没有说话人时收起。
static func place_classic_plate(box: GameTextBox) -> void:
	var plate: Label = _nameplate(box)
	if box.speaker_name.is_empty():
		plate.text = ""
		plate.hide()
		return
	var k: float = UiScale.factor / 1.5
	var rect: Rect2 = Rect2(box._panel.position, box._panel.size)
	var plate_height: float = _style_classic_plate(box)
	plate.position = Vector2(
		rect.position.x + (NAMEPLATE.position.x - BOX.position.x) * k,
		rect.position.y - plate_height * 0.5
	)
	plate.visible = box._panel.visible


## 通用版式挂名牌时框顶内边距至少这么多（像素）：名牌下半截压进框里，再留一点空。名牌框样式的最小高度
## 可能比设计值大，按名牌实际高度算。
static func classic_plate_clear(box: GameTextBox) -> float:
	var k: float = UiScale.factor / 1.5
	return _style_classic_plate(box) * 0.5 + 8.0 * k


## 通用版式名牌的文字、字号、底板；返回名牌实际高度（像素）。
static func _style_classic_plate(box: GameTextBox) -> float:
	var plate: Label = _nameplate(box)
	var k: float = UiScale.factor / 1.5
	plate.text = box.speaker_name
	plate.size = NAMEPLATE.size * k
	plate.add_theme_font_override(&"font", UiSkinHd.font(true))
	plate.add_theme_font_size_override(&"font_size", ceili(NAME_SIZE * UiScale.factor))
	if box.portrait.resolver != null:
		plate.add_theme_stylebox_override(
			&"normal", UiSkin.box(box.portrait.resolver, &"hd2d.nameplate")
		)
	return maxf(plate.size.y, plate.get_combined_minimum_size().y)


static func _nameplate(box: GameTextBox) -> Label:
	var plate: Label = box.get_node_or_null(^"HdSpeaker") as Label
	if plate == null:
		plate = Label.new()
		plate.name = "HdSpeaker"
		plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		plate.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.hide()
		box.add_child(plate)
		var panel: PanelContainer = box._panel
		panel.visibility_changed.connect(
			func() -> void: plate.visible = panel.visible and not plate.text.is_empty()
		)
	return plate
