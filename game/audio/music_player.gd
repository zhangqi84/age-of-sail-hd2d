# REQ-M13-AUDIO：原AL14/5是fade计数；现代毫秒换算见M5-B决策。
class_name MusicPlayer
extends Node

const FADE_NORMAL_SECONDS: float = 0.30
const FADE_OPTION_SECONDS: float = 0.12
const SAMPLE_RATE: float = 48000.0
## RC-313：交响版索引。前 22 行按 D2 行号对应原版请求，之后的行是按稳定 ID 查的专门配乐。
const REMASTER_INDEX: String = "music/remaster/index.json"
const CUE_PREFIX: String = "story."
const CUE_ID_PREFIX: String = "STORY:"
## 原创配乐（用户 2026-11-22 定：与原曲一起轮换）：候选表与索引里的稳定 ID 前缀。
const POOL_INDEX: String = "music/remaster/pool.json"
const ORIGINAL_ID_PREFIX: String = "ORIG:"

var protocol: MusicRequestState = MusicRequestState.new()
var data_root: String = "res://data"
var stream_player: AudioStreamPlayer
## 临时选曲直接驱动后端时的请求号；-1表示后端没有在播临时曲。不写入协议current/dirty。
var fallback_request: int = -1
## 剧情配乐正在播放时为 true：不写协议 current/dirty，剧情结束后恢复原版当前曲。
var cue_active: bool = false
## 港口 ID → 交易区 ID；bind_events 传入会话时接到当前存档（表现层不直接持有游戏状态）。
var region_probe: Callable
## 选曲只用表现层自己的随机数，不碰规则 RNG（取用顺序是研究合同）。
var choice_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _requests: Dictionary = {}
var _tracks: Array = []
var _hashes: Dictionary = {}
# G8：已校验的stream按相对路径缓存，同曲切换不重复读文件与计算SHA。
var _streams: Dictionary = {}
var _warned: Dictionary = {}
var _track: Dictionary = {}
var _repeat: bool = true
var _fade: Tween
var _bus: EventBus
var _queued: Dictionary = {}
var _fallback_phase: StringName
var _fallback_verified: bool = false
var _verified_serial: int = 0
var _verified_frame: int = -1
## 片头视频已经放过标题曲的开头（OpeningVideo）：下一次播放同一文件时从这里接着放，只用一次。
var _resume_file: String = ""
var _resume_position: float = 0.0
## 交响版索引中按稳定 ID 查的行（id → 行，file 已补成相对 data 根的路径）。
var _cue_rows: Dictionary = {}
## 交响版索引中的原创配乐行（ORIG:* → 行，file 已补成相对 data 根的路径）。
var _original_rows: Dictionary = {}
## 候选表：场景键（request:/region:/port:）→ ORIG:* 稳定 ID 列表。
var _pool: Dictionary = {}
## 最近一次港口选曲请求：请求号与港口；只有同号请求才按港口、交易区查候选。
var _port_request: int = -1
var _port_id: int = -1
## 本场景已挑中的曲（场景身份 → 行）：剧情配乐结束、开关重开等重放同一请求时不换曲；换阶段清空。
var _picked: Dictionary = {}
## 每组候选（候选表键）刚放过的曲（相对路径）：同组重挑时排除它，航海、港口各记各的。
var _last_pick: Dictionary = {}


func _ready() -> void:
	ensure_buses()
	stream_player = AudioStreamPlayer.new()
	stream_player.bus = &"Music"
	add_child(stream_player)
	stream_player.finished.connect(protocol.mark_finished)
	choice_rng.randomize()
	load_index()


## session：原创配乐按交易区挑曲时查当前存档的港口（可不传，只按请求号挑）。
func bind_events(events: EventBus, session: GameSession = null) -> void:
	if session != null:
		region_probe = port_region.bind(session)
	if _bus != null and _bus.emitted.is_connected(on_event):
		_bus.emitted.disconnect(on_event)
	_bus = events
	if _bus != null:
		_bus.emitted.connect(on_event)


func on_event(event: GameEvent) -> void:
	match event.type:
		&"audio.music":
			# 已核业务请求始终优先；不靠曲号推断场景身份。
			_verified_serial += 1
			_verified_frame = Engine.get_process_frames()
			_fallback_verified = true
			_note_port(event.data)
			var commands: Array[Dictionary] = protocol.request(
				_number(event.data.get("track", 255)),
				_boolean(event.data.get("restart_off", false))
			)
			if cue_active:
				# 剧情中原版脚本自己发了请求：原版优先，剧情配乐让位，结束时不再恢复。
				cue_active = false
				if commands.is_empty() or str(commands[0]["kind"]) != "fade":
					commands.push_front({"kind": "fade", "count": 20})
			if fallback_request >= 0:
				# 原版请求接手临时曲：先渐停临时曲；协议若发出播放则淡出后接续。
				fallback_request = -1
				commands.push_front({"kind": "fade", "count": 20})
			execute(commands)
		&"audio.option_changed":
			var enabled: bool = _boolean(event.data.get("music", false))
			var commands: Array[Dictionary] = protocol.set_enabled(enabled)
			if not enabled and (fallback_request >= 0 or cue_active):
				# 关闭开关同样停掉临时曲与剧情配乐；协议不可切换（current=255）时也要停。
				fallback_request = -1
				cue_active = false
				commands.push_front({"kind": "fade", "count": 5})
			execute(commands)
		&"audio.stop":
			# 中文1C7CE原E912渐停；不改current/dirty或持久bit04。
			_verified_serial += 1
			_verified_frame = Engine.get_process_frames()
			_fallback_verified = true
			fallback_request = -1
			cue_active = false
			protocol.mark_finished()
			execute([{"kind": "fade", "count": _number(event.data.get("fade_count", 20))}])
		&"combat.ended", &"combat.duel_ended":
			_reset_fallback_context()
			# G3：战后没有原版请求接手时海上保持静默；之后同帧的原版请求仍可覆盖渐停。
			if fallback_request >= 0:
				fallback_request = -1
				execute([{"kind": "fade", "count": 20}])
		&"app.phase_changed":
			# 换阶段即换场景：之后同一请求重新挑曲。
			_picked.clear()
			var phase: int = event.data.get("phase", -1)
			# main先接事件：SEA已刚发起pending fallback，不能在此取消它。
			if phase != GameFlow.Phase.SEA:
				_reset_fallback_context()


func on_loaded(enabled: bool) -> void:
	execute(protocol.on_loaded(enabled))


func execute(commands: Array[Dictionary]) -> void:
	var next: Dictionary = {}
	var fade_count: int = 0
	for command: Dictionary in commands:
		match str(command["kind"]):
			"fade":
				fade_count = _number(command["count"])
			"play":
				next = command
			"restart_off":
				_repeat = false
				if stream_player != null and stream_player.stream is AudioStreamOggVorbis:
					(stream_player.stream as AudioStreamOggVorbis).loop = false
				if not _queued.is_empty():
					_queued["restart"] = false
	if stream_player == null:
		return
	if fade_count == 0 and next.is_empty():
		return
	if _fade != null:
		_fade.kill()
		_fade = null
	_queued = next
	if fade_count > 0 and stream_player.playing:
		_fade = create_tween()
		_fade.tween_property(
			stream_player,
			"volume_db",
			-60.0,
			FADE_OPTION_SECONDS if fade_count == 5 else FADE_NORMAL_SECONDS
		)
		_fade.tween_callback(_after_fade.bind(next))
	elif not next.is_empty():
		_play_command(next)
	elif fade_count > 0:
		stream_player.stop()


func _after_fade(next: Dictionary) -> void:
	_fade = null
	stream_player.stop()
	if not next.is_empty():
		_play_command(next)
	_queued = {}


func _play_command(command: Dictionary) -> void:
	if command.has("cue_row"):
		var row: Dictionary = command["cue_row"]
		_play_track(row, true)
	else:
		play_request(_number(command["request"]), _boolean(command["restart"]))


func play_request(identifier: int, repeat_track: bool) -> void:
	var row: Dictionary = _requests.get(identifier, {})
	if row.get("no_op", false):
		return
	var resource_row: int = _number(row.get("resource_row", -1))
	if resource_row < 0 or resource_row >= _tracks.size():
		stream_player.stop()
		_warn(&"audio.assets_missing")
		return
	# DEC-MUSIC-REMASTER：原FM仅留作离线研究；缺交响版时停止旧输出。
	var indexed_track: Dictionary = _tracks[resource_row]
	var track: Dictionary = indexed_track.get("remaster", {})
	_play_track(pick_track(identifier, track), repeat_track)


func _play_track(track: Dictionary, repeat_track: bool) -> void:
	var stream: AudioStreamOggVorbis = _cached_stream(str(track.get("file", "")))
	if stream == null:
		stream_player.stop()
		_warn(&"audio.assets_missing")
		return
	_track = track
	_repeat = repeat_track
	stream.loop = repeat_track and _boolean(track.get("loop_available", false))
	stream.loop_offset = (
		_real(track.get("loop_start_frame", 0)) / SAMPLE_RATE if stream.loop else 0.0
	)
	stream_player.stream = stream
	stream_player.volume_db = 0.0
	stream_player.play(take_resume(str(track.get("file", "")), stream.loop_offset))


func load_index() -> void:
	_hashes.clear()
	_streams.clear()
	_requests.clear()
	_tracks.clear()
	_cue_rows.clear()
	_original_rows.clear()
	_pool.clear()
	_picked.clear()
	var manifest: Variant = (
		JSON.parse_string(PackFiles.read_text(data_root.path_join("manifest.json")))
		if PackFiles.exists(data_root.path_join("manifest.json"))
		else null
	)
	if manifest is Dictionary:
		var object: Dictionary = manifest
		for row: Dictionary in object.get("files", []):
			_hashes[str(row.get("path", ""))] = str(row.get("sha256", ""))
	var bytes: PackedByteArray = read_verified("music/index.json")
	var parsed: Variant = (
		JSON.parse_string(bytes.get_string_from_utf8()) if not bytes.is_empty() else null
	)
	if not parsed is Dictionary:
		_warn(&"audio.assets_missing")
		return
	var index: Dictionary = parsed
	_tracks = index.get("tracks", [])
	for row: Dictionary in index.get("requests", []):
		_requests[_number(row.get("request_id", row.get("request_ID", -1)))] = row
	_load_cue_rows()


func _load_cue_rows() -> void:
	var bytes: PackedByteArray = read_verified(REMASTER_INDEX)
	var parsed: Variant = (
		JSON.parse_string(bytes.get_string_from_utf8()) if not bytes.is_empty() else null
	)
	if not parsed is Dictionary:
		return
	var index: Dictionary = parsed
	for item: Variant in index.get("tracks", []):
		if not item is Dictionary:
			continue
		var source: Dictionary = item
		var row: Dictionary = source.duplicate()
		var identifier: String = str(row.get("id", ""))
		row["file"] = REMASTER_INDEX.get_base_dir().path_join(str(row.get("file", "")))
		if identifier.begins_with(CUE_ID_PREFIX):
			_cue_rows[identifier] = row
		elif identifier.begins_with(ORIGINAL_ID_PREFIX):
			_original_rows[identifier] = row
	_load_pool()


## 候选表缺失或写错时只放原曲，不报警（原创配乐文件可能稍后才入库）。
func _load_pool() -> void:
	var bytes: PackedByteArray = read_verified(POOL_INDEX)
	var parsed: Variant = (
		JSON.parse_string(bytes.get_string_from_utf8()) if not bytes.is_empty() else null
	)
	if not parsed is Dictionary:
		return
	var document: Dictionary = parsed
	var scenes: Variant = document.get("scenes", {})
	if scenes is Dictionary:
		_pool = scenes


## 港口选曲请求带 port_id（PortFlow.port_music）；其他请求清掉港口上下文。
func _note_port(data: Dictionary) -> void:
	if data.has("port_id"):
		var port_id: int = _number(data["port_id"])
		if port_id != _port_id:
			_picked.clear()
		_port_request = _number(data.get("track", -1))
		_port_id = port_id
	else:
		_port_request = -1
		_port_id = -1


## 本请求的候选 ID：港口级覆盖交易区级覆盖请求级（键写法见 content/music/remaster/pool.json）。
func pool_ids(identifier: int) -> Array:
	var ids: Variant = _pool.get(pool_key(identifier))
	if ids is Array:
		return ids
	return []


## 本请求生效的候选表键；都没有时为请求级键（候选为空）。
func pool_key(identifier: int) -> String:
	var keys: Array[String] = []
	if identifier == _port_request and _port_id >= 0:
		keys.append("port:%d" % _port_id)
		var region: int = region_probe.call(_port_id) if region_probe.is_valid() else -1
		if region >= 0:
			keys.append("region:%d" % region)
	keys.append("request:%d" % identifier)
	for key: String in keys:
		if _pool.get(key) is Array:
			return key
	return keys[keys.size() - 1]


## 同一场景从可用原版曲与该场景原创曲里等概率挑一首；未本地合成原版曲时自动回退播放可用原创曲。
## 同一场景（同请求、同港口、同阶段）重放沿用已挑的曲；重挑时排除刚放过的那首。
func pick_track(identifier: int, original: Dictionary) -> Dictionary:
	var scene: String = "%d@%d" % [identifier, _port_id if identifier == _port_request else -1]
	if _picked.has(scene):
		return _picked[scene]
	var candidates: Array[Dictionary] = []
	if _available(original):
		candidates.append(original)
	for item: Variant in pool_ids(identifier):
		var row: Dictionary = _original_rows.get(str(item), {})
		if _available(row):
			candidates.append(row)
	if candidates.is_empty():
		return original
	if candidates.size() == 1:
		var only: Dictionary = candidates[0]
		_picked[scene] = only
		return only
	var group: String = pool_key(identifier)
	var fresh: Array[Dictionary] = []
	for row: Dictionary in candidates:
		if str(row.get("file", "")) != str(_last_pick.get(group, "")):
			fresh.append(row)
	if fresh.is_empty():
		fresh = candidates
	var chosen: Dictionary = fresh[choice_rng.randi_range(0, fresh.size() - 1)]
	_picked[scene] = chosen
	_last_pick[group] = str(chosen.get("file", ""))
	return chosen


## 原创配乐按交易区挑曲：港口 ID → 当前存档里的交易区；没有存档或港口时 -1（只按请求号挑）。
static func port_region(port_id: int, session: GameSession) -> int:
	if session == null or session.ctx == null or session.ctx.state == null:
		return -1
	var port: PortState = session.ctx.state.port(port_id)
	return port.trade_region_id if port != null else -1


## 候选曲可用：索引有行、清单有校验值、文件在（不在这里读整首算哈希，播放时再校验）。
func _available(row: Dictionary) -> bool:
	var file: String = str(row.get("file", ""))
	return not file.is_empty() and _hashes.has(file) and PackFiles.exists(data_root.path_join(file))


## 剧情提示键 story.xxx 对应交响版索引里的稳定 ID STORY:xxx；其他前缀没有专门配乐。
static func cue_track_id(cue: StringName) -> String:
	var key: String = str(cue)
	if not key.begins_with(CUE_PREFIX) or key.length() == CUE_PREFIX.length():
		return ""
	return CUE_ID_PREFIX + key.substr(CUE_PREFIX.length())


func has_cue(cue: StringName) -> bool:
	return _cue_rows.has(cue_track_id(cue))


## RC-313（DEC-MODERNIZE）：A 级剧情描述请求的专门配乐。
## 曲目未交付时不打断当前音乐，只警告一次；不写协议 current/dirty，音乐开关关闭时不播。
func play_cue(cue: StringName) -> void:
	var row: Dictionary = _cue_rows.get(cue_track_id(cue), {})
	if row.is_empty():
		var key: StringName = StringName("cue:" + str(cue))
		if not _warned.has(key):
			_warned[key] = true
			Diagnostics.warn(&"audio.cue_missing", {"cue": cue})
		return
	if not protocol.enabled or not protocol.driver_available or stream_player == null:
		return
	cue_active = true
	fallback_request = -1
	# 后端不再输出原版 current；之后同号原版请求或剧情结束恢复时都要真正重播。
	protocol.mark_finished()
	var commands: Array[Dictionary] = []
	if stream_player.playing:
		commands.append({"kind": "fade", "count": 20})
	commands.append({"kind": "play", "cue_row": row})
	execute(commands)


## 剧情结束：渐停剧情配乐，接回原版当前曲（如王宫曲）；没有可接的曲目就保持静默。
func end_cue() -> void:
	if not cue_active:
		return
	cue_active = false
	var commands: Array[Dictionary] = [{"kind": "fade", "count": 20}]
	if protocol.enabled and protocol.current < 22:
		commands.append_array(protocol.request(protocol.current))
	execute(commands)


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


func read_stream(relative: String) -> AudioStreamOggVorbis:
	var bytes: PackedByteArray = read_verified(relative)
	return AudioStreamOggVorbis.load_from_buffer(bytes) if not bytes.is_empty() else null


func _cached_stream(relative: String) -> AudioStreamOggVorbis:
	if _streams.has(relative):
		return _streams[relative]
	var stream: AudioStreamOggVorbis = read_stream(relative)
	# 只缓存校验通过的结果；失败下次仍重试，资源补齐后可恢复。
	if stream != null:
		_streams[relative] = stream
	return stream


func set_paused(value: bool) -> void:
	if stream_player != null:
		stream_player.stream_paused = value
	if _fade != null and _fade.is_valid():
		if value:
			_fade.pause()
		else:
			_fade.play()


func stop() -> void:
	if _fade != null:
		_fade.kill()
		_fade = null
	if stream_player != null:
		stream_player.stop()
	protocol.mark_finished()


## 原版效果声仍使用已核帧区间；交响音乐不调用此兼容计算，也不按渲染帧seek。
static func loop_position(position: float, start: float, end: float) -> float:
	return (
		start + fmod(position - end, end - start) if end > start and position >= end else position
	)


static func ensure_buses() -> void:
	for bus_name: StringName in [&"Music", &"Sfx"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var index: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, &"Master")


static func set_volumes(master: float, music: float, sfx: float) -> void:
	ensure_buses()
	var values: Dictionary = {&"Master": master, &"Music": music, &"Sfx": sfx}
	for bus_name: StringName in values:
		var index: int = AudioServer.get_bus_index(bus_name)
		var value: float = clampf(_real(values[bus_name]), 0.0, 1.0)
		AudioServer.set_bus_mute(index, value == 0.0)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.0001)))


func warn_scene_unbound(phase: StringName) -> void:
	var key: StringName = StringName("scene:" + str(phase))
	if not _warned.has(key):
		_warned[key] = true
		Diagnostics.warn(&"audio.scene_unbound", {"phase": phase})


## hero_id 只用于按主角选曲的行（海上）。
## 片头放完或被跳过后登记接续点：position 为视频停下的秒数，负数表示放到了结尾、从循环点接上。
## 不经协议、不改 current/dirty；只影响下一次播放同一文件时的起点。
func resume_after_opening(file: String, position: float) -> void:
	_resume_file = file
	_resume_position = position


## 取出本次播放的起点并清掉登记；文件不同（标题曲被换掉）时从头放。
func take_resume(file: String, loop_offset: float) -> float:
	var matched: bool = not _resume_file.is_empty() and file == _resume_file
	var position: float = _resume_position
	_resume_file = ""
	_resume_position = 0.0
	if not matched:
		return 0.0
	return position if position >= 0.0 else loop_offset


func request_scene_fallback(phase: StringName, hero_id: int = -1) -> void:
	if phase != _fallback_phase:
		_fallback_phase = phase
		_fallback_verified = false
	if _fallback_verified or _verified_frame == Engine.get_process_frames():
		return
	# 给同一业务调用栈的CA/已核请求优先机会，后续真实请求仍可正常覆盖。
	_apply_scene_fallback.call_deferred(phase, _verified_serial, hero_id)


func _apply_scene_fallback(phase: StringName, serial: int, hero_id: int = -1) -> void:
	if phase != _fallback_phase or serial != _verified_serial or _fallback_verified:
		return
	var row: Dictionary = SceneMusicFallback.row(phase)
	if row.get("keep_current", false):
		# 原版此场景不调用音乐请求：在播的曲目（如海战曲）原样继续。
		return
	var request: int = SceneMusicFallback.request_for(phase, hero_id)
	if request >= 0 and not row.get("temporary", true):
		# DOS实证的原版请求：与audio.music同样经协议，写current/dirty，开关关闭时待开启补播。
		_fallback_verified = true
		var commands: Array[Dictionary] = protocol.request(request)
		if fallback_request >= 0:
			fallback_request = -1
			commands.push_front({"kind": "fade", "count": 20})
		execute(commands)
		return
	if request < 0:
		# 获批“保持静默”是停止后端；不伪造原版请求或改变current/dirty/bit。
		fallback_request = -1
		stop()
		warn_scene_unbound(phase)
		return
	Diagnostics.warn(
		&"audio.scene_fallback",
		{
			"phase": phase,
			"track": request,
			"temporary": true,
			"windows_source": row.get("windows_scene_va", ""),
			"windows_sha256": SceneMusicFallback.WINDOWS_SHA256,
			"basis": row.get("basis", "")
		}
	)
	# G4：临时曲直接走后端，不经protocol.request，不改写current/dirty；
	# 音乐开关关闭时不播，也不留下待开启后补播的请求。
	if not protocol.enabled or not protocol.driver_available:
		return
	fallback_request = request
	# 后端已不再输出原版current；之后同号原版请求必须真正重播。
	protocol.mark_finished()
	var commands: Array[Dictionary] = []
	if stream_player != null and stream_player.playing:
		commands.append({"kind": "fade", "count": 20})
	commands.append({"kind": "play", "request": request, "restart": true})
	execute(commands)


func _reset_fallback_context() -> void:
	_fallback_phase = &""
	_fallback_verified = false
	_verified_serial += 1


func _warn(code: StringName) -> void:
	if not _warned.has(code):
		_warned[code] = true
		Diagnostics.warn(code)


func _number(value: Variant) -> int:
	var result: int = value
	return result


func _boolean(value: Variant) -> bool:
	var result: bool = value
	return result


static func _real(value: Variant) -> float:
	var result: float = value
	return result
