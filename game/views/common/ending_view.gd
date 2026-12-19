# K15 表现层 · 结局过场（#219；A4 定稿帧还原，分镜 local/ui-spec/a4/分镜-结局演出.md 第六节，用户 11-14 定）。
# play(spec) 按 EndingCutscenePlan 分段播放：
#   章题（结-03）纯黑金线，主角全名＋副题；
#   对白、授爵（结-04/05）上下遮幅之间放插画与左右立绘，对白用剧情同款羊皮纸通栏框，名牌随说话人左右换边；
#   收尾旁白、后日谈（结-06/07）遮幅里的字幕，后日谈上遮幅挂“其后”；
#   历史尾声（结-08）电影片尾式自下而上滚动，四张历史插画依次叠化压暗作底；
#   终（结-09，遮幅收起满屏）；制作名单（结-10）黑底滚动，主线滚完停在游戏 logo；统计卡（结-11）居中横卡。
# 提示条在上遮幅右侧，按最近用的设备换键帽；“跳过”并进提示条，按跳过键或点它先出确认（结-12）；输入走 GameInputActions。
# 原版对白经 UiPort.show_text 逐句显示，其余文字本层排版；只播画面，不读写状态、不判规则、不碰随机。
class_name EndingView
extends EndingStageBase

## 玩家要求推进本层自己的等待（章题、字幕、终、名单末帧、统计卡）。
signal advanced

const LAYER: int = 7
## 长按确认超过此时长进入快进（文字立即打完并自动推进；滚动加速）。
const HOLD_FAST_SECONDS: float = 0.45
const FADE_SECONDS: float = 0.6
const CAMERA_SECONDS: float = 14.0
## 授爵分支未绑定 175D 时，授爵画面停留的时长（可点按提前结束）。
const DUKE_HOLD_SECONDS: float = 2.5
## 章题停留（可点按提前结束）。
const CHAPTER_SECONDS: float = 3.0
## 上下遮幅各高多少（1080 设计像素，按画面高等比：720 下即 80）。定稿帧为 120；用户另定时只改这里，
## 插画区、字幕、片尾滚动、上遮幅提示条都跟着它算。对白框（结-04）落在遮幅之间。
const BAR: float = 120.0
const STORY_BOX: Rect2 = Rect2(48, 686, 1824, 256)
const FIN_DIM: float = 0.55
const CARD_DIM: float = 0.35
const HISTORY_DIM: float = 0.55
## 片尾滚动：每秒上移的设计像素；长按确认时的倍数。
const SCROLL_SPEED: float = 60.0
const SCROLL_FAST: float = 6.0
const SUBTITLE_SIZE: int = 30
const CHAPTER_NAME_SIZE: int = 64
const FIN_SIZE: int = 96
## 原版 END 主角对白函数（180D、175D）里的段：这几段放对白曲，之后换收尾曲。
const ROUTE_SEGMENTS: Array[StringName] = [
	EndingCutscenePlan.SEGMENT_CHAPTER,
	EndingCutscenePlan.SEGMENT_DIALOGUE,
	EndingCutscenePlan.SEGMENT_CLOSING,
	EndingCutscenePlan.SEGMENT_DUKE,
]
const STORY_LAYOUT: StringName = &"story_ending"
const GOLD: Color = Color("e6cf94")
const SUBTITLE_INK: Color = Color("f3e8cf")

var text_box: GameTextBox
var career: bool = false
## 演出时长倍率；0 表示转场立即完成（测试与动画速度 0）。
var time_scale: float = 1.0
## 测试用：本层等待立即返回（原版文字仍走 UiPort.show_text）。
var auto_advance: bool = false
## 外部要求的快进（测试与调试）；长按确认另行触发。
var fast_forward: bool = false
## 本次演出进入过的段落（跳过与否应相同）。
var timeline: Array[String] = []
var playing: bool = false
var margin: float = EndingArt.DEFAULT_MARGIN
## 最近一次输入的设备：&"mouse"、&"keyboard"、&"controller"。
var device: StringName = &"mouse"
var skip_prompt: EndingSkipPrompt
var _ctx: FlowContext
var _owner: GameState
var _art: ArtResolver
var _labels: Callable
var _names: Callable
var _seen: Callable
var _spec_key: String = ""
var _aborted: bool = false
var _skip_segment: bool = false
var _skip_all: bool = false
var _waiting: bool = false
var _held: float = 0.0
var _hold_token: int = 0
var _segment_id: StringName = &""
var _art_id: StringName = &""
var _focus: Vector2 = Vector2.ZERO
var _art_placeholder: bool = false
var _camera_kind: StringName = EndingCutscenePlan.CAMERA_HOLD
var _speaker_name: String = ""
var _card_texts: Array[String] = []
var _tweens: Array[Tween] = []
var _bars_on: bool = false
var _scrolling: bool = false
var _layer: CanvasLayer
var _root: Control
var _camera: Control
var _pictures: Array[TextureRect] = []
var _front: int = 0
var _shade: ColorRect
var _bars: Array[ColorRect] = []
var _stand_set: EndingStands = EndingStands.new()
## 与 _stand_set 同一份（快照与测试直接读）。
var _stands: Dictionary[StringName, TextureRect] = _stand_set.pictures
var _stand_labels: Dictionary[StringName, Label] = _stand_set.labels
var _stand_images: Dictionary[StringName, int] = _stand_set.images
var _chapter: EndingChapter
var _subtitle: Label
var _arrow: Control
var _heading: HBoxContainer
var _heading_label: Label
var _credits: EndingCredits
var _fin: Label
var _logo: EndingEndFrame
## 遮幅开合：1 全开，0 收起（结-09“终”时补间收起、海图铺满，用户 11-23 定；跳过时一步到位）。
var _bar_open: float = 1.0:
	set = _set_bar_open
var _card_builder: EndingCareerCard
var _card: PanelContainer
var _card_back: Button
var _decision: Dictionary = {}
var _hotspot: Control
var _hint: EndingHints
## 提示条里“跳过”那一组上的透明钮（EndingHints.skip）。
var _skip: Button


func configure(session: GameSession, art: ArtResolver, speed: float = 1.0) -> void:
	_ctx = session.ctx
	_owner = _ctx.state
	_art = art
	time_scale = 0.0 if speed <= 0.0 else 1.0 / speed
	margin = EndingArt.margin(art)
	if _hint != null:
		_hint.strip.set_art(art)
	queue_redraw()


func set_label_resolver(resolver: Callable) -> void:
	_labels = resolver
	if _hint != null:
		_hint.labels = resolver


## A4 结-04：头像图号 → 名牌文字（组合根经 core StageResolver.ending_line 认人）。
func set_speaker_names(resolver: Callable) -> void:
	_names = resolver


## A4 结-12：结局键 → 这台机器看过没有（组合根读偏好 endings_seen）。
func set_seen_check(check: Callable) -> void:
	_seen = check


func play(spec: Dictionary) -> bool:
	_decision = spec if spec["kind"] == EndingCutscenePlan.KIND_DEFEAT else {}
	career = spec["kind"] == &"career"
	queue_redraw()
	if _ctx == null or _owner == null:
		return false
	_aborted = false
	_skip_all = false
	playing = true
	timeline.clear()
	_spec_key = str(spec.get("key", ""))
	var hero_id: int = spec.get("hero", -1)
	var hero: Person = _owner.person(hero_id)
	var name_arg: Variant = InformationText.person_first(hero) if hero != null else ""
	var duke_nation: int = EndingFlow.duke_nation(hero)
	var segments: Array[EndingCutscenePlan.Segment] = EndingCutscenePlan.build(
		spec, _ctx.data.ending_sequences(), name_arg, duke_nation, _names
	)
	_begin()
	var card: Dictionary = spec.get("card", {})
	# 缺口 #9：路线台词（对白、高潮、授爵）放完后换收尾曲；core 在 spec 里给了换曲点才换。
	var switch_at: int = spec.get("music_switch", -1)
	var switch_music: bool = switch_at >= 0
	for segment: EndingCutscenePlan.Segment in segments:
		if not _alive():
			break
		# 跳过全部：直接到最后一屏（生涯为统计卡，主线结束演出）。
		if _skip_all and segment.id != EndingCutscenePlan.SEGMENT_CARD:
			continue
		if switch_music and not segment.id in ROUTE_SEGMENTS:
			switch_music = false
			_ctx.events.emit(&"audio.music", {"track": EndingFlow.ENDING_CLOSING_MUSIC})
		await _play_segment(segment, hero, card)
	var completed: bool = _alive()
	playing = false
	_close_prompt()
	_hint.clear()
	_set_waiting(false)
	_release_box()
	return completed


## 跳过本段：结束当前段，直接进入下一段；转场推到终点，使画面与逐句播放的结尾一致。
func request_skip() -> void:
	if not playing or _skip_segment or not _decision.is_empty():
		return
	_skip_segment = true
	_finish_tweens()
	# 收起文字框会同步把演出推进到下一段（下一段已在等待），这时不能再发 advanced，否则连下一段也跳掉。
	if text_box != null and text_box.active:
		text_box.dismiss()
	elif _waiting:
		advanced.emit()


## 跳过全部：本段与之后的段落都不再播放（生涯结局仍停在统计卡）。
func request_skip_all() -> void:
	if not playing:
		return
	_skip_all = true
	request_skip()


## 跳过键、点提示条“跳过”：先出确认卡（结-12）。看过这个结局才给“跳过全部”。
func request_skip_prompt() -> void:
	if not playing or skip_prompt.is_open() or _segment_id == EndingCutscenePlan.SEGMENT_CARD:
		return
	var seen: bool = false
	if _seen.is_valid() and not _spec_key.is_empty():
		seen = _seen.call(_spec_key)
	_set_box_input(false)
	# 确认框有自己的提示条（决定／继续观看），画面上的那条先收起。
	_hint.strip.visible = false
	_skip.hide()
	skip_prompt.open(_art, _labels, seen, _hint.prompt_sets(), device)


## 只读快照，供测试核对段落画面与终态。
func snapshot() -> Dictionary:
	var stands: Dictionary = {}
	for side: StringName in _stands:
		if _stands[side].visible:
			stands[String(side)] = _stand_images.get(side, -1)
	var card: Array = []
	card.assign(_card_texts)
	return {
		"segment": String(_segment_id),
		"art": String(_art_id),
		"art_placeholder": _art_placeholder,
		"camera": String(_camera_kind),
		"camera_scale": snappedf(_camera.scale.x, 0.0001),
		"camera_offset": snappedf(_camera.position.x - _band().position.x, 0.01),
		"stands": stands,
		"speaking": String(_stand_set.speaking),
		"speaker": _speaker_name,
		"caption": _subtitle.text if _subtitle.visible else "",
		"fin": _fin.visible,
		"logo": _logo.visible,
		"logo_line": _logo.line.text if _logo.visible else "",
		"bars": _bars_on,
		"card": card if is_instance_valid(_card) and _card.visible else [],
		"shade": snappedf(_shade.color.a, 0.01),
	}


func attach_text_box(box: GameTextBox) -> void:
	text_box = box


func _ready() -> void:
	GameInputActions.ensure()
	get_viewport().size_changed.connect(queue_redraw)
	# 舞台缩放由组合根在加入树后设置；全局变换变化时重绘铺满区域。
	set_notify_transform(true)
	_build()
	get_viewport().size_changed.connect(_layout)
	_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		queue_redraw()


func on_event(event: GameEvent) -> void:
	# 过场播放中由本层决定文字框版式；以下只服务未绑定演出时的文字版路径。
	if playing:
		return
	if event.type == &"app.ending_started":
		career = event.data.get("kind", &"main") == &"career"
		queue_redraw()
	elif event.type == &"app.ending_line" and text_box != null:
		text_box.set_layout(StringName("ending_" + str(event.data.get("layout", "narration"))))
	elif event.type == &"app.ending_career":
		career = true
		if text_box != null:
			text_box.set_layout(&"ending_narration")
		queue_redraw()


func leave() -> void:
	_aborted = true
	playing = false
	_finish_tweens()
	_close_prompt()
	if is_instance_valid(_root):
		_root.hide()
	advanced.emit()
	_release_box()
	if text_box != null:
		text_box.set_layout(&"classic")


## G1：视口矩形经逆变换换回已缩放舞台的本地坐标，任何缩放下都正好铺满屏幕。
func background_rect() -> Rect2:
	return _to_local_rect(Rect2(Vector2.ZERO, get_viewport_rect().size))


## 推拉上限：放大后四周裁掉的比例不超过 manifest 的推拉余量。
func camera_scale() -> float:
	return 1.0 + margin


## 平移幅度（相对插画区宽度）：放大后画面仍盖满插画区。
func pan_fraction() -> float:
	return (camera_scale() - 1.0) / 2.0


func _to_local_rect(screen: Rect2) -> Rect2:
	return get_global_transform_with_canvas().affine_inverse() * screen


func _draw() -> void:
	draw_rect(background_rect(), Color.BLACK)


func _process(delta: float) -> void:
	if not playing or skip_prompt.is_open():
		_held = 0.0
		return
	_hint.place_skip(_root.global_position, playing)
	# 长按确认（键盘、手柄、鼠标；触屏经鼠标模拟）进入快进，松开即恢复逐句。
	_held = _held + delta if Input.is_action_pressed(&"app_confirm", true) else 0.0
	if _scrolling or not _decision.is_empty():
		return
	if fast_forward or _held >= HOLD_FAST_SECONDS:
		_finish_tweens()
		if text_box != null and text_box.active:
			text_box.advance()
		elif _waiting and (fast_forward or _segment_id != EndingCutscenePlan.SEGMENT_CARD):
			# 长按快进不替玩家点统计卡的“回到标题”；外部快进（测试）照常推进。
			advanced.emit()


func _input(event: InputEvent) -> void:
	_track_device(event)
	if not playing or skip_prompt.is_open():
		return
	if not is_instance_valid(_card) or not _card.is_visible_in_tree():
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		# 统计卡保留焦点反馈；先按应用映射回答，不能让旧 ui_accept 先点返回。
		_unhandled_input(event)
		for action: StringName in [
			&"ui_accept", &"ui_cancel", &"ui_up", &"ui_down", &"ui_left", &"ui_right"
		]:
			if event.is_action(action):
				get_viewport().set_input_as_handled()
				return


func _unhandled_input(event: InputEvent) -> void:
	if not playing or skip_prompt.is_open():
		return
	if _waiting and not _decision.is_empty():
		if _card_builder.handle_action(event):
			get_viewport().set_input_as_handled()
		return
	if GameInputActions.pressed(event, &"app_menu"):
		get_viewport().set_input_as_handled()
		request_skip_prompt()
	elif (
		_waiting
		and (
			GameInputActions.pressed(event, &"app_confirm")
			or GameInputActions.pressed(event, &"app_cancel")
		)
	):
		get_viewport().set_input_as_handled()
		advanced.emit()


## 热区覆盖全屏，远大于 44pt：点按推进文字或本层等待。
func _hotspot_input(event: InputEvent) -> void:
	if not playing or skip_prompt.is_open() or not _decision.is_empty():
		return
	if not GameInputActions.pressed(event, &"app_confirm"):
		return
	_hotspot.accept_event()
	if text_box != null and text_box.active:
		text_box.advance()
	elif _waiting:
		advanced.emit()


func _track_device(event: InputEvent) -> void:
	var next: StringName = EndingHints.device_for(event, device)
	if next != device:
		device = next
		_hint.strip.set_device(device)
		skip_prompt.set_device(device)
		_layout_hints()


func _alive() -> bool:
	return not _aborted and _ctx != null and _ctx.state == _owner and is_inside_tree()


func _begin() -> void:
	_finish_tweens()
	_root.show()
	_shade.color.a = 0.0
	_subtitle.hide()
	_arrow.hide()
	_heading.hide()
	_fin.hide()
	_logo.hide()
	_chapter.hide()
	_credits.hide()
	_clear_card()
	_stand_set.clear(_art, _label, _fade)
	_set_bars(false)
	_hotspot.mouse_filter = Control.MOUSE_FILTER_STOP


func _play_segment(segment: EndingCutscenePlan.Segment, hero: Person, card: Dictionary) -> void:
	timeline.append(String(segment.id))
	_segment_id = segment.id
	_skip_segment = false
	match segment.id:
		EndingCutscenePlan.SEGMENT_CHAPTER:
			await _play_chapter(segment, hero)
		EndingCutscenePlan.SEGMENT_DIALOGUE, EndingCutscenePlan.SEGMENT_DUKE:
			_enter_picture(segment.art, segment.camera)
			_hint.story()
			_layout_hints()
			_set_stand(EndingCutscenePlan.SIDE_LEFT, segment.left)
			_set_stand(EndingCutscenePlan.SIDE_RIGHT, segment.right)
			_stand_set.focus(&"")
			for line: EndingCutscenePlan.Line in segment.lines:
				if line.speaker >= 0:
					_set_stand(line.side, line.speaker)
				_stand_set.focus(line.side if line.speaker >= 0 else &"")
				await _say(line)
			if segment.lines.is_empty():
				await _hold(DUKE_HOLD_SECONDS)
			_stand_set.focus(&"")
		EndingCutscenePlan.SEGMENT_CLOSING, EndingCutscenePlan.SEGMENT_EPILOGUE:
			_stand_set.clear(_art, _label, _fade)
			_enter_picture(segment.art, segment.camera)
			_hint.story()
			_layout_hints()
			_heading.visible = segment.id == EndingCutscenePlan.SEGMENT_EPILOGUE
			_heading_label.text = _label(TextRef.ui("ending.epilogue_heading"))
			_layout()
			for line: EndingCutscenePlan.Line in segment.lines:
				if _skip_segment or not _alive():
					break
				await _caption(_label(line.text))
		EndingCutscenePlan.SEGMENT_HISTORY:
			await _play_history(segment)
		EndingCutscenePlan.SEGMENT_FIN:
			_subtitle.hide()
			_arrow.hide()
			_credits.hide()
			_hint.clear()
			_layout_hints()
			_fade(_shade, "color:a", FIN_DIM, FADE_SECONDS)
			_fade(self, "_bar_open", 0.0, FADE_SECONDS * 2.0)
			if not _art_id.is_empty():
				_show_scene(_art_id, EndingCutscenePlan.CAMERA_HOLD, false)
			_fin.text = _label(segment.lines[0].text) if not segment.lines.is_empty() else ""
			_fin.show()
			_fin.modulate.a = 0.0
			_fade(_fin, "modulate:a", 1.0, FADE_SECONDS * 2.0)
			await _wait()
		EndingCutscenePlan.SEGMENT_CREDITS:
			await _play_credits()
		EndingCutscenePlan.SEGMENT_CARD:
			_play_card_enter(segment, card)
			await _wait()
	_settle(segment)


func _play_chapter(segment: EndingCutscenePlan.Segment, hero: Person) -> void:
	_set_bars(false)
	_hint.clear()
	_layout_hints()
	_chapter.set_texts(
		_label(InformationText.person_name(hero)) if hero != null else "",
		_label(segment.lines[0].text) if not segment.lines.is_empty() else ""
	)
	_chapter.show()
	_chapter.modulate.a = 0.0
	_fade(_chapter, "modulate:a", 1.0, FADE_SECONDS)
	await _hold(CHAPTER_SECONDS)


## 收尾旁白、后日谈：遮幅里的字幕一句一页，右下奶油色翻页三角。
func _caption(text: String) -> void:
	_subtitle.text = text
	_subtitle.show()
	_subtitle.modulate.a = 0.0
	_fade(_subtitle, "modulate:a", 1.0, FADE_SECONDS * 0.5)
	_arrow.show()
	await _wait()


func _play_history(segment: EndingCutscenePlan.Segment) -> void:
	_stand_set.clear(_art, _label, _fade)
	_subtitle.hide()
	_arrow.hide()
	_heading.hide()
	_set_bars(true)
	_hint.scrolling()
	_layout_hints()
	_fade(_shade, "color:a", HISTORY_DIM, FADE_SECONDS)
	_credits.fill(EndingCredits.history_blocks(segment, _labels), _k())
	var thresholds: Array[float] = []
	var total: int = maxi(1, segment.lines.size())
	var counted: int = 0
	for group: int in segment.groups.size():
		thresholds.append(float(counted) / float(total))
		counted += segment.groups[group]
	var shown: Array[int] = [-1]
	var travel: Callable = func(progress: float) -> void:
		var index: int = 0
		for position: int in thresholds.size():
			if progress >= thresholds[position]:
				index = position
		if index != shown[0] and index < segment.group_art.size():
			shown[0] = index
			_show_scene(segment.group_art[index], EndingCutscenePlan.CAMERA_HOLD)
	await _scroll(travel, false)


func _play_credits() -> void:
	_stand_set.clear(_art, _label, _fade)
	_subtitle.hide()
	_arrow.hide()
	_fin.hide()
	_set_bars(true)
	_hint.scrolling()
	_layout_hints()
	# 制作名单接在黑底上（名单开始时插画淡到黑）。
	for picture: TextureRect in _pictures:
		_fade(picture, "modulate:a", 0.0, FADE_SECONDS)
	_fade(_shade, "color:a", 0.0, FADE_SECONDS)
	_art_id = &""
	_credits.fill(EndingCredits.credit_blocks(_labels), _k())
	await _scroll(Callable(), true)
	_credits.hide()
	if career or _skip_all or not _alive():
		return
	# 主线：滚完停在游戏 logo，右下“回到标题”。
	_skip_segment = false
	_logo.show_frame(EndingArt.logo(_art), _label(TextRef.ui("ending.credits.logo_line")), _fade)
	_hint.place = &"bottom_right"
	_hint.show([EndingHints.group("confirm", "ending.card.back")])
	_layout_hints()
	await _wait()


## 自下而上滚动：从插画区底边进场，history 滚到全部出画，credits 滚到末行停在画面下三分之一处。
func _scroll(progress: Callable, stop_inside: bool) -> void:
	_credits.show()
	var band: Rect2 = _band()
	var height: float = _credits.content_height()
	var start: float = band.size.y
	var finish: float = minf(start, band.size.y * 0.78 - height) if stop_inside else -height
	var current_y: float = start  # RCW-0261：用 64 位局部浮点推进，避开 32 位 Vector2.y 舍入死循环
	_credits.body.position = Vector2(0, current_y)
	var instant: bool = auto_advance or time_scale <= 0.0 or fast_forward
	_scrolling = true
	var travelled: float = 0.0
	var distance: float = maxf(1.0, start - finish)
	while not instant and not _skip_segment and _alive() and current_y > finish:
		await get_tree().process_frame
		if skip_prompt.is_open():
			continue
		var factor: float = SCROLL_FAST if _held >= HOLD_FAST_SECONDS else 1.0
		var speed: float = SCROLL_SPEED * _k() * factor / maxf(time_scale, 0.0001)
		var step: float = speed * get_process_delta_time()
		current_y = maxf(finish, current_y - step)
		_credits.body.position.y = current_y
		travelled += step
		if progress.is_valid():
			progress.call(clampf(travelled / distance, 0.0, 1.0))
	_scrolling = false
	_credits.body.position.y = finish
	if progress.is_valid():
		progress.call(1.0)


func _play_card_enter(segment: EndingCutscenePlan.Segment, card: Dictionary) -> void:
	_stand_set.clear(_art, _label, _fade)
	_set_bars(false)
	_show_scene(segment.art, EndingCutscenePlan.CAMERA_HOLD)
	_fade(_shade, "color:a", CARD_DIM, FADE_SECONDS)
	var closing: String = ""
	if not segment.lines.is_empty():
		var last: EndingCutscenePlan.Line = segment.lines[segment.lines.size() - 1]
		if not last.from_spec:
			closing = _label(last.text)
	_clear_card()
	_card_builder = EndingCareerCard.new()
	_card = _card_builder.build(_art, _labels, card, closing, _k())
	_root.add_child(_card)
	_root.move_child(_card, _hotspot.get_index() + 1)
	_card_back = _card_builder.back
	_card_builder.chosen.connect(
		func(action: StringName) -> void:
			if _waiting:
				if not _decision.is_empty():
					_decision["action"] = action
				advanced.emit()
	)
	_card_texts.assign(_card_builder.texts)
	_card_builder.place(_root.size, _k())
	_card.modulate.a = 0.0
	_fade(_card, "modulate:a", 1.0, FADE_SECONDS)
	if _card_builder.load_latest != null:
		_card_builder.load_latest.grab_focus.call_deferred()
		_hint.clear()
		return
	_card_back.grab_focus.call_deferred()
	_hint.place = &"bottom_left"
	_hint.show([EndingHints.group("confirm", "ending.card.back")])
	_layout_hints()


## 段落终态：跳过与逐句播放到此一致（最后一张画面、转场完成、文字收起）。
func _settle(segment: EndingCutscenePlan.Segment) -> void:
	if segment.id == EndingCutscenePlan.SEGMENT_HISTORY and not segment.group_art.is_empty():
		var last: StringName = segment.group_art.back()
		if _art_id != last:
			_show_scene(last, EndingCutscenePlan.CAMERA_HOLD)
		_credits.hide()
	if segment.id in [EndingCutscenePlan.SEGMENT_CLOSING, EndingCutscenePlan.SEGMENT_EPILOGUE]:
		_subtitle.hide()
		_arrow.hide()
		_heading.hide()
	if segment.id == EndingCutscenePlan.SEGMENT_CHAPTER:
		_chapter.hide()
	if segment.id == EndingCutscenePlan.SEGMENT_CREDITS:
		_credits.hide()
		_logo.hide()
	_finish_tweens()
	if text_box != null and text_box.active and _skip_segment:
		text_box.dismiss()


func _say(line: EndingCutscenePlan.Line) -> void:
	if _skip_segment or not _alive():
		return
	_speaker_name = line.name if line.speaker >= 0 else ""
	if text_box != null:
		text_box.set_meta(&"story_band", _story_rect())
		text_box.set_meta(&"story_plate_right", line.side == EndingCutscenePlan.SIDE_RIGHT)
		text_box.set_meta(&"story_parchment", true)
		text_box.set_layout(STORY_LAYOUT)
		text_box.set_speaker(_speaker_name, null)
	await _ctx.ui.show_text(line.text)


func _wait() -> void:
	if auto_advance or _skip_segment or not _alive():
		return
	_set_waiting(true)
	await advanced
	_set_waiting(false)


func _hold(seconds: float) -> void:
	if auto_advance or _skip_segment or not _alive() or time_scale <= 0.0 or fast_forward:
		return
	_hold_token += 1
	var token: int = _hold_token
	get_tree().create_timer(seconds * time_scale).timeout.connect(
		func() -> void:
			if _waiting and token == _hold_token:
				advanced.emit()
	)
	await _wait()
	# 提前点掉之后，这个定时器不能再去推进后面的等待。
	_hold_token += 1


func _set_waiting(value: bool) -> void:
	_waiting = value


## 进入有插画的段：开遮幅、换图。
func _enter_picture(art: StringName, camera: StringName) -> void:
	_set_bars(true)
	_shade.color.a = 0.0
	_show_scene(art, camera)


func _show_scene(art: StringName, camera: StringName, wide: bool = true) -> void:
	var previous: TextureRect = _pictures[_front]
	_front = 1 - _front
	var current: TextureRect = _pictures[_front]
	# 遮幅之间放图：有 8:3 宽幅版用宽幅版，否则按焦点区取景（不居中裁，保头脸）。
	var texture: Texture2D = EndingArt.scene(_art, art, current, wide)
	_art_placeholder = texture == null
	if texture == null:
		# 缺图回退中性占位，不报错退出（插画分批交付）；按实际缺的那张报一次。
		if not art.is_empty():
			Diagnostics.warn(&"ending.background_unbound", {"art": String(art)})
		texture = EndingArt.picture_placeholder()
	_art_id = art
	current.texture = texture
	_focus = EndingArt.place(current, _band().size)
	current.show()
	_camera.move_child(current, _camera.get_child_count() - 1)
	current.modulate.a = 0.0
	_fade(current, "modulate:a", 1.0, FADE_SECONDS)
	if previous.visible:
		_fade(previous, "modulate:a", 0.0, FADE_SECONDS)
	_apply_camera(camera)


## 推拉：中心放大到 1+余量；平移：保持放大并横移，始终在 manifest 安全区之内。
func _apply_camera(camera: StringName) -> void:
	_camera_kind = camera
	var band: Rect2 = _band()
	# 推拉以焦点区中心为支点（放大时头脸不出画）；平移仍以中心为支点。
	_camera.pivot_offset = _focus if camera == EndingCutscenePlan.CAMERA_PUSH else band.size / 2.0
	var full: float = camera_scale()
	var shift: float = pan_fraction() * band.size.x
	match camera:
		EndingCutscenePlan.CAMERA_PUSH:
			_camera.scale = Vector2.ONE
			_camera.position = band.position
			_fade(_camera, "scale", Vector2.ONE * full, CAMERA_SECONDS)
		EndingCutscenePlan.CAMERA_PAN:
			_camera.scale = Vector2.ONE * full
			_camera.position = band.position + Vector2(shift, 0.0)
			_fade(_camera, "position", band.position + Vector2(-shift, 0.0), CAMERA_SECONDS)
		_:
			_camera.scale = Vector2.ONE
			_camera.position = band.position


func _clear_card() -> void:
	if is_instance_valid(_card):
		_root.remove_child(_card)
		_card.queue_free()
	_card = null
	_card_back = null
	_card_builder = null
	_card_texts.clear()


func _label(ref: TextRef) -> String:
	if _labels.is_valid():
		var text: String = _labels.call(ref)
		return text
	return String(ref.id)


func _fade(target: Object, property: String, value: Variant, seconds: float) -> Tween:
	if time_scale <= 0.0 or seconds <= 0.0 or fast_forward or not is_inside_tree():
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
			# 一步推到终点：跳过、快进与逐步播放的最终画面一致。
			tween.custom_step(1.0e6)
	_tweens.clear()


func _layout_hints() -> void:
	if _hint != null and is_instance_valid(_root):
		_hint.layout(_root.size, _root.global_position, _k(), playing)


func _on_prompt(choice: StringName) -> void:
	_set_box_input(true)
	_hint.strip.visible = not _hint.strip.items().is_empty()
	match choice:
		EndingSkipPrompt.SEGMENT:
			request_skip()
		EndingSkipPrompt.ALL:
			request_skip_all()


func _close_prompt() -> void:
	if is_instance_valid(skip_prompt) and skip_prompt.is_open():
		skip_prompt.close()
		_hint.strip.visible = not _hint.strip.items().is_empty()
	_set_box_input(true)


## 确认卡开着时文字框不接键（确认键归卡上的钮）。
func _set_box_input(enabled: bool) -> void:
	if text_box == null:
		return
	text_box.set_process_unhandled_input(enabled)
	text_box.set_process_input(enabled)


func _release_box() -> void:
	if text_box == null:
		return
	if text_box.has_meta(&"story_band"):
		text_box.remove_meta(&"story_band")
	for key: StringName in [&"story_plate_right", &"story_parchment"]:
		if text_box.has_meta(key):
			text_box.remove_meta(key)
	text_box.set_speaker("", null)
	text_box.set_layout(&"ending_caption")


## 1920 设计倍率：按画面实际大小（1920×1080 取小），全屏演出不随界面缩放偏好变。
func _k() -> float:
	var viewport: Vector2 = (
		get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1920, 1080)
	)
	return minf(viewport.x / 1920.0, viewport.y / 1080.0)


## 插画区：开遮幅时在上下黑边之间，否则满屏。
func _band() -> Rect2:
	var viewport: Vector2 = _root.size if is_instance_valid(_root) else Vector2(1920, 1080)
	if not _bars_on:
		return Rect2(Vector2.ZERO, viewport)
	var bar: float = roundf(viewport.y * BAR / 1080.0 * _bar_open)
	return Rect2(0, bar, viewport.x, viewport.y - bar * 2.0)


## 对白框外框（像素）：结-04 定稿帧位置按画面高度等比，横向居中、不出画面。
func _story_rect() -> Rect2:
	var viewport: Vector2 = _root.size
	var unit: float = viewport.y / 1080.0
	var width: float = minf(STORY_BOX.size.x * unit, viewport.x - 2.0 * STORY_BOX.position.x * unit)
	return Rect2(
		(viewport.x - width) * 0.5, STORY_BOX.position.y * unit, width, STORY_BOX.size.y * unit
	)


func _set_bars(on: bool) -> void:
	_bars_on = on
	_bar_open = 1.0
	for bar: ColorRect in _bars:
		bar.visible = on
	_layout()


func _set_bar_open(value: float) -> void:
	_bar_open = value
	_layout()


func _build() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = LAYER
	add_child(_layer)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_root)
	var black: ColorRect = _rect(Color.BLACK)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(black)
	_camera = Control.new()
	_camera.clip_contents = true
	_camera.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_camera)
	for index: int in 2:
		var picture: TextureRect = TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.hide()
		_camera.add_child(picture)
		_pictures.append(picture)
	_shade = _rect(Color(0, 0, 0, 0))
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_shade)
	_stand_set.build(_root)
	_credits = EndingCredits.new()
	_root.add_child(_credits)
	for index: int in 2:
		var bar: ColorRect = _rect(Color.BLACK)
		bar.name = "Letterbox%d" % index
		bar.hide()
		_root.add_child(bar)
		_bars.append(bar)
	_subtitle = Label.new()
	_subtitle.name = "Subtitle"
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle.add_theme_color_override(&"font_color", SUBTITLE_INK)
	_subtitle.hide()
	_root.add_child(_subtitle)
	_arrow = EndingArt.next_arrow(SUBTITLE_INK)
	_root.add_child(_arrow)
	_heading = EndingCredits.heading_row("", 1.0, 30)
	_heading.name = "EpilogueHeading"
	_heading_label = _heading.get_node("HeadingText")
	_heading.hide()
	_root.add_child(_heading)
	_chapter = EndingChapter.new()
	_root.add_child(_chapter)
	_fin = Label.new()
	_fin.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fin.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fin.add_theme_color_override(&"font_color", SUBTITLE_INK)
	_fin.hide()
	_root.add_child(_fin)
	_logo = EndingEndFrame.new(SUBTITLE_INK)
	_root.add_child(_logo)
	_hotspot = Control.new()
	_hotspot.name = "AdvanceHotspot"
	_hotspot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hotspot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hotspot.gui_input.connect(_hotspot_input)
	_root.add_child(_hotspot)
	# 统计卡加在热区之上（_play_card_enter），按钮可直接点按。
	_hint = EndingHints.new(request_skip_prompt)
	_hint.labels = _labels
	_root.add_child(_hint.strip)
	_skip = _hint.skip
	_root.add_child(_skip)
	skip_prompt = EndingSkipPrompt.new()
	skip_prompt.answered.connect(_on_prompt)
	add_child(skip_prompt)
	_root.hide()


func _layout() -> void:
	if not is_instance_valid(_root):
		return
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var band: Rect2 = _band()
	_camera.size = band.size
	_camera.position = band.position
	for picture: TextureRect in _pictures:
		var center: Vector2 = EndingArt.place(picture, band.size)
		_focus = center if picture == _pictures[_front] else _focus
	var push: bool = _camera_kind == EndingCutscenePlan.CAMERA_PUSH
	_camera.pivot_offset = _focus if push else band.size / 2.0
	var bar: float = band.position.y
	_bars[0].position = Vector2.ZERO
	_bars[0].size = Vector2(viewport.x, bar)
	_bars[1].position = Vector2(0, viewport.y - bar)
	_bars[1].size = Vector2(viewport.x, bar)
	_stand_set.place(viewport, _story_rect())
	_layout_captions(viewport, bar)
	_chapter.place(viewport)
	_credits.place(band, _k(), viewport.y / 1080.0)
	var unit: float = viewport.y / 1080.0
	_fin.add_theme_font_override(&"font", UiSkinHd.font(true))
	_fin.add_theme_font_size_override(&"font_size", TextFit.font_size(FIN_SIZE, unit))
	_fin.position = Vector2(0.0, viewport.y * 0.3)
	_fin.size = Vector2(viewport.x, viewport.y * 0.4)
	_logo.place(viewport, unit)
	if is_instance_valid(_card_builder):
		_card_builder.place(viewport, _k())
	_layout_hints()


## 遮幅字幕：下遮幅正中两行，翻页三角在字幕右侧；“其后”在上遮幅正中。
func _layout_captions(viewport: Vector2, bar: float) -> void:
	var unit: float = viewport.y / 1080.0
	_subtitle.add_theme_font_override(&"font", UiSkinHd.font())
	_subtitle.add_theme_font_size_override(&"font_size", TextFit.font_size(SUBTITLE_SIZE, unit))
	_subtitle.add_theme_constant_override(&"line_spacing", roundi(6 * unit))
	_subtitle.position = Vector2(viewport.x * 0.2, viewport.y - bar)
	_subtitle.size = Vector2(viewport.x * 0.6, bar)
	_arrow.size = Vector2(28, 26) * unit
	_arrow.position = Vector2(viewport.x * 0.79, viewport.y - bar * 0.4)
	EndingArt.dress_arrow(_arrow, _art)
	_arrow.queue_redraw()
	EndingCredits.fit_heading(_heading, unit, 30)
	_heading.position = Vector2(
		roundf((viewport.x - _heading.size.x) * 0.5), roundf((bar - _heading.size.y) * 0.5)
	)


func _rect(color: Color) -> ColorRect:
	var rect: ColorRect = ColorRect.new()
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## 换一侧立绘（测试也直接调）。
func _set_stand(side: StringName, image: int) -> void:
	_stand_set.set_image(side, image, _art, _label, _fade)
