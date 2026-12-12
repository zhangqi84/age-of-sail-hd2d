# gdlint: disable=max-public-methods
# K15 表现层 · 剧情演出层的叠加实现（#204，DEC-STORY-MODERN；线框 docs/art/wireframes/story_*.svg）。
# B 级：叠在当前舞台（港口、城市、海上）之上，不切换舞台；压暗 + 立绘站位 + 对话框。
# A 级：沿用当前舞台压暗约 55%（RC-049，2026-10-28 用户定；描述写 backdrop: black 的用全黑底幕）
# + 大图插画 + 字幕式对话框，可跳过。室内 HD-2D 场景交付后换实景。将来 HD-2D 实现替换本类（R8）。
# 只播放画面：不读写游戏状态、不做规则判断、不碰随机。输入一律走 GameInputActions 动作表。
class_name StoryOverlay
extends StoryPresenterBase

## 窗口槽 → 立绘站位（现代版式，不复刻原版几何）。依据 DOS 剧情数据统计（#204）：
## 槽 0 后面从不接头像，只放旁白；槽 1 的头像 1450/1734 为对方人物；槽 2 的头像 1290/1721
## 为主角一方；槽 3 只在 CB 插图前打开。主角固定在左（story_portraits.svg）。
## C4：recast_line 的特殊值，这一句收起当前站位的立绘。
const LINE_HIDDEN: int = -2
const SLOT_STANDS: Dictionary = {
	0: StoryPresenterBase.STAND_NONE,
	1: StoryPresenterBase.STAND_RIGHT,
	2: StoryPresenterBase.STAND_LEFT,
	3: StoryPresenterBase.STAND_CENTER,
}
## 文字框版式随当前窗口：旁白、左、右；A 级为字幕条。
const SLOT_LAYOUTS: Dictionary = {
	0: &"story_narration",
	1: &"story_right",
	2: &"story_left",
	3: &"story_narration",
}
## 插图窗口：原版 CB 前固定打开槽 3，弹出非零窗口时恢复底图（43D160），插图随之收起。
const ILLUSTRATION_SLOT: int = 3
const B_DIM: float = 0.25
## A 级沿用当前舞台时的压暗（RC-049）；全黑底幕为 1.0。
const A_DIM: float = 0.55
const SPEAKER_BRIGHTNESS: float = 1.0
## RC-283（用户 11-12 选右列）：听者压到 0.45；0.6 时国王等深色立绘看不出谁在说。
const LISTENER_BRIGHTNESS: float = 0.45
const LAYER: int = 8
## 立绘底边压进对话框上沿以下的深度（视口高的比例），盖住截断边并留出取整、镜头平移的余量。
const STAND_SINK: float = 0.04
## 用户 11-09 选方案 A：立绘高为视口高的 80%，头顶离安全区上沿 4%；下沿压在剧情框里、不超过框底。
const STAND_HEIGHT: float = 0.80
const STAND_TOP: float = 0.04
## 两人同屏时左右立绘之间至少留的空隙（视口宽的比例）。
const STAND_GAP: float = 0.01
## RC-044（用户 10-30 选 B）：只站当前说话人，固定在左；换人时旧立绘淡出、新立绘原地淡入，
## 同一人连着说话不动。没有立绘（旁白、缺图）时不站人。A 级字幕式演出仍用三个站位。
const SOLO_FADE_OUT: float = 0.12
const SOLO_FADE_IN: float = 0.2
## 滑入距离（设计单位）。

var resolver: ArtResolver
var text_box: GameTextBox
## 演出时长倍率；0 表示立即完成（测试与跳过）。
var time_scale: float = 1.0
## (人物 KAO 号, 窗口槽, 事件入口) → 名牌名字；空串表示不显示名牌（剧情数据不给说话人名字，
## 由组合根按说话人名字表注入可靠来源）。回想重看的事件入口是“replay:事件键”。
## C4：名牌文字取自核心 StageCue（main 注入，按当前语言显示 TextRef 或自定义名）。
var cue_label: Callable = func(_cue: StageCue) -> String: return ""
## C4 第 4 步：室内剧情按时段给立绘乘色（与设施店员同一规则），白天为白色。
var light_tint: Color = Color.WHITE
## RC-128：回想重看也按方案 B 只站当前说话人（A 级现场演出仍用三个站位与字幕）。
var solo_always: bool = false
## 所在画布层；回想重看要盖过标题画面（RC-128），由组合根在入树前改。
var canvas_layer: int = LAYER
var _layer: CanvasLayer
var _root: Control
var _dim: ColorRect
## RC-301：回想重看的底图（在压暗层之下）；现场演出不用。
var _picture: TextureRect
var _stage: Control
## 用户 11-08：立绘大小与位置整段对话固定，不随镜头推拉、平移，也不随说话人切换缩放滑动；镜头只动插图。
var _cast: Control
var _stands: Dictionary[StringName, TextureRect] = {}
var _captions: Dictionary[StringName, Label] = {}
var _illustration: TextureRect
var _hotspot: Control
var _skip: Button
var _tier: StringName = StoryPresenterBase.TIER_B
var _backdrop: StringName = StoryPresentation.BACKDROP_STAGE
var _skippable: bool = false
## RC-381：让给战斗画面（set_yielded）。
var _yielded: bool = false
var _active: bool = false
var _waiting: bool = false
var _windows: Array[int] = []
var _current: int = -1
var _members: Dictionary[StringName, int] = {}
var _placeholders: Dictionary[StringName, bool] = {}
var _illustration_id: StringName = &""
var _illustration_placeholder: bool = false
var _camera: Dictionary = {}
## 第 2 版舞台与人物的请求（2D 实现不画 3D 舞台，只记下供快照核对）。
var _stage_request: Dictionary = {}
var _actor_requests: Array[Dictionary] = []
var _tweens: Array[Tween] = []
var _placeholder_portrait: Texture2D
var _entry: String = ""
## C4：当前这一句的解析结果；窗口或头像一变就作废，等下一句的 cue。
var _cue: StageCue
## 单人立绘与它当前的人物（KAO 号，-1 为没人）、站定位置。
var _solo: TextureRect
var _solo_member: int = -1
var _solo_home: Vector2 = Vector2.ZERO
## 立绘按人物摆（StoryStandFit，用户 12-09）：各站位与单人位的方框（顶边为头顶线；占位图照它摆）、
## 屏幕上的躯干宽、图底至少压到的线；_layout 算好，换图时按图重摆。
var _slots: Dictionary[StringName, Rect2] = {}
var _solo_slot: Rect2 = Rect2()
var _fit_width: float = 0.0
var _fit_bottom: float = 0.0
## 头顶线比方框顶边低这么多（StoryStandFit.HEAD_LINE − STAND_TOP，像素）。
var _fit_drop: float = 0.0
var _solo_tween: Tween
## RC-175：这一句改挂的站位与改挂前站位上的人（下一句撤回）。
var _line_stand: StringName = &""
var _line_saved: Dictionary = {}
var _placeholder_illustration: Texture2D


func _ready() -> void:
	add_to_group(SeaOverlay.COVER_GROUP)
	GameInputActions.ensure()
	_layer = CanvasLayer.new()
	_layer.layer = canvas_layer
	add_child(_layer)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_root)
	_picture = TextureRect.new()
	_picture.name = "Backdrop"
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.hide()
	_root.add_child(_picture)
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_dim)
	_cast = Control.new()
	_cast.name = "Cast"
	_cast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cast.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 按人物摆后腰以下伸进剧情框：裁在框上沿（_layout 设下沿），框两侧与框下都不露人。
	_cast.clip_contents = true
	_root.add_child(_cast)
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_stage)
	for stand: StringName in [STAND_LEFT, STAND_CENTER, STAND_RIGHT]:
		var picture: TextureRect = TextureRect.new()
		picture.name = "Stand_" + String(stand)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.hide()
		_cast.add_child(picture)
		_stands[stand] = picture
		var caption: Label = Label.new()
		caption.name = "Caption_" + String(stand)
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.modulate = Color(1, 1, 1, 0.8)
		caption.hide()
		_cast.add_child(caption)
		_captions[stand] = caption
	_solo = TextureRect.new()
	_solo.name = "Stand_speaker"
	_solo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_solo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_solo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_solo.hide()
	_cast.add_child(_solo)
	# 插图在立绘之上：大图转场时不叠立绘（story_illustration.svg）。
	_illustration = TextureRect.new()
	_illustration.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_illustration.modulate.a = 0.0
	_illustration.hide()
	_stage.add_child(_illustration)
	_hotspot = Control.new()
	_hotspot.name = "AdvanceHotspot"
	_hotspot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hotspot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hotspot.gui_input.connect(_hotspot_input)
	_root.add_child(_hotspot)
	_skip = Button.new()
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.name = "Skip"
	UiScale.touch_minimum(_skip, Vector2(96, 44))
	_skip.pressed.connect(func() -> void: skip_requested.emit())
	_skip.hide()
	_root.add_child(_skip)
	_root.hide()
	get_viewport().size_changed.connect(_layout)
	_layout()


## RC-397：演出进行中（没有让位给海战、单挑）时盖着海图，海上导航叠层收起。
func covers_sea() -> bool:
	return _active and _dim.visible


func configure(art: ArtResolver, box: GameTextBox) -> void:
	resolver = art
	text_box = box


func set_skip_label(text: String) -> void:
	if is_instance_valid(_skip):
		_skip.text = text


func set_backdrop(backdrop: StringName) -> void:
	_backdrop = backdrop


func set_backdrop_picture(texture: Texture2D) -> void:
	_picture.texture = texture
	_picture.visible = texture != null


func begin_event(entry: String, tier: StringName, skippable: bool) -> void:
	_finish_tweens()
	_active = true
	_yielded = false
	_entry = entry
	_tier = tier
	_skippable = tier == TIER_A and skippable
	_windows.clear()
	_current = -1
	_members.clear()
	_placeholders.clear()
	_drop_line()
	_camera = {}
	_stage.scale = Vector2.ONE
	_stage.position = Vector2.ZERO
	for stand: StringName in _stands:
		_stands[stand].hide()
		_captions[stand].hide()
	_clear_solo()
	_root.show()
	_skip.visible = _skippable
	# B 级压暗约 25%（story_b_overlay.svg）；C 级不压暗（STORY-22）；
	# A 级沿用当前舞台压暗约 55%，描述指定全黑底幕时全黑（RC-049）。
	var dim: float = B_DIM
	if tier == TIER_A:
		dim = 1.0 if _backdrop == StoryPresentation.BACKDROP_BLACK else A_DIM
	elif tier == TIER_C:
		dim = 0.0
	_fade(_dim, "color:a", dim, 0.3)
	_refresh_focus()


func end_event() -> void:
	_active = false
	set_yielded(false)
	_stage_request = {}
	_actor_requests.clear()
	set_waiting(false)
	_skip.hide()
	# 暂定：插图擦除时机研究未定，事件结束时淡出（#204）。
	hide_illustration(0.4)
	for stand: StringName in _stands:
		_stands[stand].hide()
		_captions[stand].hide()
	_windows.clear()
	_current = -1
	_members.clear()
	_placeholders.clear()
	_drop_line()
	_camera = {}
	_clear_solo()
	_fade(_stage, "scale", Vector2.ONE, 0.3)
	_fade(_stage, "position", Vector2.ZERO, 0.3)
	var tween: Tween = _fade(_dim, "color:a", 0.0, 0.3)
	if tween == null:
		_root.hide()
	else:
		tween.finished.connect(_hide_after_event)


func open_window(slot: int, stack: Array[int]) -> void:
	_windows = stack.duplicate()
	_current = slot
	_refresh_focus()


func select_window(slot: int, stack: Array[int]) -> void:
	_windows = stack.duplicate()
	_current = slot
	_refresh_focus()


func pop_window(slot: int, current: int, stack: Array[int]) -> void:
	_windows = stack.duplicate()
	_current = current
	if slot >= 0:
		var stand: StringName = SLOT_STANDS.get(slot, STAND_CENTER)
		if not _stand_in_use(stand):
			_clear_stand(stand)
		if slot == ILLUSTRATION_SLOT:
			hide_illustration(0.6)
	_refresh_focus()


func close_windows() -> void:
	_windows.clear()
	_current = -1
	for stand: StringName in _stands:
		_clear_stand(stand)
	# 暂定：C4 全部关闭时插图淡出（#204）。
	hide_illustration(0.6)
	_refresh_focus()


func show_portrait(slot: int, member: int) -> void:
	_cue = null
	var stand: StringName = SLOT_STANDS.get(slot, STAND_CENTER)
	if stand == STAND_NONE:
		stand = STAND_CENTER
	if stand == _line_stand:
		_drop_line()
	_place(stand, member)


func recast_line(member: int) -> void:
	_restore_line()
	if member < 0 and member != LINE_HIDDEN:
		return
	var stand: StringName = _current_stand()
	var picture: TextureRect = _stands[stand]
	_line_saved = {
		"member": _members.get(stand, -1),
		"texture": picture.texture,
		"placeholder": _placeholders.get(stand, true),
		"visible": picture.visible,
	}
	_line_stand = stand
	if member == LINE_HIDDEN:
		# 这一句不画立绘（无立绘的称呼、原版画错又定不了说话人）：收起站位，下一句恢复。
		_members.erase(stand)
		_placeholders.erase(stand)
		picture.hide()
		_refresh_focus()
		return
	_place(stand, member)


## C4：照 StageCue 改挂或收起这一句的头像，名牌随之刷新。
func apply_cue(cue: StageCue) -> void:
	_restore_line()
	_cue = cue
	if cue != null:
		var drawn: int = _members.get(_current_stand(), -1)
		if cue.face >= 0 and cue.face != drawn:
			recast_line(cue.face)
			return
		if cue.face < 0 and drawn >= 0 and cue.source == StageCue.SOURCE_OVERRIDE:
			recast_line(LINE_HIDDEN)
			return
	_refresh_focus()


func _current_stand() -> StringName:
	var stand: StringName = SLOT_STANDS.get(_current, STAND_NONE)
	return STAND_CENTER if stand == STAND_NONE else stand


func _restore_line() -> void:
	if _line_stand.is_empty():
		return
	var stand: StringName = _line_stand
	var saved: Dictionary = _line_saved
	_drop_line()
	var member: int = saved["member"]
	if member < 0:
		_clear_stand(stand)
	else:
		_members[stand] = member
		_placeholders[stand] = saved["placeholder"]
		_stands[stand].texture = saved["texture"]
		_stands[stand].visible = saved["visible"]
		_fit_stand(stand)
	_refresh_focus()


func _drop_line() -> void:
	_line_stand = &""
	_line_saved = {}


func _place(stand: StringName, member: int) -> void:
	var picture: TextureRect = _stands[stand]
	var texture: Texture2D = null
	if resolver != null:
		# 六主角与其他成员统一由稳定KAO资源ID映射，扩展不需改此处。
		var key: StringName = StringName("original:portrait:%d" % member)
		texture = resolver.resolve(key, &"shared") as Texture2D
	_placeholders[stand] = texture == null
	if texture == null:
		# 缺图用中性占位，不报错退出（人物身份由立绘交付后补齐）。
		texture = _portrait_placeholder()
	var changed: bool = _members.get(stand, -1) != member
	_members[stand] = member
	picture.texture = texture
	_fit_stand(stand)
	picture.show()
	if changed:
		picture.modulate.a = 0.0
		_fade(picture, "modulate:a", 1.0, 0.25)
	_refresh_focus()


## 2D 实现没有 3D 舞台：只记下舞台与人物的请求，画面仍是压暗的当前舞台或全黑底幕（HD-2D 实现见剧情 HD 演出 S1）。
func show_stage(stage: Dictionary, _seconds: float) -> void:
	_stage_request = stage.duplicate(true)


func hide_stage(_seconds: float) -> void:
	_stage_request = {}
	_actor_requests.clear()


func place_actors(actors: Array[Dictionary]) -> void:
	for actor: Dictionary in actors:
		_actor_requests.append(actor.duplicate(true))


func show_illustration(art_id: StringName, transition: StringName, seconds: float) -> void:
	var texture: Texture2D = null
	if resolver != null and not art_id.is_empty():
		texture = resolver.resolve(art_id, &"shared") as Texture2D
	_illustration_placeholder = texture == null
	if texture == null:
		texture = _illustration_placeholder_texture()
	_illustration_id = art_id
	_illustration.texture = texture
	_illustration.show()
	_illustration.pivot_offset = _illustration.size / 2.0
	match transition:
		&"cut":
			_illustration.modulate.a = 1.0
			_illustration.scale = Vector2.ONE
		&"zoom":
			# 压黑后由中心放大到全屏（story_illustration.svg ②）。
			_illustration.modulate.a = 0.0
			_illustration.scale = Vector2.ONE * 0.4
			_fade(_illustration, "modulate:a", 1.0, seconds)
			_fade(_illustration, "scale", Vector2.ONE, seconds)
		_:
			_illustration.scale = Vector2.ONE
			_illustration.modulate.a = 0.0 if transition == &"fade" else _illustration.modulate.a
			_fade(_illustration, "modulate:a", 1.0, seconds)


func hide_illustration(seconds: float) -> void:
	if _illustration_id.is_empty() and not _illustration.visible:
		return
	_illustration_id = &""
	_illustration_placeholder = false
	var tween: Tween = _fade(_illustration, "modulate:a", 0.0, seconds)
	if tween == null:
		_illustration.hide()
	else:
		tween.finished.connect(_hide_faded_illustration)


func apply_camera(camera: Dictionary) -> void:
	_camera = camera.duplicate(true)
	var kind: StringName = StringName(StoryBeat._string(camera, "kind", "hold"))
	var seconds: float = maxf(0.0, StoryBeat._number(camera, "seconds", 4.0))
	_stage.pivot_offset = _root.size / 2.0
	match kind:
		&"push_in", &"pull_out":
			var fallback: float = 1.06 if kind == &"push_in" else 1.0
			var target: float = StoryBeat._number(camera, "to_scale", fallback)
			_fade(_stage, "scale", Vector2.ONE * target, seconds)
		&"pan":
			var offset: Array = camera.get("offset", [0, 0])
			var x: float = offset[0]
			var y: float = offset[1]
			var shift: Vector2 = Vector2(x, y) * _root.size
			_fade(_stage, "position", shift, seconds)
		_:
			pass


func seal_page(slot: int, text: String) -> void:
	var stand: StringName = SLOT_STANDS.get(slot, STAND_CENTER)
	if stand == STAND_NONE:
		stand = STAND_CENTER
	var caption: Label = _captions[stand]
	caption.text = text
	caption.show()
	_layout()


func set_waiting(waiting: bool) -> void:
	_waiting = waiting
	if is_instance_valid(_hotspot):
		_hotspot.mouse_filter = (
			Control.MOUSE_FILTER_STOP if waiting and _active else Control.MOUSE_FILTER_IGNORE
		)


## 层 8 在战斗画面与牌桌（层 5、6）之上，不收起会把单挑整个盖住（RC-381 的插画、RC-382 的立绘与暗幕）。
## 立绘、插图、压暗的状态照留，放回来就是开打前的样子。
func set_yielded(yielded: bool) -> void:
	_yielded = yielded
	_cast.visible = not yielded
	_stage.visible = not yielded
	_dim.visible = not yielded
	_skip.visible = _active and _skippable and not yielded


func finish_transitions() -> void:
	_finish_tweens()


func snapshot() -> Dictionary:
	var portraits: Dictionary = {}
	for stand: StringName in _stands:
		if _stands[stand].visible:
			portraits[String(stand)] = _members.get(stand, -1)
	if _solo_member >= 0:
		portraits["speaker"] = _solo_member
	var captions: Dictionary = {}
	for stand: StringName in _captions:
		var caption: Label = _captions[stand]
		if caption.visible:
			captions[String(stand)] = caption.text
	# 快照用无类型数组，便于与测试中的字面量直接比较。
	var placeholder_stands: Array = []
	for stand: StringName in _placeholders:
		if _placeholders[stand] and portraits.has(String(stand)):
			placeholder_stands.append(String(stand))
	placeholder_stands.sort()
	var windows: Array = []
	windows.assign(_windows)
	return {
		"active": _active,
		"tier": String(_tier),
		"backdrop": String(_backdrop),
		"windows": windows,
		"current": _current,
		"portraits": portraits,
		"placeholders": placeholder_stands,
		"captions": captions,
		"illustration": String(_illustration_id),
		"illustration_placeholder": _illustration_placeholder,
		"illustration_visible": _illustration.visible and _illustration.modulate.a > 0.0,
		"dim": snappedf(_dim.color.a, 0.01),
		"camera": _camera.duplicate(true),
		"stage": str(_stage_request.get("key", "")),
		"actors": _actor_requests.size(),
		"skippable": _skippable,
		"yielded": _yielded,
		"waiting": _waiting,
		"text_layout": String(text_box.layout) if is_instance_valid(text_box) else "",
	}


## 热区覆盖全屏，远大于 44pt；只在等待确认时拦截点击。确认动作含鼠标左键（触屏经鼠标模拟）。
## 门槛②：等待时热区是 STOP，右键（app_cancel）被 GUI 吃掉、到不了 _unhandled_input，在这里同样按跳过处理。
func _hotspot_input(event: InputEvent) -> void:
	if _waiting and GameInputActions.pressed(event, &"app_confirm"):
		_hotspot.accept_event()
		advance_requested.emit()
	elif _active and _skippable and GameInputActions.pressed(event, &"app_cancel"):
		_hotspot.accept_event()
		skip_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _active and _skippable and not _yielded and GameInputActions.pressed(event, &"app_cancel"):
		get_viewport().set_input_as_handled()
		skip_requested.emit()


func _refresh_focus() -> void:
	# RC-289：事件外（设施底图开演前先发调色信号等）不碰立绘和正文框版式，
	# 否则导演记下的“原版式”成了剧情版式，事件结束后 HUD 一直让出画布。
	if not _active:
		return
	var speaking: StringName = SLOT_STANDS.get(_current, STAND_NONE)
	if not _line_stand.is_empty():
		speaking = _line_stand
	if _solo_mode():
		_refresh_solo(speaking)
		return
	for stand: StringName in _stands:
		var picture: TextureRect = _stands[stand]
		var lit: bool = stand == speaking or speaking == STAND_NONE
		var value: float = SPEAKER_BRIGHTNESS if lit else LISTENER_BRIGHTNESS
		picture.self_modulate = Color(value, value, value) * light_tint
		# 用户 11-08：说话人不再轻推放大，立绘大小整段不变。
		picture.scale = Vector2.ONE
	if is_instance_valid(text_box):
		# RC-283：三人站位版式也照 cue 挂名牌，规则同单人版式（说话人站位上有立绘，或无立绘的称呼）。
		var member: int = -1
		if speaking != STAND_NONE and not _placeholders.get(speaking, true):
			member = _members.get(speaking, -1)
		text_box.set_speaker(_plate_for(member), null)
		var layout: StringName = SLOT_LAYOUTS.get(_current, &"story_narration")
		text_box.set_layout(&"story_caption" if _tier == TIER_A else layout)


## C4 第 4 步：剧情立绘的时段乘色（FacilityStoryBackdrop.tint_changed 接到这里）。
func set_light_tint(value: Color) -> void:
	light_tint = value
	if is_instance_valid(_solo):
		_solo.self_modulate = value
	_refresh_focus()


func _solo_mode() -> bool:
	return _tier != TIER_A or solo_always


## 单人版式：三个站位只记人不显示；当前窗口站位上的人（有立绘的）站到左侧单人位，名牌跟着他。
func _refresh_solo(speaking: StringName) -> void:
	for stand: StringName in _stands:
		_stands[stand].hide()
	var member: int = -1
	if speaking != STAND_NONE and not _placeholders.get(speaking, true):
		member = _members.get(speaking, -1)
	var texture: Texture2D = _stands[speaking].texture if member >= 0 else null
	_show_solo(member, texture)
	if is_instance_valid(text_box):
		text_box.set_speaker(_plate_for(member), null)
		var layout: StringName = SLOT_LAYOUTS.get(_current, &"story_narration")
		text_box.set_layout(layout)


## 名牌照 cue；没有立绘时只给无立绘的称呼（侍从、卫兵等，TITLE）和表里点了名字的人（NAMED，
## 如伦敦交船的“工匠”、起名前的“搭船者”）挂名牌，其余不挂（RC-044 RC13 复测）。
func _plate_for(member: int) -> String:
	if _cue == null:
		return ""
	var titled: bool = _cue.kind == StageCue.Kind.TITLE or _cue.kind == StageCue.Kind.NAMED
	return str(cue_label.call(_cue)) if member >= 0 or titled else ""


func _show_solo(member: int, texture: Texture2D) -> void:
	if member == _solo_member:
		return
	# 先切窗口（左侧位暂时没人，淡出）再到立绘（淡入）时两段补间会叠在一起，前一段收尾的 hide 会把
	# 新说话人藏掉：开始新的一段前先停掉上一段。
	if _solo_tween != null and _solo_tween.is_valid():
		_solo_tween.kill()
	var had: bool = _solo.visible and _solo.modulate.a > 0.0
	_solo_member = member
	if time_scale <= 0.0 or not is_inside_tree():
		_solo.visible = member >= 0
		_solo.texture = texture
		_solo.modulate.a = 1.0
		_fit_solo()
		return
	var tween: Tween = create_tween()
	_solo_tween = tween
	_tweens.append(tween)
	tween.finished.connect(func() -> void: _tweens.erase(tween))
	if had:
		tween.tween_property(_solo, "modulate:a", 0.0, SOLO_FADE_OUT * time_scale)
	if member < 0:
		tween.tween_callback(_solo.hide)
		return
	tween.tween_callback(
		func() -> void:
			_solo.texture = texture
			_solo.modulate.a = 0.0
			_fit_solo()
			_solo.show()
	)
	tween.tween_property(_solo, "modulate:a", 1.0, SOLO_FADE_IN * time_scale)


func _clear_solo() -> void:
	_solo_member = -1
	if is_instance_valid(_solo):
		_solo.hide()
		_solo.texture = null
	if is_instance_valid(text_box):
		text_box.set_speaker("", null)


func _stand_in_use(stand: StringName) -> bool:
	for slot: int in _windows + [_current]:
		if SLOT_STANDS.get(slot, STAND_CENTER) == stand:
			return true
	return false


func _clear_stand(stand: StringName) -> void:
	if not _stands.has(stand):
		return
	if stand == _line_stand:
		_drop_line()
	_stands[stand].hide()
	_captions[stand].hide()
	_members.erase(stand)
	_placeholders.erase(stand)


func _hide_after_event() -> void:
	if not _active:
		_root.hide()


func _hide_faded_illustration() -> void:
	if _illustration_id.is_empty():
		_illustration.hide()


func _fade(target: Object, property: String, value: Variant, seconds: float) -> Tween:
	if time_scale <= 0.0 or seconds <= 0.0 or not is_inside_tree():
		target.set_indexed(NodePath(property), value)
		return null
	var tween: Tween = create_tween()
	tween.tween_property(target, NodePath(property), value, seconds * time_scale)
	_tweens.append(tween)
	tween.finished.connect(func() -> void: _tweens.erase(tween))
	return tween


func _finish_tweens() -> void:
	for tween: Tween in _tweens.duplicate():
		if tween.is_valid():
			# 一步推到终点：跳过与逐步播放的最终画面一致。
			tween.custom_step(1.0e6)
	_tweens.clear()


func _layout() -> void:
	if not is_instance_valid(_root):
		return
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	# 用户 11-09 选方案 A：立绘高 80%、头顶留白 4%，大小位置只按窗口算，整段对话固定。
	# 立绘只画到腰：下沿至少压进剧情框上沿以下 STAND_SINK，至多到剧情框底边，截断边不露。
	# 立绘是方图（test_portrait_art_is_square），框取正方形，按比例居中时正好填满、底边不上浮。
	# 剧情框按界面倍率贴底（HdStoryBox），取实际上下沿。
	var box: Rect2 = HdStoryBox.box_rect(viewport)
	var top: float = safe.position.y + viewport.y * STAND_TOP
	var height: float = clampf(
		viewport.y * STAND_HEIGHT, box.position.y + viewport.y * STAND_SINK - top, box.end.y - top
	)
	var baseline: float = top + height
	var width: float = height
	# 用户 12-09：按人物摆（StoryStandFit）。头顶贴头顶线（方框顶边再往下 _fit_drop，留白一致），
	# 肩宽统一；图短的放大到图底够着裁剪线。框上沿以下的部分由 _cast 裁掉。
	_fit_width = viewport.y * StoryStandFit.BODY_WIDTH
	_fit_bottom = box.position.y + viewport.y * StoryStandFit.CLIP_OVERLAP
	_fit_drop = viewport.y * (StoryStandFit.HEAD_LINE - STAND_TOP)
	# 用户 12-09：剧情框是底部通栏，框上沿以下左右也不许露人；立绘裁在框上沿（多 CLIP_OVERLAP 藏进框边）。
	_cast.offset_bottom = box.position.y + viewport.y * StoryStandFit.CLIP_OVERLAP - viewport.y
	var places: Dictionary[StringName, float] = {
		STAND_LEFT: safe.position.x + viewport.x * 0.02,
		STAND_CENTER: (viewport.x - width) / 2.0,
		STAND_RIGHT: safe.end.x - width - viewport.x * 0.02,
	}
	_solo_slot = Rect2(Vector2(places[STAND_LEFT], baseline - height), Vector2(width, height))
	_fit_solo()
	# 用户 11-09：窄屏两人同屏时左右立绘缩小到不相交（中间留 STAND_GAP），下沿照旧；单人与宽屏不变。
	var side: float = minf(width, (safe.size.x - viewport.x * (0.02 * 2.0 + STAND_GAP)) / 2.0)
	var pair: Dictionary[StringName, float] = {
		STAND_LEFT: places[STAND_LEFT],
		STAND_CENTER: (viewport.x - side) / 2.0,
		STAND_RIGHT: safe.end.x - side - viewport.x * 0.02,
	}
	for stand: StringName in _stands:
		_slots[stand] = Rect2(Vector2(pair[stand], baseline - side), Vector2(side, side))
		_fit_stand(stand)
		var caption: Label = _captions[stand]
		var caption_top: float = maxf(safe.position.y, baseline - side - UiScale.px(64))
		caption.position = Vector2(pair[stand], caption_top)
		caption.size = Vector2(side, UiScale.px(56))
	_illustration.position = Vector2.ZERO
	_illustration.size = viewport
	_illustration.pivot_offset = viewport / 2.0
	_skip.reset_size()
	_skip.position = Vector2(
		safe.end.x - _skip.size.x - UiScale.px(16), safe.position.y + UiScale.px(64)
	)


## 按人物重摆一个站位的立绘（换图、换窗口大小时）；占位图照站位方框摆。窄屏两人同屏时站位方框缩小，
## 躯干宽按同一比例缩小，头顶贴方框顶边。
func _fit_stand(stand: StringName) -> void:
	if not _stands.has(stand) or not _slots.has(stand):
		return
	var picture: TextureRect = _stands[stand]
	var slot: Rect2 = _slots[stand]
	var member: int = _members.get(stand, -1)
	var rect: Rect2 = _fitted(picture.texture, member, slot)
	picture.position = rect.position
	picture.size = rect.size
	picture.pivot_offset = Vector2(rect.size.x / 2.0, rect.size.y)


func _fit_solo() -> void:
	if not is_instance_valid(_solo) or _solo_slot.size == Vector2.ZERO:
		return
	var rect: Rect2 = _fitted(_solo.texture, _solo_member, _solo_slot)
	_solo_home = rect.position
	_solo.position = rect.position
	_solo.size = rect.size


func _fitted(texture: Texture2D, member: int, slot: Rect2) -> Rect2:
	if member < 0 or resolver == null:
		return slot
	if texture == null or texture == _placeholder_portrait:
		return slot
	var shrink: float = slot.size.y / maxf(1.0, _solo_slot.size.y)
	var edges: Vector2 = StoryStandFit.shoulders(
		resolver, StringName("original:portrait:%d" % member)
	)
	var rect: Rect2 = StoryStandFit.fit(
		texture,
		slot.get_center().x,
		_fit_width * minf(1.0, shrink),
		slot.position.y + _fit_drop,
		_fit_bottom,
		edges
	)
	return slot if rect.size == Vector2.ZERO else rect


func _portrait_placeholder() -> Texture2D:
	if _placeholder_portrait == null:
		# 中性占位：灰色半身剪影的径向渐变，不代表任何人物。
		var gradient: Gradient = Gradient.new()
		gradient.set_color(0, Color(0.55, 0.55, 0.58, 0.9))
		gradient.set_color(1, Color(0.55, 0.55, 0.58, 0.0))
		var texture: GradientTexture2D = GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.45)
		texture.fill_to = Vector2(0.5, 0.0)
		texture.width = 256
		texture.height = 256
		_placeholder_portrait = texture
	return _placeholder_portrait


func _illustration_placeholder_texture() -> Texture2D:
	if _placeholder_illustration == null:
		# 中性占位：16:9 深色渐变，插画交付前用于 A 级样例与缺图时的 B 级插图。
		var gradient: Gradient = Gradient.new()
		gradient.set_color(0, Color(0.16, 0.18, 0.22))
		gradient.set_color(1, Color(0.05, 0.06, 0.08))
		var texture: GradientTexture2D = GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill_from = Vector2(0.5, 0.0)
		texture.fill_to = Vector2(0.5, 1.0)
		texture.width = 320
		texture.height = 180
		_placeholder_illustration = texture
	return _placeholder_illustration
