# 现代片头「一张未完成的世界地图」（用户 11-30 定稿 v10b，local/opening-v2/故事框架方案.md；12-09 定为首个正式版必须项）。
# 启动读完数据、进标题菜单之前满屏放一次（首次启动也一样）；鼠标、键盘、手柄任一键按下即跳过（滚轮不算）。
# 人物名字幕与片尾标志已烧进画面（简体）；片长 65.2 秒。
# 声音分两轨，各跟设置里的音量：视频自带环境声与音效（走 Sfx 总线）；配乐是同时起播的独立分轨（走 Music 总线），
# 就是标题曲 track_17 的 0–60.36 秒加淡出尾音（由成片混音脚本按同一增益包络拆出，两轨相加即成片音轨）。
# 放完或跳过后由 MusicPlayer.resume_after_opening 让标题曲从停下的地方接着放。
# 文件缺失、解码失败或画面卡住不动时直接进标题，不卡死。
class_name OpeningVideo
extends CanvasLayer

## 放完或跳过时发出；position 为停下时配乐对应的标题曲秒数，放到配乐尾音或结尾时为 -1（标题曲从循环点接上），
## 没放起来（文件缺失、解码失败、卡住）为 0（标题曲从头放）。
signal finished(position: float)

const PATH: String = "res://content/art/shared/title/opening.ogv"
const MUSIC_PATH: String = "res://content/art/shared/title/opening_music.ogg"
## 开源版片头配乐分轨由本地构建脚本从 D2.MML 合成 track_17 时切出到 data/ 下。
const DATA_MUSIC_RELATIVE: String = "music/remaster/opening_music.ogg"
## 片头配乐取自标题曲这一文件的开头（music/index.json 的 remaster.file）。
const MUSIC_FILE: String = "music/remaster/track_17.ogg"
## 配乐分轨在这一秒之后换成拉长的尾音；此后跳过，标题曲从循环点接上。
const MUSIC_END: float = 60.36
## 配乐分轨与画面差超过这么多秒就把配乐对到画面位置（画面卡顿时视频时钟会落后于真实时间，
## 独立的配乐不跟着慢；12-09 实测窗口改尺寸时 10 秒差出约 0.18 秒，渲染很慢时差得更多）。
const MUSIC_SYNC: float = 0.15
## 没被挡住时画面这么久不前进，当作播放失败，直接进标题。
const STALL_SECONDS: float = 3.0
## 在界面（10）之上，盖住启动时的标题画面；在模态层（20）之下，关窗问句要看得见（RC-384）。
const LAYER: int = 19
const ASPECT: float = 16.0 / 9.0

var player: VideoStreamPlayer
var music_player: AudioStreamPlayer
## 返回真时片头停住、不认跳过键（关窗问句开着），由宿主注入。
var hold: Callable
var _done: bool = false
var _started: bool = false
var _last_position: float = -1.0
var _stalled: float = 0.0


## 无头运行（测试、冒烟）不放；视频文件不在时也跳过，直接进标题。
static func available(path: String = PATH) -> bool:
	return DisplayServer.get_name() != "headless" and PackFiles.exists(path)


func _ready() -> void:
	layer = LAYER
	var back: ColorRect = ColorRect.new()
	back.color = Color.BLACK
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	# 窗口不是 16:9 时按比例缩放、上下或左右留黑边。
	var frame: AspectRatioContainer = AspectRatioContainer.new()
	frame.ratio = ASPECT
	frame.stretch_mode = AspectRatioContainer.STRETCH_FIT
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	player = VideoStreamPlayer.new()
	player.expand = true
	player.bus = &"Sfx"
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player.finished.connect(_finish.bind(-1.0))
	frame.add_child(player)
	music_player = AudioStreamPlayer.new()
	music_player.bus = &"Music"
	add_child(music_player)


## 开始播放并等到放完、被跳过或放不起来，返回停下的位置（同 finished）。
func play(
	path: String = PATH, music_path: String = MUSIC_PATH, data_root: String = "res://data"
) -> float:
	LoadTrace.stage("boot.opening_begin")  # RC-480/482：片头前后各一行，启动耗时与片头分得开
	if not PackFiles.exists(path):
		_finish.call_deferred(0.0)
	else:
		var stream: VideoStreamTheora = VideoStreamTheora.new()
		stream.file = path
		player.stream = stream
		music_player.stream = _load_music_stream(music_path, data_root)
		player.play()
		if music_player.stream != null:
			music_player.play()
		_started = true
	var position: float = await finished
	LoadTrace.stage("boot.opening_end position=%.1f" % position)
	return position


static func _load_music_stream(music_path: String, data_root: String) -> AudioStream:
	if not music_path.is_empty():
		if ResourceLoader.exists(music_path):
			return load(music_path) as AudioStream
		if PackFiles.exists(music_path):
			var direct: PackedByteArray = PackFiles.read_bytes(music_path)
			if not direct.is_empty():
				return AudioStreamOggVorbis.load_from_buffer(direct)
	if not data_root.is_empty():
		var built_path: String = data_root.path_join(DATA_MUSIC_RELATIVE)
		if PackFiles.exists(built_path):
			var raw: PackedByteArray = PackFiles.read_bytes(built_path)
			if not raw.is_empty():
				return AudioStreamOggVorbis.load_from_buffer(raw)
	return null


func _process(delta: float) -> void:
	var held: bool = _held()
	player.paused = held
	music_player.stream_paused = held
	watch(delta, held)
	if not held:
		sync_music()


## 配乐以画面为准：差超过 MUSIC_SYNC 就跳到画面位置；配乐提前放完而画面没完时从画面位置补放。
## 返回这一帧有没有对过（测试用）。
func sync_music() -> bool:
	if _done or not _started or music_player.stream == null:
		return false
	var video: float = player.stream_position
	if video >= music_player.stream.get_length() - MUSIC_SYNC:
		return false
	if not music_player.playing:
		music_player.play(video)
		return true
	var music: float = music_player.get_playback_position() + AudioServer.get_time_since_last_mix()
	if absf(music - video) <= MUSIC_SYNC:
		return false
	music_player.seek(video)
	return true


## 播放失败兜底：起播后画面没在放、或没被挡住时位置 STALL_SECONDS 秒不前进，直接结束（标题曲从头放）。
func watch(delta: float, held: bool) -> void:
	if _done or not _started:
		return
	if held:
		_stalled = 0.0
		return
	if not player.is_playing():
		_finish(0.0)
		return
	var position: float = player.stream_position
	if position > _last_position + 0.001:
		_last_position = position
		_stalled = 0.0
		return
	_stalled += delta
	if _stalled >= STALL_SECONDS:
		_finish(0.0)


func _held() -> bool:
	if not hold.is_valid():
		return false
	var held: bool = hold.call()
	return held


func _input(event: InputEvent) -> void:
	if _done or _held() or not skip_event(event):
		return
	get_viewport().set_input_as_handled()
	_finish(resume_point(player.stream_position))


## 跳过时标题曲的接续点：配乐还在标题曲本体里就从同一秒接上，已进尾音就从循环点接上。
static func resume_point(position: float) -> float:
	return position if position < MUSIC_END else -1.0


## 跳过键：任意键盘键、手柄键、鼠标键或触屏按下（不含按住重复、松开与滚轮）。
static func skip_event(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null:
		return (
			click.button_index
			not in [
				MOUSE_BUTTON_WHEEL_UP,
				MOUSE_BUTTON_WHEEL_DOWN,
				MOUSE_BUTTON_WHEEL_LEFT,
				MOUSE_BUTTON_WHEEL_RIGHT,
			]
		)
	return (
		event is InputEventKey or event is InputEventJoypadButton or event is InputEventScreenTouch
	)


func _finish(position: float) -> void:
	if _done:
		return
	_done = true
	if player != null:
		player.stop()
	if music_player != null:
		music_player.stop()
	finished.emit(position)
	queue_free()
