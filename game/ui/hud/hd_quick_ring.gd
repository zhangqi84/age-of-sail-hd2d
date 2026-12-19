# 验收：无（A2 海上 08 定稿帧 B 版：点船快捷环；用户 2026-11-11 分镜问题 2 选 A）
# 点一艘他国船，船旁出三颗圆钮“侦察／交涉／战斗”，各带一张纸签写名字；不能用的置灰，下面红字纸签写原因
# （夜间无法开战、距离太远）。点圆钮发 chosen，点别处、右键或 Esc 收起。只画与收输入，能不能用由调用方给。
class_name HdQuickRing
extends Control

signal chosen(kind: int, fleet_uid: int)
signal closed

## 1920 设计值：圆钮直径、三钮相对船体中心的位置（船下方弧形排开）、名签离钮的距离。
const BUTTON: float = 88.0
const OFFSETS: Array[Vector2] = [Vector2(-140, 146), Vector2(0, 196), Vector2(140, 146)]
const ICON: float = 52.0
const TAG_GAP: float = 5.0
## 纸签（定稿帧 08）：字号（不低于 16）、左右与上下内边距；原因写红字，底与名签同一种浅纸。
const TAG_FONT: int = 18
const TAG_PAD: Vector2 = Vector2(18, 2)
const REASON_INK: Color = Color8(170, 30, 24)
## 整环让开旗舰、港口锚标、目标船时依次试的横移（设计值）；横移与翻面的代价（越小越先用）。
const SHIFTS: Array[float] = [0.0, -90.0, 90.0, -180.0, 180.0, -270.0, 270.0]
const SHIFT_COST: float = 2.0
const FLIP_COST: float = 400.0
const ICONS: Array[String] = ["sea.scout", "sea.negotiate", "sea.battle"]
const STATES: Array[String] = ["normal", "hover", "pressed", "disabled"]

var buttons: Array[TextureButton] = []
var fleet_uid: int = -1
var _art: ArtResolver
var _k: float = 1.0


func _init() -> void:
	name = "HdQuickRing"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()


## anchor：船体中心的屏幕点；entries：三项 [名字, 置灰原因（空串为可用）, 原因键（可省略）]；
## blocks：别压住的屏幕矩形（旗舰、港口锚标与名牌、目标船圈）。
func open(
	uid: int,
	anchor: Vector2,
	entries: Array,
	art: ArtResolver,
	k: float,
	safe: Rect2,
	blocks: Array[Rect2] = []
) -> void:
	_clear()
	fleet_uid = uid
	_art = art
	_k = k
	var side: float = BUTTON * k
	# 每颗钮连同纸签相对钮中心的占地。
	var parts: Array[Array] = []
	for index: int in mini(entries.size(), OFFSETS.size()):
		var entry: Array = entries[index]
		var caption: String = entry[0]
		var reason: String = entry[1]
		var button: TextureButton = _button(index, reason.is_empty())
		button.size = Vector2.ONE * side
		add_child(button)
		buttons.append(button)
		var boxes: Array[Rect2] = [Rect2(-Vector2.ONE * side * 0.5, button.size)]
		var box: Rect2 = _tag(button, caption, side + TAG_GAP * k)
		boxes.append(_centred(box, side))
		# 交涉与战斗共用停泊原因时，在中间钮下方只展示一张长签。
		var shared: bool = index == 2 and entry.size() > 2 and entry[2] == SeaQuickFlow.DOCKED
		if not reason.is_empty() and not shared:
			box = _tag(button, reason, box.end.y + TAG_GAP * k, REASON_INK)
			boxes.append(_centred(box, side))
		parts.append(boxes)
	var centres: Array[Vector2] = place(anchor, parts, safe, blocks, k)
	for index: int in buttons.size():
		buttons[index].position = centres[index] - Vector2.ONE * side * 0.5
	show()
	for button: TextureButton in buttons:
		if not button.disabled:
			_focus_later.call_deferred(button)
			break


func _focus_later(button: TextureButton) -> void:
	if is_instance_valid(button) and button.is_inside_tree() and visible:
		button.grab_focus()


## 各钮中心：先按船下方（船在屏幕下半时上方）排，压住 blocks 时试着翻面、横移，取压得最少的一种；整环收在 safe 内。
static func place(
	anchor: Vector2, parts: Array[Array], safe: Rect2, blocks: Array[Rect2], k: float
) -> Array[Vector2]:
	var first: float = -1.0 if anchor.y > safe.get_center().y else 1.0
	var best: Array[Vector2] = []
	var least: float = INF
	for flip: float in [first, -first]:
		for shift: float in SHIFTS:
			var centres: Array[Vector2] = []
			var whole: Rect2 = Rect2()
			for index: int in parts.size():
				var offset: Vector2 = Vector2(OFFSETS[index].x + shift, OFFSETS[index].y * flip)
				var centre: Vector2 = anchor + offset * k
				centres.append(centre)
				for box: Rect2 in parts[index]:
					var moved: Rect2 = Rect2(box.position + centre, box.size)
					whole = moved if not whole.has_area() else whole.merge(moved)
			var nudge: Vector2 = _into(whole, safe)
			var cost: float = absf(shift) * SHIFT_COST + (FLIP_COST if flip != first else 0.0)
			for index: int in centres.size():
				centres[index] += nudge
				for box: Rect2 in parts[index]:
					var moved: Rect2 = Rect2(box.position + centres[index], box.size)
					for block: Rect2 in blocks:
						cost += moved.intersection(block).get_area()
			if cost < least:
				least = cost
				best = centres
	return best


## 把 box 收进 safe 要挪的量（放不下时以左上为准）。
static func _into(box: Rect2, safe: Rect2) -> Vector2:
	var at: Vector2 = box.position
	at.x = maxf(safe.position.x, minf(at.x, safe.end.x - box.size.x))
	at.y = maxf(safe.position.y, minf(at.y, safe.end.y - box.size.y))
	return at - box.position


static func _centred(box: Rect2, side: float) -> Rect2:
	return Rect2(box.position - Vector2.ONE * side * 0.5, box.size)


func close() -> void:
	if not visible:
		return
	hide()
	_clear()
	closed.emit()


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed:
		accept_event()
		close()


func _unhandled_input(event: InputEvent) -> void:
	if visible and GameInputActions.pressed(event, &"app_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _button(index: int, usable: bool) -> TextureButton:
	var button: TextureButton = TextureButton.new()
	button.name = "Ring%d" % index
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.disabled = not usable
	button.focus_mode = Control.FOCUS_ALL if usable else Control.FOCUS_NONE
	var textures: Array[Texture2D] = []
	for state: String in STATES:
		textures.append(UiSkinHd.texture(_art, "button.round_plain." + state))
	button.texture_normal = textures[0]
	button.texture_hover = textures[1]
	button.texture_focused = textures[1]
	button.texture_pressed = textures[2]
	button.texture_disabled = textures[3] if textures[3] != null else textures[0]
	var icon: TextureRect = TextureRect.new()
	icon.name = "Icon"
	icon.texture = UiSkinHd.icon_or_blank(_art, ICONS[index])
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size = Vector2.ONE * ICON * _k
	icon.position = (Vector2.ONE * BUTTON * _k - icon.size) * 0.5
	icon.modulate.a = 1.0 if usable else 0.45
	button.add_child(icon)
	button.pressed.connect(_pick.bind(index))
	return button


## 钮下居中的纸签；返回它的占地（相对钮左上角）。
func _tag(button: TextureButton, text: String, top: float, ink: Color = ParchmentSkin.INK) -> Rect2:
	var holder: Control = Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(holder)
	var tag: PanelContainer = HdWidgets.tag(holder, _art, text, &"paper", _k)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBox = tag.get_theme_stylebox(&"panel")
	if style is StyleBoxTexture:
		style.content_margin_left = TAG_PAD.x * _k
		style.content_margin_right = TAG_PAD.x * _k
		style.content_margin_top = TAG_PAD.y * _k
		style.content_margin_bottom = TAG_PAD.y * _k
	for found: Node in tag.find_children("*", "Label", true, false):
		ParchmentSkin.text(found as Label, ink, maxi(16, ceili(TAG_FONT * _k)), true)
	var size: Vector2 = tag.get_combined_minimum_size()
	holder.position = Vector2((BUTTON * _k - size.x) * 0.5, top)
	# UX-047：右侧战斗钮的双行时段签向外展开，给中间的交涉钮和纸签留空。
	if text.contains("\n") and buttons.find(button) == SeaQuickFlow.Kind.ATTACK:
		holder.position.x = 0.0
	return Rect2(holder.position, size)


func _pick(index: int) -> void:
	var uid: int = fleet_uid
	hide()
	_clear()
	chosen.emit(index, uid)


func _clear() -> void:
	for button: TextureButton in buttons:
		remove_child(button)
		button.queue_free()
	buttons.clear()
	fleet_uid = -1
