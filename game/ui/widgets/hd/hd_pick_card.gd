# A3 ③ 名单右侧的详情卡（定稿帧 05 人物卡、06 委托书、13 船况卡）：羊皮纸底，内容由各批注册的填卡函数排；
# 卡内动作钮由 HdPickList 统一放在卡底。各段字号与信息卡（InfoCardView）一致，文字一律 TextFit。
class_name HdPickCard
extends PanelContainer

const PAD: Vector2 = Vector2(40, 44)
## 头像框（定稿帧 05：方框立像）与图标（定稿帧 06：火漆）的边长；船图（定稿帧 13）宽高。
const PORTRAIT: float = 210.0
const ICON: float = 96.0
const PICTURE: Vector2 = Vector2(360, 180)
const WARN_INK: Color = Color("a02416")

var labeler: Callable
var art: ArtResolver
var k: float = 1.0
var body: VBoxContainer
var actions: HBoxContainer


func _init() -> void:
	name = "PickCard"
	mouse_filter = Control.MOUSE_FILTER_PASS
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	add_child(column)
	body = VBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	actions = HBoxContainer.new()
	actions.name = "Actions"
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(actions)


func dress(resolver: ArtResolver, scale: float) -> void:
	art = resolver
	k = scale
	add_theme_stylebox_override(&"panel", HdPaper.panel(art, k, PAD))
	body.add_theme_constant_override(&"separation", roundi(14 * k))
	actions.add_theme_constant_override(&"separation", roundi(24 * k))
	(body.get_parent() as VBoxContainer).add_theme_constant_override(&"separation", roundi(24 * k))


func clear() -> void:
	if art != null:
		add_theme_stylebox_override(&"panel", HdPaper.panel(art, k, PAD))
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()


## 换卡底（定稿帧 06 委托书的撕边信纸 commission.card）；内边距不变。每次换卡时 clear() 会换回羊皮纸。
func paper(key: String) -> void:
	if art == null or not HdWidgets.has_cut(art, key):
		return
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = UiSkinHd.texture(art, key)
	style.content_margin_left = PAD.x * k
	style.content_margin_right = PAD.x * k
	style.content_margin_top = PAD.y * k
	style.content_margin_bottom = PAD.y * k
	add_theme_stylebox_override(&"panel", style)


## 卡头：picture 为人物头像（方框，定稿帧 05）、火漆图标（与标题同行，定稿帧 06）或船图（定稿帧 13）；
## kind 取 &"portrait"、&"icon"、&"picture"；tags 是名下一排纸签（国籍、年龄、航海等级）。
func heading(
	title: String,
	picture: Texture2D = null,
	kind: StringName = &"portrait",
	tags: Array[String] = []
) -> void:
	if kind == &"icon":
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "Heading"
		row.add_theme_constant_override(&"separation", roundi(20 * k))
		if picture != null:
			row.add_child(_texture(picture, Vector2.ONE * ICON * k, false))
		var head: Label = HdWidgets.line(row, title, 36, ParchmentSkin.INK, k, true)
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TextFit.apply(head, TextFit.Mode.SHRINK)
		body.add_child(row)
	else:
		var holder: CenterContainer = CenterContainer.new()
		holder.name = "Heading"
		if picture != null:
			var side: Vector2 = Vector2.ONE * PORTRAIT * k if kind == &"portrait" else PICTURE * k
			holder.add_child(_texture(picture, side, kind == &"portrait"))
		body.add_child(holder)
		# 船况卡（定稿帧 13）只有船图、不写标题。
		if not title.is_empty():
			var head: Label = HdWidgets.line(body, title, 36, ParchmentSkin.INK, k, true)
			head.name = "Title"
			head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			TextFit.apply(head, TextFit.Mode.SHRINK)
	if not tags.is_empty():
		var strip: HBoxContainer = HBoxContainer.new()
		strip.name = "Tags"
		strip.alignment = BoxContainer.ALIGNMENT_CENTER
		strip.add_theme_constant_override(&"separation", roundi(10 * k))
		for tag: String in tags:
			HdWidgets.tag(strip, art, tag, &"paper", k)
		body.add_child(strip)


## 两栏：每项 [label, value, warn]，与 InfoCardSpec.pairs 同口径。
func pairs(rows: Array) -> void:
	var grid: GridContainer = GridContainer.new()
	grid.name = "Pairs"
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", roundi(24 * k))
	grid.add_theme_constant_override(&"v_separation", roundi(10 * k))
	for item: Variant in rows:
		if not item is Array:
			continue
		var cells: Array = item
		var warn: bool = cells.size() > 2 and cells[2] == true
		var caption: Label = HdWidgets.line(grid, _text(cells[0]), 26, ParchmentSkin.MUTED, k)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TextFit.apply(caption, TextFit.Mode.ELLIPSIS)
		var value: Label = HdWidgets.line(
			grid,
			_text(cells[1]) if cells.size() > 1 else "",
			28,
			WARN_INK if warn else ParchmentSkin.INK,
			k,
			true
		)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	body.add_child(grid)


## 进度条一行（耐久等）：说明字在左，条在中，“现值／上限”在右。
func bar(label: String, value: int, maximum: int, color: String = "green") -> HdProgressBar:
	var progress: HdProgressBar = HdProgressBar.new()
	progress.name = "Bar"
	progress.caption = label
	progress.set_art(art, color)
	progress.ink = ParchmentSkin.INK
	progress.fit(k)
	progress.set_value(value, maximum)
	body.add_child(progress)
	return progress


## 正文行（说明），按词折行；muted 为淡墨小字。
func lines(texts: Array[String], muted: bool = false) -> void:
	for text: String in texts:
		var label: Label = HdWidgets.line(
			body, text, 24 if muted else 26, ParchmentSkin.MUTED if muted else ParchmentSkin.INK, k
		)
		TextFit.apply(label, TextFit.Mode.WRAP)


func _texture(texture: Texture2D, side: Vector2, framed: bool) -> Control:
	if framed:
		return HdPickCard.framed(art, texture, side)
	var picture: TextureRect = TextureRect.new()
	picture.name = "Picture"
	picture.texture = texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = side
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


## 方形木框头像（定稿帧 05：卡上大头像与名单行首小头像同一种框）：头像内缩一圈，框叠在上面。
static func framed(resolver: ArtResolver, texture: Texture2D, side: Vector2) -> Control:
	var holder: Control = Control.new()
	holder.name = "Framed"
	holder.custom_minimum_size = side
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var picture: TextureRect = TextureRect.new()
	picture.name = "Picture"
	picture.texture = texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.clip_contents = true
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	var inset: float = side.x * 0.08
	picture.offset_left = inset
	picture.offset_top = inset
	picture.offset_right = -inset
	picture.offset_bottom = -inset
	holder.add_child(picture)
	if resolver != null and HdWidgets.has_cut(resolver, "portrait.frame_square"):
		var frame: TextureRect = TextureRect.new()
		frame.name = "Frame"
		frame.texture = UiSkinHd.texture(resolver, "portrait.frame_square")
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.stretch_mode = TextureRect.STRETCH_SCALE
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		holder.add_child(frame)
	return holder


func _text(value: Variant) -> String:
	if value is TextRef and labeler.is_valid():
		var ref: TextRef = value
		return labeler.call(ref)
	return str(value)
