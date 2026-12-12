# K15 表现层 · 剧情导演组件（#204，DEC-STORY-MODERN）。
# 监听 core 事件 story.event_started / window / portrait / illustration / continue_wait /
# event_finished，并承接 UiPort 的文字追加（C8）与继续等待（C7），分发给当前演出实现。
# 找到 A 级描述（content/story/presentation/）就按描述逐拍播放；C 级清单（content/story/tier_c.json，
# STORY-22）里的事件用标准对话框版式（不压暗、不推镜）；其余退回 B 级叠加演出。
# 演出不改规则结果、不消耗随机：跳过只让 C7 等待立即返回（C7 不抽随机，见 CONTRACT 18），
# 选择、确认等提问照常交给玩家。
class_name StoryDirector
extends Node

## A 级描述请求的配乐提示；组合根接 MusicPlayer.play_cue（RC-313）。
signal music_cue(cue: StringName)
## 发过配乐提示的剧情事件结束；组合根接 MusicPlayer.end_cue，接回原版当前曲。
signal music_cue_ended

var presenter: StoryPresenterBase
var text_box: GameTextBox
## 回想画廊解锁记录（#220）；A 级描述播放完一次（跳过也算）后记下事件键。可为空（测试）。
var gallery: StoryGalleryStore
## RC-301：取某个剧情入口实玩垫的底图美术键（组合根接 FacilityStoryBackdrop.key_for），解锁时一并记下。
var backdrop_key: Callable
var directory: String = StoryPresentation.DIRECTORY
## C 级事件键清单（tools/story/build_tier_c.py 按分级清单生成）；测试可换路径。
var tier_c_path: String = "res://content/story/tier_c.json"
## 是否在剧情事件中（event_started 到 event_finished 之间）。
var active: bool = false
var tier: StringName = StoryPresenterBase.TIER_B
var entry: String = ""
var description: StoryPresentation
var skipping: bool = false
## 演出时间线：事件、拍、文字与等待的先后，供测试核对“逐拍与文本节点同步”。
var timeline: Array[String] = []
## 已应用的拍序号（跳过与不跳过应相同）。
var applied_beats: Array[int] = []
## RC-129：取当前会话（main 注入）。解锁时给这次没经过的文本拍按当前主角补 $n／$s 参数；
## 重看按描述逐拍播放（不按分支），不补的拍名字会是空的。
var session_of: Callable
## RC-381：剧情里正在进行的海战、单挑层数；大于 0 时演出层让出画面。
var _fights: int = 0
var _page_open: bool = false
var _page_text: String = ""
var _window: int = -1
var _previous_layout: StringName = &"classic"
var _restore_layout: bool = false
var _cache: Dictionary = {}
## C 级事件键 → true；第一次用时读入。
var _tier_c: Dictionary = {}
## 本次事件发过配乐提示。
var _cue_sent: bool = false
var _tier_c_loaded: bool = false
## 本次 A 级事件中描述文本拍的参数：文本 ID → TextRef.args，解锁时一并记下供重看。
var _beat_args: Dictionary = {}

## C4：核心为下一句台词发来的解析结果（story.cue），在这句印出时交给演出层。
var _cue: StageCue


func setup(view: StoryPresenterBase, box: GameTextBox, art: ArtResolver) -> void:
	presenter = view
	text_box = box
	if presenter.get_parent() == null:
		add_child(presenter)
	presenter.configure(art, box)
	presenter.advance_requested.connect(_advance)
	presenter.skip_requested.connect(request_skip)


func set_skip_label(text: String) -> void:
	if presenter != null:
		presenter.set_skip_label(text)


func on_event(event: GameEvent) -> void:
	match event.type:
		&"story.event_started":
			_begin(str(event.data.get("entry", "")))
		&"story.event_finished":
			_finish()
		&"story.window":
			if active:
				_window_changed(event.data)
		&"story.cue":
			var cue: Variant = event.data.get("cue")
			_cue = cue if cue is StageCue else null
		&"story.portrait":
			if active:
				var slot: int = event.data["slot"]
				var member: int = event.data["member"]
				presenter.show_portrait(slot, member)
				_after_presenter_change()
		&"combat.started", &"combat.duel_started":
			_fight_changed(1)
		&"combat.ended", &"combat.duel_ended":
			_fight_changed(-1)
		&"story.illustration":
			if active:
				presenter.show_illustration(_illustration_id(event.data), &"zoom", 0.6)
				_after_presenter_change()


## A 级描述可把某个文本节点改写为新文本键（参数沿用原句）；原版文本不动。
func display_ref(ref: TextRef) -> TextRef:
	if description == null or not active:
		return ref
	for beat: StoryBeat in description.beats_at(StoryBeat.CUE_TEXT, String(ref.id)):
		if not beat.text_key.is_empty():
			var replaced: TextRef = TextRef.of(beat.text_key, ref.args)
			replaced.line = ref.line
			return replaced
	return ref


## C8：先应用绑定在该文本节点上的拍，再把文字追加到当前页（不等待确认）。
func append_text(ref: TextRef, text: FormattedText) -> void:
	if active and description != null:
		var beats: Array[StoryBeat] = description.beats_at(StoryBeat.CUE_TEXT, String(ref.id))
		if not beats.is_empty():
			_beat_args[String(ref.id)] = ref.args.duplicate()
		for beat: StoryBeat in beats:
			_apply(beat)
	if active:
		presenter.apply_cue(_cue)
		_cue = null
		timeline.append("text:" + String(ref.id))
	if active and skipping:
		return
	text_box.append(text)
	_page_open = true
	_page_text += text.text


## C7：等待当前页被确认；跳过中立即返回。
func wait_continue() -> void:
	if active:
		timeline.append("wait")
	if active and skipping:
		if text_box.active:
			text_box.dismiss()
		_page_open = false
		_page_text = ""
		return
	presenter.set_waiting(true)
	await text_box.wait_confirm()
	presenter.set_waiting(false)
	_page_open = false
	_page_text = ""
	if not active:
		_restore()


## 其他提问开始时收起未经 C7 确认的追加页。
func close_page() -> void:
	if _page_open:
		_page_open = false
		_page_text = ""
		text_box.dismiss()
	if not active:
		_restore()


## 当前未确认的追加页和这句话相同（忽略换行和空格）。
func page_says(text: String) -> bool:
	return _page_open and _squeezed(_page_text) == _squeezed(text)


static func _squeezed(text: String) -> String:
	return text.replace("\n", "").replace(" ", "").replace("　", "")


## 缺口 #3：剧情演出之外，菜单开始时未确认的追加页留在上方只读显示（作答后由交互层收起）。
## 留下了返回真；演出中仍按 close_page 收起。
func linger_page() -> bool:
	if active or not _page_open or not text_box.active:
		close_page()
		return false
	_page_open = false
	_page_text = ""
	_restore()
	text_box.linger()
	return true


## A 级跳过：完成转场，此后 C7 不再等待。选择与确认仍由玩家回答。
func request_skip() -> void:
	if not active or description == null or not description.skippable or skipping or _fights > 0:
		return
	skipping = true
	timeline.append("skip")
	presenter.finish_transitions()
	if text_box.active:
		text_box.dismiss()


func _begin(entry_id: String) -> void:
	if active:
		_finish()
	active = true
	_fights = 0
	entry = entry_id
	skipping = false
	_window = -1
	timeline = ["event:" + entry_id]
	applied_beats.clear()
	_beat_args.clear()
	description = _description_for(StoryPresentation.event_key_of(entry_id))
	tier = tier_of(StoryPresentation.event_key_of(entry_id), description != null)
	if not _restore_layout:
		_previous_layout = text_box.layout
	_restore_layout = true
	presenter.set_backdrop(
		description.backdrop if description != null else StoryPresentation.BACKDROP_STAGE
	)
	presenter.begin_event(entry_id, tier, description != null and description.skippable)
	if description != null:
		for beat: StoryBeat in description.beats_at(StoryBeat.CUE_START):
			_apply(beat)


func _finish() -> void:
	if not active:
		return
	if description != null:
		for beat: StoryBeat in description.beats_at(StoryBeat.CUE_END):
			_apply(beat)
		# #220：按描述播放完一次（跳过也算）即解锁回想；只写本地偏好，不写存档。
		if gallery != null:
			_fill_missing_args()
			var backdrop: StringName = &""
			if backdrop_key.is_valid():
				backdrop = backdrop_key.call(entry)
			gallery.unlock(description.event_key, _beat_args, backdrop)
	timeline.append("end")
	active = false
	_fights = 0
	presenter.set_waiting(false)
	presenter.end_event()
	if skipping:
		presenter.finish_transitions()
	skipping = false
	description = null
	if _cue_sent:
		_cue_sent = false
		music_cue_ended.emit()
	# 事件末尾的 C8 若没有 C7 收尾，文字页保留到下一次提问（与 #203 语义一致），之后再还原版式。
	if not _page_open:
		_restore()


## RC-129：描述里有、这次分支没经过的文本拍，参数只由主角姓名组成时按当前主角补上（实际经过的拍不动）。
func _fill_missing_args() -> void:
	if not session_of.is_valid() or description == null:
		return
	for beat: StoryBeat in description.beats:
		if beat.cue != StoryBeat.CUE_TEXT or beat.text_id.is_empty():
			continue
		if _beat_args.has(beat.text_id):
			continue
		var filled: Array = _hero_args(beat.text_id)
		if not filled.is_empty():
			_beat_args[beat.text_id] = filled


func _hero_args(text_id: String) -> Array:
	var current: Variant = session_of.call()
	if not current is GameSession:
		return []
	var session: GameSession = current
	if session.ctx == null or session.ctx.services.story == null:
		return []
	var entries: Dictionary = session.ctx.services.story.runner.text_entries
	var entry: Dictionary = entries.get(text_id, {})
	return StoryNativeFlow.hero_args(session.ctx.state, entry)


## 剧情中途开打：演出层让出画面（接舷单挑叠在海战里，全部打完才放回）。剧情之外的战斗不管。
func _fight_changed(delta: int) -> void:
	if not active:
		return
	_fights = maxi(0, _fights + delta)
	presenter.set_yielded(_fights > 0)


func _restore() -> void:
	if _restore_layout:
		_restore_layout = false
		text_box.set_layout(_previous_layout)


## C0/C5/C3/C4（#213 裁定 4）：窗口变化时如何收起尚未经 C7 确认的追加页。
## - 切换到另一窗口：原版旧窗口的文字留在原处，现代版把它封存为该站位旁的字幕，新窗口另起一页；
## - 弹出当前文字所在窗口或全部关闭：原版恢复底图或清文字区，现代版直接收起该页。
func _window_changed(data: Dictionary) -> void:
	var op: String = str(data.get("op", ""))
	var slot: int = data.get("slot", -1)
	var stack: Array[int] = []
	var raw_stack: Array = data.get("stack", [])
	for value: Variant in raw_stack:
		if value is int:
			var number: int = value
			stack.append(number)
	match op:
		"open", "select":
			if _page_open and slot != _window and _window >= 0:
				presenter.seal_page(_window, _page_text)
				_drop_page()
			if op == "open":
				presenter.open_window(slot, stack)
			else:
				presenter.select_window(slot, stack)
			_window = slot
		"pop":
			var current: int = data.get("current", -1)
			if _page_open and slot == _window:
				_drop_page()
			presenter.pop_window(slot, current, stack)
			_window = current
		"close_all":
			if _page_open:
				_drop_page()
			presenter.close_windows()
			_window = -1
	_after_presenter_change()


func _drop_page() -> void:
	_page_open = false
	_page_text = ""
	text_box.dismiss()


func _apply(beat: StoryBeat) -> void:
	applied_beats.append(beat.index)
	timeline.append("beat:%d" % beat.index)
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
	if not beat.music.is_empty():
		_cue_sent = true
		music_cue.emit(beat.music)
	_after_presenter_change()


func _after_presenter_change() -> void:
	if skipping:
		presenter.finish_transitions()


func _advance() -> void:
	if text_box.active:
		text_box.advance()


## 演出级别：有 A 级描述为 A，在 C 级清单里为 C，其余为 B。
func tier_of(key: String, described: bool) -> StringName:
	if described:
		return StoryPresenterBase.TIER_A
	if not _tier_c_loaded:
		_tier_c_loaded = true
		_tier_c = _load_tier_c(tier_c_path)
	return StoryPresenterBase.TIER_C if _tier_c.has(key) else StoryPresenterBase.TIER_B


static func _load_tier_c(path: String) -> Dictionary:
	var result: Dictionary = {}
	PackFiles.mount_catalog(StoryPresentation.PACK_ROOT)
	if not PackFiles.exists(path):
		Diagnostics.warn(&"story.tier_c_missing", {"path": path})
		return result
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var document: Dictionary = parsed if parsed is Dictionary else {}
	var events: Variant = document.get("events", [])
	if events is Array:
		var rows: Array = events
		for key: Variant in rows:
			if key is String:
				result[key] = true
	return result


func _description_for(key: String) -> StoryPresentation:
	if key.is_empty():
		return null
	if not _cache.has(key):
		_cache[key] = StoryPresentation.load_for(key, directory)
	return _cache[key]


## CB 插图 → 现代插图的美术 ID：EVENTn 成员 m 对应 story:evn_m（docs/art/story.md 第 3 节）。
static func _illustration_id(data: Dictionary) -> StringName:
	var file: String = str(data.get("file", ""))
	var member: int = data.get("member", 0)
	return StringName("story:%s_%d" % [file.replace("event", "ev"), member])
