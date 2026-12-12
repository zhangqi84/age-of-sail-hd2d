# 结局对白的左右立绘（结-04/05）：左为主角一方、右为对方；说话的一方正常亮度，另一方压暗。
# 立绘只画到腰，底边压进对白框上沿以下（截断边藏进不透明的框）；未交付的说话人按图号显示中性占位与标签。
# 用户 12-09：与剧情立绘同一套按人物摆（StoryStandFit）——头顶贴“上遮幅＋HEAD_ROOM”、躯干宽统一；
# 框上沿以下的部分由 clip 裁掉；图短的放大到图底够着裁剪线。
class_name EndingStands
extends RefCounted

## 立绘头顶离上遮幅的空隙：遮幅之间可见区高度的 15%（结-04 定稿帧；主导 11-15 核对：头顶不许被遮幅切）。
## 立绘图（bust_512）头顶贴着图上缘，所以立绘框顶边即头顶。
const HEAD_ROOM: float = 0.15
## 立绘框最宽占画面宽度的比例（窄屏时按宽收）。
const MAX_WIDTH: float = 0.34
const LISTENER_BRIGHTNESS: float = 0.6
const PLACEHOLDER_KEY: String = "ending.portrait_placeholder"

var pictures: Dictionary[StringName, TextureRect] = {}
var labels: Dictionary[StringName, Label] = {}
## 各侧现在画的 END 头像图号。
var images: Dictionary[StringName, int] = {}
var speaking: StringName = &""
## 裁剪层：立绘挂在这里，下沿裁在对白框上沿（place 设），框两侧与框下都不露人。
var clip: Control
## 各侧是否是真立绘（占位照方框摆）与肩左右沿（StoryStandFit.shoulders，表外为零）。
var real: Dictionary[StringName, bool] = {}
var edges: Dictionary[StringName, Vector2] = {}
var _slots: Dictionary[StringName, Rect2] = {}
var _width: float = 0.0
var _bottom: float = 0.0
var _head: float = 0.0


func build(root: Control) -> void:
	clip = Control.new()
	clip.name = "StandClip"
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.clip_contents = true
	clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(clip)
	for side: StringName in [EndingCutscenePlan.SIDE_LEFT, EndingCutscenePlan.SIDE_RIGHT]:
		var stand: TextureRect = TextureRect.new()
		stand.name = "Stand_" + String(side)
		stand.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stand.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stand.hide()
		clip.add_child(stand)
		pictures[side] = stand
		var label: Label = Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.hide()
		root.add_child(label)
		labels[side] = label


## box 为对白框外框（像素）：立绘底边压进框上沿以下 STAND_SINK（截断边藏进不透明框），
## 顶边不高于“上遮幅＋HEAD_ROOM”，大小由这两条边定。
func place(viewport: Vector2, box: Rect2) -> void:
	var bottom: float = box.position.y + viewport.y * StoryOverlay.STAND_SINK
	var height: float = minf(bottom - head_line(viewport), viewport.x * MAX_WIDTH)
	var top: float = bottom - height
	var places: Dictionary[StringName, float] = {
		EndingCutscenePlan.SIDE_LEFT: viewport.x * 0.13,
		EndingCutscenePlan.SIDE_RIGHT: viewport.x * 0.87 - height,
	}
	_width = viewport.y * StoryStandFit.BODY_WIDTH
	_bottom = box.position.y + viewport.y * StoryStandFit.CLIP_OVERLAP
	_head = head_line(viewport)
	clip.offset_bottom = box.position.y + viewport.y * StoryStandFit.CLIP_OVERLAP - viewport.y
	for side: StringName in pictures:
		_slots[side] = Rect2(Vector2(places[side], top), Vector2(height, height))
		_fit(side)
		var label: Label = labels[side]
		label.position = Vector2(places[side], top + height * 0.45)
		label.size = Vector2(height, UiScale.px(32))


## 立绘头顶最高到哪（像素）：上遮幅下沿再留可见区高度的 HEAD_ROOM。
static func head_line(viewport: Vector2) -> float:
	var bar: float = roundf(viewport.y * EndingView.BAR / 1080.0)
	return bar + (viewport.y - 2.0 * bar) * HEAD_ROOM


## 换一侧立绘；image < 0 收起。fade(target, property, value, seconds) 由视图给（统一快进、跳过）。
func set_image(
	side: StringName, image: int, art: ArtResolver, text: Callable, fade: Callable
) -> void:
	if not pictures.has(side):
		return
	var picture: TextureRect = pictures[side]
	var label: Label = labels[side]
	if image < 0:
		picture.hide()
		label.hide()
		images.erase(side)
		return
	if images.get(side, -1) == image and picture.visible:
		return
	var texture: Texture2D = null
	if art != null:
		texture = art.resolve(EndingCutscenePlan.portrait_art(image), &"shared") as Texture2D
	# 立绘未交付或说话人未查清：按 END 头像图号显示中性占位。
	if texture == null:
		Diagnostics.warn(&"ending.portrait_unbound", {"image": image})
	label.visible = texture == null
	var caption: String = text.call(TextRef.ui(PLACEHOLDER_KEY, [image]))
	label.text = caption
	picture.texture = texture if texture != null else EndingArt.portrait_placeholder()
	real[side] = texture != null
	edges[side] = StoryStandFit.shoulders(art, EndingCutscenePlan.portrait_art(image))
	_fit(side)
	picture.show()
	images[side] = image
	picture.modulate.a = 0.0
	fade.call(picture, "modulate:a", 1.0, 0.25)


func clear(art: ArtResolver, text: Callable, fade: Callable) -> void:
	for side: StringName in pictures:
		set_image(side, -1, art, text, fade)
	speaking = &""


func focus(side: StringName) -> void:
	speaking = side
	for stand: StringName in pictures:
		var lit: bool = side.is_empty() or stand == side
		var value: float = 1.0 if lit else LISTENER_BRIGHTNESS
		pictures[stand].self_modulate = Color(value, value, value)


## 按人物摆一侧立绘；占位时照方框摆。
func _fit(side: StringName) -> void:
	if not _slots.has(side):
		return
	var picture: TextureRect = pictures[side]
	var slot: Rect2 = _slots[side]
	var rect: Rect2 = Rect2()
	if real.get(side, false):
		var shoulder: Vector2 = edges.get(side, Vector2.ZERO)
		rect = StoryStandFit.fit(
			picture.texture, slot.get_center().x, _width, _head, _bottom, shoulder
		)
	if rect.size == Vector2.ZERO:
		rect = slot
	picture.position = rect.position
	picture.size = rect.size
