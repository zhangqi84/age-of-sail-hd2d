# DEC-SFX：中文原版AL0效果声道，独立于现代界面音效。
class_name OriginalSfxPlayer
extends Node

const SAMPLE_RATE: float = 48000.0
var data_root: String = "res://data"
var stream_player: AudioStreamPlayer
var current_id: int = -1
var enabled: bool = true
## 表现层接管效果音事件的入口（HD 海战：炮声对到火光、命中声对到落点）。返回 true 表示已接管，接管方保证
## 按到达顺序全部交回 apply_event，只推迟、不重排、不丢；忠实 2D 视图不接管，沿用规则层发出的时机。
var deferrer: Callable
var _bus: EventBus
var _tracks: Dictionary[int, Dictionary] = {}
var _hashes: Dictionary[String, String] = {}
var _streams: Dictionary[String, AudioStreamOggVorbis] = {}
var _track: Dictionary = {}
var _warned: bool = false
var _paused: bool = false
var _storm_requested: bool = false
var _loop_start: float = 0.0
var _loop_end: float = 0.0


func _ready() -> void:
	MusicPlayer.ensure_buses()
	stream_player = AudioStreamPlayer.new()
	stream_player.bus = &"Sfx"
	add_child(stream_player)
	stream_player.finished.connect(_finished)
	load_index()


func bind_events(events: EventBus) -> void:
	if _bus != null and _bus.emitted.is_connected(on_event):
		_bus.emitted.disconnect(on_event)
	_bus = events
	if _bus != null:
		_bus.emitted.connect(on_event)


func on_event(event: GameEvent) -> void:
	var sound: bool = event.type == &"audio.sfx" or event.type == &"audio.sfx_clear"
	if sound and deferrer.is_valid():
		var taken: bool = deferrer.call(event)
		if taken:
			return
	apply_event(event)


func apply_event(event: GameEvent) -> void:
	match event.type:
		&"audio.sfx":
			var identifier: int = event.data.get("id", -1)
			play_effect(identifier)
		&"audio.sfx_clear":
			stop()


func set_enabled(value: bool) -> void:
	if enabled == value:
		return
	enabled = value
	if not enabled:
		# 本机偏好只关闭输出，仍有效的持续声请求保留；不保留单次效果音。
		_stop_output()
	elif _storm_requested:
		play_effect(4)


func play_effect(identifier: int) -> void:
	# 中文FMDRV 0398：新载入总是先静音，即使新资源无法读取也不能留下旧声。
	stop()
	_storm_requested = identifier == 4
	if not enabled or stream_player == null:
		return
	var row: Dictionary = _tracks.get(identifier, {})
	var relative: String = str(row.get("file", ""))
	var stream: AudioStreamOggVorbis = _streams.get(relative)
	if stream == null:
		var bytes: PackedByteArray = read_verified(relative)
		if not bytes.is_empty():
			stream = AudioStreamOggVorbis.load_from_buffer(bytes)
		if stream != null:
			_streams[relative] = stream
	if stream == null:
		_warn_missing()
		return
	if identifier == 4 and not _configure_loop(row, stream.get_length()):
		_warn_missing()
		return
	_track = row
	current_id = identifier
	# 循环由帧区间换算；不能从OGG文件头起点重播暴风雨起音。
	stream.loop = false
	stream_player.stream = stream
	stream_player.play()
	stream_player.stream_paused = _paused


func stop() -> void:
	# 业务clear、退出和重载资源取消持续声；偏好关闭只调用_stop_output。
	_storm_requested = false
	_stop_output()


func _stop_output() -> void:
	if stream_player != null:
		stream_player.stop()
	current_id = -1
	_track = {}
	_loop_start = 0.0
	_loop_end = 0.0


func set_paused(value: bool) -> void:
	_paused = value
	if stream_player != null:
		stream_player.stream_paused = value


func _process(_delta: float) -> void:
	if stream_player == null or not stream_player.playing or stream_player.stream_paused:
		return
	var position: float = stream_player.get_playback_position()
	var target: float = loop_position(position)
	if target != position:
		stream_player.seek(target)


func loop_position(position: float) -> float:
	if current_id != 4:
		return position
	return MusicPlayer.loop_position(position, _loop_start, _loop_end)


## 循环元数据必须是样本范围内的整数；损坏内容保持静默并沿用一次性诊断。
func _configure_loop(row: Dictionary, duration: float) -> bool:
	var bounds: Array[float] = []
	for field: String in ["loop_start_frame", "loop_end_frame"]:
		var value: Variant = row.get(field)
		if not (value is int or value is float):
			return false
		var frame: float = value
		if not is_finite(frame) or frame < 0.0 or frame != floorf(frame):
			return false
		bounds.append(frame / SAMPLE_RATE)
	if bounds[1] <= bounds[0] or bounds[1] > duration:
		return false
	_loop_start = bounds[0]
	_loop_end = bounds[1]
	return true


func _finished() -> void:
	if current_id == 4:
		if _loop_end > _loop_start:
			# 低帧率跨过文件结尾时仍保持持续声，下一帧恢复区间循环。
			stream_player.play(_loop_start)
			stream_player.stream_paused = _paused
			return
	current_id = -1
	_track = {}


func load_index() -> void:
	stop()
	_tracks.clear()
	_hashes.clear()
	_streams.clear()
	var manifest_path: String = data_root.path_join("manifest.json")
	var manifest: Variant = (
		JSON.parse_string(PackFiles.read_text(manifest_path))
		if PackFiles.exists(manifest_path)
		else null
	)
	if manifest is Dictionary:
		var document: Dictionary = manifest
		for row: Dictionary in document.get("files", []):
			_hashes[str(row.get("path", ""))] = str(row.get("sha256", ""))
	var bytes: PackedByteArray = read_verified("sfx/index.json")
	var parsed: Variant = (
		JSON.parse_string(bytes.get_string_from_utf8()) if not bytes.is_empty() else null
	)
	if not parsed is Dictionary:
		_warn_missing()
		return
	var index: Dictionary = parsed
	for row: Dictionary in index.get("tracks", []):
		var identifier: int = row.get("id", -1)
		_tracks[identifier] = row


func read_verified(relative: String) -> PackedByteArray:
	if (
		relative.is_empty()
		or relative.is_absolute_path()
		or ".." in relative.split("/")
		or "\\" in relative
	):
		return PackedByteArray()
	var expected: String = _hashes.get(relative, "")
	var path: String = data_root.path_join(relative)
	if expected.is_empty() or not PackFiles.exists(path):
		return PackedByteArray()
	var bytes: PackedByteArray = PackFiles.read_bytes(path)
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return bytes if hashing.finish().hex_encode() == expected else PackedByteArray()


func _warn_missing() -> void:
	if not _warned:
		_warned = true
		Diagnostics.warn(&"audio.sfx_assets_missing")
