# K15 表现层 · 回想画廊的独立重看（#220，DEC-STORY-MODERN）。
# 只按 A 级描述文件逐拍播放：开始拍 → 每个文本拍（先应用插图、镜头与说话人，再显示该拍的台词）→ 结束拍。
# 不运行剧情 VM，不读写 GameState，不碰随机源；台词取改写键或原版文本 ID，参数取解锁时记下的值。
# 输入：确认动作推进（键盘 Enter/空格、手柄 A、鼠标左键/触屏点击热区），app_cancel 或“跳过”按钮结束。
class_name StoryReplay
extends Node

signal finished

## DEC-MODERNIZE 现代插句表（RC-054）：重看时在 after_text 那句之后照样插。
const MODERN_INSERTS: String = "res://content/story/modern_inserts.json"

var presenter: StoryPresenterBase
var text_box: GameTextBox
var text_service: TextService
var store: StoryGalleryStore
var playing: bool = false
var skipping: bool = false
## 显示过的文本键，按顺序，供测试核对。
var shown: Array[String] = []
## 已应用的拍序号。
var applied_beats: Array[int] = []
## C4：回想每句的说话人解析（main 注入，走核心 StageResolver，主角条目按头像认这段剧情的主角）。
## 参数：事件键、窗口、头像号、文本 ID；返回 StageCue 或 null。
var cue_for: Callable = func(_key: String, _window: int, _face: int, _text: String) -> StageCue:
	return null
## RC-301 跟进：解锁记录里没有底图键时按事件键推底图键（main 注入，FacilityStoryBackdrop.trigger_key）。
var fallback_backdrop: Callable = func(_key: String) -> StringName: return &""
var _art: ArtResolver


func setup(view: StoryPresenterBase, box: GameTextBox, art: ArtResolver) -> void:
	presenter = view
	text_box = box
	_art = art
	if presenter.get_parent() == null:
		add_child(presenter)
	presenter.configure(art, box)
	presenter.advance_requested.connect(_advance)
	presenter.skip_requested.connect(request_skip)


## 播放一个描述；结束（含跳过）后返回。重看总是允许跳过，玩家随时能回到画廊。
func play(description: StoryPresentation) -> void:
	if playing or description == null:
		return
	playing = true
	skipping = false
	shown.clear()
	applied_beats.clear()
	var previous_layout: StringName = text_box.layout
	# 重看没有现场的城市场景，普通底幕会透出标题图和游戏名（RC-128）。RC-301：解锁时记下了实玩垫的
	# 设施、府邸底图就照它铺，压暗与实玩相同；没有记录（街上剧情、旧版本解锁、缺图）时全黑。
	var picture: Texture2D = _backdrop_picture(description)
	presenter.set_backdrop_picture(picture)
	presenter.set_backdrop(
		description.backdrop if picture != null else StoryPresentation.BACKDROP_BLACK
	)
	presenter.begin_event("replay:" + description.event_key, StoryPresenterBase.TIER_A, true)
	for beat: StoryBeat in description.beats_at(StoryBeat.CUE_START):
		_apply(beat)
	for beat: StoryBeat in description.beats:
		if beat.cue != StoryBeat.CUE_TEXT:
			continue
		_apply(beat)
		_speaker(beat)
		var window: int = beat.speaker_window if beat.speaker_face >= 0 else 0
		presenter.apply_cue(_cue(description.event_key, window, beat.speaker_face, beat.text_id))
		var key: String = beat.text_id if beat.text_key.is_empty() else String(beat.text_key)
		shown.append(key)
		if skipping:
			continue
		var args: Array = []
		if store != null:
			args = store.args_for(description.event_key, beat.text_id)
		# 〔署名〕由 GameTextBox._signed 统一处理（有名牌去掉署名、没名牌拿它当名牌），这里不另去一份。
		text_box.append(_format(TextRef.of(StringName(key), args)))
		presenter.set_waiting(true)
		await text_box.wait_confirm()
		presenter.set_waiting(false)
		for row: Dictionary in _inserts_after(description.event_key, beat.text_id):
			await _insert(row)
			# 插完照这一拍的说话人还原窗口与立绘，与正常剧情插句后的还原一致。
			_speaker(beat)
	for beat: StoryBeat in description.beats_at(StoryBeat.CUE_END):
		_apply(beat)
	presenter.end_event()
	presenter.finish_transitions()
	if text_box.active:
		text_box.dismiss()
	text_box.set_layout(previous_layout)
	presenter.set_backdrop_picture(null)
	playing = false
	skipping = false
	finished.emit()


## 跳过：完成转场、收起当前页，其余拍只应用画面不再等待。
func request_skip() -> void:
	if not playing or skipping:
		return
	skipping = true
	presenter.finish_transitions()
	if text_box.active:
		text_box.dismiss()


func _backdrop_picture(description: StoryPresentation) -> Texture2D:
	if store == null or _art == null or description.backdrop == StoryPresentation.BACKDROP_BLACK:
		return null
	var key: StringName = store.backdrop_for(description.event_key)
	if key.is_empty():
		key = fallback_backdrop.call(description.event_key)
	if key.is_empty():
		return null
	return _art.resolve(key, &"shared") as Texture2D


func _apply(beat: StoryBeat) -> void:
	applied_beats.append(beat.index)
	if beat.hide_illustration:
		presenter.hide_illustration(beat.seconds)
	if not beat.illustration.is_empty():
		presenter.show_illustration(beat.illustration, beat.transition, beat.seconds)
	if beat.hide_stage:
		presenter.hide_stage(beat.seconds)
	if not beat.stage.is_empty():
		presenter.show_stage(beat.stage, beat.seconds)
	if not beat.actors.is_empty():
		presenter.place_actors(beat.actors)
	if not beat.camera.is_empty():
		presenter.apply_camera(beat.camera)
	if skipping:
		presenter.finish_transitions()


## RC-128：重看不跑剧情 VM，按描述里生成好的说话人（头像号与窗口槽）重放原版的 CC 与 C0，
## 演出层据此只站当前说话人、配名牌（方案 B）。旁白或说话人不明时切到窗口 0，不站人、不显示名牌。
func _speaker(beat: StoryBeat) -> void:
	if beat.speaker_face < 0:
		presenter.open_window(0, [0] as Array[int])
		return
	var window: int = beat.speaker_window
	presenter.open_window(window, [window] as Array[int])
	presenter.show_portrait(window, beat.speaker_face)


func _inserts_after(event_key: String, text_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Dictionary in StoryModernInserts.rows:
		var event_id: String = row["event"]
		if row["after_text"] == text_id and StoryPresentation.event_key_of(event_id) == event_key:
			result.append(row)
	return result


## 插句：与正常剧情相同的窗口与头像，只多等一次确认；跳过中不显示。
func _insert(row: Dictionary) -> void:
	var text_key: StringName = row["text"]
	var key: String = String(text_key)
	shown.append(key)
	if skipping:
		return
	var window: int = row["window"]
	presenter.open_window(window, [window] as Array[int])
	var face: int = row["face"]
	if face >= 0:
		presenter.show_portrait(window, face)
	presenter.apply_cue(_cue(_insert_event(row), window, face, key))
	text_box.append(_format(TextRef.of(StringName(key))))
	presenter.set_waiting(true)
	await text_box.wait_confirm()
	presenter.set_waiting(false)


func _format(ref: TextRef) -> FormattedText:
	if text_service == null:
		var fallback: FormattedText = FormattedText.new()
		fallback.text = String(ref.id)
		return fallback
	return text_service.format(ref)


func _advance() -> void:
	if text_box.active:
		text_box.advance()


static func _insert_event(row: Dictionary) -> String:
	var event_id: String = row["event"]
	return StoryPresentation.event_key_of(event_id)


func _cue(event_key: String, window: int, face: int, text_id: String) -> StageCue:
	var cue: Variant = cue_for.call(event_key, window, face, text_id)
	return cue if cue is StageCue else null
