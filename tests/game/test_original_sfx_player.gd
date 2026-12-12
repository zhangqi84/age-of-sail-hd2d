# 需求：REQ-M13-AUDIO   验收：ACC-M13-AUDIO
extends GutTest


func test_player_resource_is_available() -> void:
	assert_true(ResourceLoader.exists("res://game/audio/original_sfx_player.gd"))


func test_single_channel_replace_clear_and_preference() -> void:
	var player: OriginalSfxPlayer = _fixture()
	var events: EventBus = EventBus.new()
	player.bind_events(events)
	events.emit(&"audio.sfx", {"id": 4})
	assert_eq(player.current_id, 4)
	assert_true(player.stream_player.playing)
	assert_eq(player.stream_player.bus, &"Sfx")
	assert_false((player.stream_player.stream as AudioStreamOggVorbis).loop)
	assert_almost_eq(player.loop_position(0.30), 0.15, 0.00001)
	events.emit(&"audio.sfx", {"id": 0})
	assert_eq(player.current_id, 0)
	assert_eq(player.loop_position(0.30), 0.30)
	assert_eq(player.get_child_count(), 1)
	events.emit(&"audio.sfx_clear")
	assert_false(player.stream_player.playing)
	assert_eq(player.current_id, -1)
	events.emit(&"audio.sfx", {"id": 0})
	player.set_enabled(false)
	assert_false(player.stream_player.playing)
	events.emit(&"audio.sfx", {"id": 4})
	assert_eq(player.current_id, -1)
	player.set_enabled(true)
	assert_true(player.stream_player.playing, "打开偏好恢复仍被请求的暴风雨")
	events.emit(&"audio.sfx", {"id": 0})
	assert_true(player.stream_player.playing)
	player.set_paused(true)
	assert_true(player.stream_player.stream_paused)
	player.stop()


func test_missing_assets_warn_once_and_new_missing_request_stops_old() -> void:
	var player: OriginalSfxPlayer = _fixture()
	Diagnostics.clear()
	player.play_effect(0)
	player.play_effect(99)
	assert_false(player.stream_player.playing)
	assert_eq(player.current_id, -1)
	player.play_effect(99)
	assert_eq(Diagnostics.history().size(), 1)
	assert_true(player.read_verified("../outside").is_empty())
	var file: FileAccess = FileAccess.open(
		player.data_root.path_join("sfx/test.ogg"), FileAccess.WRITE
	)
	file.store_string("tampered")
	file.close()
	assert_true(player.read_verified("sfx/test.ogg").is_empty())


func _fixture() -> OriginalSfxPlayer:
	var root: String = "user://test_original_sfx"
	DirAccess.make_dir_recursive_absolute(root.path_join("sfx"))
	var file: FileAccess = FileAccess.open(root.path_join("sfx/test.ogg"), FileAccess.WRITE)
	file.store_buffer(PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg"))
	file.close()
	_write(
		root.path_join("sfx/index.json"),
		{
			"tracks":
			[
				{"id": 0, "file": "sfx/test.ogg"},
				{"id": 4, "file": "sfx/test.ogg", "loop_start_frame": 4800, "loop_end_frame": 12000}
			]
		}
	)
	var files: Array[Dictionary] = []
	for relative: String in ["sfx/index.json", "sfx/test.ogg"]:
		files.append({"path": relative, "sha256": PackFiles.sha256(root.path_join(relative))})
	_write(root.path_join("manifest.json"), {"files": files})
	var player: OriginalSfxPlayer = OriginalSfxPlayer.new()
	player.data_root = root
	add_child_autofree(player)
	return player


func _write(path: String, value: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()


func test_invalid_storm_loop_metadata_is_nonblocking_and_stops_old_sound() -> void:
	var player: OriginalSfxPlayer = _fixture()
	var cases: Array[Dictionary] = [
		{},
		{"loop_start_frame": null, "loop_end_frame": null},
		{"loop_start_frame": "bad", "loop_end_frame": 12000},
		{"loop_start_frame": true, "loop_end_frame": 12000},
		{"loop_start_frame": -1, "loop_end_frame": 12000},
		{"loop_start_frame": 4800, "loop_end_frame": 4800},
		{"loop_start_frame": 4800, "loop_end_frame": 99999999},
		{"loop_start_frame": 0.5, "loop_end_frame": 12000},
		{"loop_start_frame": INF, "loop_end_frame": INF}
	]
	for metadata: Dictionary in cases:
		player.play_effect(0)
		player._tracks[4] = metadata.merged({"id": 4, "file": "sfx/test.ogg"})
		player.play_effect(4)
		assert_eq(player.current_id, -1, str(metadata))
		assert_false(player.stream_player.playing)
		assert_eq(player.loop_position(0.30), 0.30)


func test_paused_new_effect_stays_silent_until_resume_and_rebind_detaches() -> void:
	var player: OriginalSfxPlayer = _fixture()
	var first: EventBus = EventBus.new()
	var second: EventBus = EventBus.new()
	player.bind_events(first)
	player.bind_events(second)
	first.emit(&"audio.sfx", {"id": 0})
	assert_eq(player.current_id, -1)
	player.set_paused(true)
	second.emit(&"audio.sfx", {"id": 4})
	assert_true(player.stream_player.stream_paused)
	player.set_paused(false)
	assert_false(player.stream_player.stream_paused)
	player.stop()
	player._finished()
	assert_false(player.stream_player.playing)
	assert_eq(player.current_id, -1)


func test_storm_survives_preference_toggle_and_repeated_enable_preserves_position() -> void:
	var player: OriginalSfxPlayer = _fixture()
	player.play_effect(4)
	player.set_enabled(false)
	assert_false(player.stream_player.playing)
	assert_eq(player.current_id, -1)
	player.set_paused(true)
	player.set_enabled(true)
	assert_eq(player.current_id, 4)
	assert_true(player.stream_player.stream_paused)
	player.set_paused(false)
	player.stream_player.seek(0.15)
	await wait_seconds(0.02)
	var position: float = player.stream_player.get_playback_position()
	assert_gt(position, 0.0)
	player.set_enabled(true)
	assert_gte(player.stream_player.get_playback_position(), position)
	player.stop()


func test_replacement_or_clear_cancels_muted_storm_and_never_replays_one_shot() -> void:
	var player: OriginalSfxPlayer = _fixture()
	var events: EventBus = EventBus.new()
	player.bind_events(events)
	# 任意新编号取代持续声请求，含缺失资源、怪异事件和关闭偏好时的单次声。
	for identifier: int in [0, 6, 99]:
		player.set_enabled(true)
		events.emit(&"audio.sfx", {"id": 4})
		player.set_enabled(false)
		events.emit(&"audio.sfx", {"id": identifier})
		player.set_enabled(true)
		assert_eq(player.current_id, -1)
		assert_false(player.stream_player.playing)
	for action: String in ["event_clear", "stop", "reload"]:
		events.emit(&"audio.sfx", {"id": 4})
		player.set_enabled(false)
		match action:
			"event_clear":
				events.emit(&"audio.sfx_clear")
			"stop":
				player.stop()
			"reload":
				player.load_index()
		player.set_enabled(true)
		assert_eq(player.current_id, -1)
		assert_false(player.stream_player.playing)
	# 已播放的怪异事件同样不能在偏好开关后复活之前的暴风雨。
	player._tracks[6] = {"id": 6, "file": "sfx/test.ogg"}
	events.emit(&"audio.sfx", {"id": 4})
	events.emit(&"audio.sfx", {"id": 6})
	player.set_enabled(false)
	player.set_enabled(true)
	assert_eq(player.current_id, -1)
	assert_false(player.stream_player.playing)


func test_real_storm_eof_loop_differs_by_one_sample_from_contract_interval() -> void:
	var path: String = "res://data/sfx/index.json"
	if not PackFiles.exists(path):
		pending("开源仓库不含原版FM音效成品；执行 tools/build_content.py 本地合成 data/sfx 后可核验EOF差值")
		return
	var index: Dictionary = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = {}
	for track: Dictionary in index.get("tracks", []):
		var identifier: int = track.get("id", -1)
		if identifier == 4:
			row = track
	assert_false(row.is_empty())
	if row.is_empty():
		return
	var file: String = row["file"]
	var source: String = "res://data/" + file
	assert_true(PackFiles.exists(source), "本地构建SFX实体缺失：" + source)
	if not PackFiles.exists(source):
		return
	var payload: PackedByteArray = PackFiles.read_bytes(source)
	var lfs_prefix: PackedByteArray = "version https://git-lfs.github.com/spec/v1".to_utf8_buffer()
	if payload.slice(0, lfs_prefix.size()) == lfs_prefix:
		pending("入库SFX仍为Git LFS指针；先执行git lfs pull取得content/audio/sfx实体后核验EOF差值")
		return
	var stream: AudioStreamOggVorbis = AudioStreamOggVorbis.load_from_buffer(payload)
	assert_not_null(stream)
	if stream == null:
		return
	var first: int = row["loop_start_frame"]
	var last: int = row["loop_end_frame"]
	var frames: int = row["frames"]
	var decoded_frames: int = roundi(stream.get_length() * OriginalSfxPlayer.SAMPLE_RATE)
	assert_eq(decoded_frames, frames)
	assert_eq(frames - last, 1)
	print(
		(
			(
				"REVIEW_PLAYER_NATIVE_LOOP frames=%d start=%d end=%d "
				+ "contract_period=%d native_eof_period=%d delta_frames=%d delta_us=%.9f"
			)
			% [
				decoded_frames,
				first,
				last,
				last - first,
				decoded_frames - first,
				decoded_frames - last,
				(decoded_frames - last) * 1000000.0 / OriginalSfxPlayer.SAMPLE_RATE
			]
		)
	)
