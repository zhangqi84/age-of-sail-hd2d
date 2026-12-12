# 需求：REQ-M13-AUDIO、REQ-M01-MUSIC   验收：ACC-M13-AUDIO、ACC-M01-MUSIC
# 人工440Hz半秒OGG；不是原版素材。
extends GutTest


func test_verified_bytes_reject_tamper_and_load_loop_metadata() -> void:
	var root: String = "user://test_music_player"
	DirAccess.make_dir_recursive_absolute(root.path_join("music"))
	var payload: PackedByteArray = PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg")
	var file: FileAccess = FileAccess.open(root.path_join("music/test.ogg"), FileAccess.WRITE)
	file.store_buffer(payload)
	file.close()
	_write(
		root.path_join("music/index.json"),
		{
			"requests": [{"request_ID": 0, "resource_row": 0}],
			"tracks":
			[
				{
					"file": "music/unavailable_fm.ogg",
					"remaster":
					{
						"file": "music/test.ogg",
						"frames": 24000,
						"loop_available": true,
						"loop_start_frame": 4800,
						"loop_end_frame": 24000
					}
				}
			]
		}
	)
	var files: Array = []
	for relative: String in ["music/index.json", "music/test.ogg"]:
		files.append({"path": relative, "sha256": PackFiles.sha256(root.path_join(relative))})
	_write(root.path_join("manifest.json"), {"files": files})
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = root
	add_child_autofree(player)
	assert_not_null(player.read_stream("music/test.ogg"))
	assert_true(player.read_verified("../outside").is_empty())
	player.play_request(0, true)
	assert_not_null(player.stream_player.stream)
	var stream: AudioStreamOggVorbis = player.stream_player.stream as AudioStreamOggVorbis
	assert_true(stream.loop)
	assert_almost_eq(stream.loop_offset, 0.1, 0.00001)
	player.execute([{"kind": "restart_off"}])
	assert_false(stream.loop)
	player.play_request(0, true)
	assert_true(stream.loop)
	player.play_request(0, false)
	assert_false(stream.loop)
	player.set_paused(true)
	assert_true(player.stream_player.stream_paused)
	player.set_paused(false)
	assert_false(player.stream_player.stream_paused)
	player.stop()
	assert_false(player.stream_player.playing)
	file = FileAccess.open(root.path_join("music/test.ogg"), FileAccess.WRITE)
	file.store_buffer(PackedByteArray([1, 2, 3]))
	file.close()
	assert_null(player.read_stream("music/test.ogg"))
	player.load_index()
	player.play_request(0, true)
	assert_false(player.stream_player.playing)
	assert_true(player._warned.has(&"audio.assets_missing"))


## G8：校验通过的stream按路径缓存，同曲再次请求不重读文件、不重算SHA。
func test_verified_stream_is_cached_per_path() -> void:
	var root: String = "user://test_music_cache"
	DirAccess.make_dir_recursive_absolute(root.path_join("music"))
	var payload: PackedByteArray = PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg")
	var file: FileAccess = FileAccess.open(root.path_join("music/test.ogg"), FileAccess.WRITE)
	file.store_buffer(payload)
	file.close()
	_write(
		root.path_join("music/index.json"),
		{
			"requests": [{"request_id": 0, "resource_row": 0}],
			"tracks":
			[
				{
					"file": "music/unavailable_fm.ogg",
					"remaster":
					{
						"file": "music/test.ogg",
						"frames": 24000,
						"loop_available": false,
						"loop_start_frame": null,
						"loop_end_frame": null
					}
				}
			]
		}
	)
	var files: Array = []
	for relative: String in ["music/index.json", "music/test.ogg"]:
		files.append({"path": relative, "sha256": PackFiles.sha256(root.path_join(relative))})
	_write(root.path_join("manifest.json"), {"files": files})
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = root
	add_child_autofree(player)
	player.play_request(0, true)
	var first: AudioStream = player.stream_player.stream
	assert_not_null(first)
	# 改写文件后：缓存命中说明未重读；直接校验入口仍拒绝篡改字节。
	file = FileAccess.open(root.path_join("music/test.ogg"), FileAccess.WRITE)
	file.store_buffer(PackedByteArray([1, 2, 3]))
	file.close()
	player.play_request(0, true)
	assert_same(player.stream_player.stream, first)
	assert_null(player.read_stream("music/test.ogg"))
	player.stop()


func test_missing_assets_and_volume_buses_are_nonblocking() -> void:
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = "user://missing_music_data"
	add_child_autofree(player)
	player.protocol.enabled = true
	player.execute(player.protocol.request(3))
	MusicPlayer.set_volumes(0.8, 0.0, 0.4)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")))
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Sfx")))
	MusicPlayer.set_volumes(1.0, 1.0, 1.0)


func test_completed_fade_releases_tween_before_focus_resume() -> void:
	var player: MusicPlayer = _playing_fixture()
	player.execute([{"kind": "fade", "count": 5}])
	var fade: Tween = player._fade
	assert_true(fade.is_valid())
	await wait_seconds(0.25)
	assert_null(player._fade, "完成的淡出应清除引用")
	player.set_paused(true)
	player.set_paused(false)
	assert_false(player.stream_player.playing)


func test_killed_fade_releases_tween_before_focus_resume() -> void:
	var player: MusicPlayer = _playing_fixture()
	player.execute([{"kind": "fade", "count": 20}])
	var fade: Tween = player._fade
	player.stop()
	assert_false(fade.is_valid())
	assert_null(player._fade, "stop终止淡出应清除引用")
	player.set_paused(true)
	player.set_paused(false)
	assert_false(player.stream_player.playing)


func _playing_fixture() -> MusicPlayer:
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = "user://missing_music_data"
	add_child_autofree(player)
	player.stream_player.stream = load("res://tests/fixtures/audio/sine_440.ogg")
	player.stream_player.play()
	return player


func _write(path: String, value: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()


## 交响版资源缺失：缺少改编版时停止旧曲，不回退FM。
func test_missing_remaster_stops_existing_playback() -> void:
	var player: MusicPlayer = _playing_fixture()
	player._tracks = [{"file": "tests/fixtures/audio/sine_440.ogg"}]
	player._requests = {0: {"resource_row": 0}}
	player.play_request(0, true)
	assert_false(player.stream_player.playing)
	assert_true(player._warned.has(&"audio.assets_missing"))


## 交响版请求映射：固定原请求表覆盖22首和2个no-op。
func test_all_requests_select_remaster_row_and_native_loop() -> void:
	var root: String = "user://music_all_remaster"
	DirAccess.make_dir_recursive_absolute(root.path_join("music/remaster"))
	var payload: PackedByteArray = PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg")
	var tracks: Array[Dictionary] = []
	var files: Array[Dictionary] = []
	for number: int in range(22):
		var relative: String = "music/remaster/track_%02d.ogg" % number
		var file: FileAccess = FileAccess.open(root.path_join(relative), FileAccess.WRITE)
		file.store_buffer(payload)
		file.close()
		files.append({"path": relative, "sha256": PackFiles.sha256(root.path_join(relative))})
		tracks.append(
			{
				"file": "music/unavailable_fm.ogg",
				"remaster":
				{
					"file": relative,
					"frames": 24000,
					"loop_available": number != 11,
					"loop_start_frame": 4800 if number != 11 else null,
					"loop_end_frame": 24000 if number != 11 else null
				}
			}
		)
	var mapping: Array[int] = [
		20, 18, 21, 17, 1, 2, 3, 6, 5, 4, 10, 8, 7, 9, 0, 12, 13, 14, 15, 19, 16, 11
	]
	var requests: Array[Dictionary] = []
	for request: int in range(24):
		requests.append(
			{
				"request_ID": request,
				"resource_row": mapping[request] if request < 22 else null,
				"no_op": request >= 22
			}
		)
	_write(root.path_join("music/index.json"), {"tracks": tracks, "requests": requests})
	files.append(
		{"path": "music/index.json", "sha256": PackFiles.sha256(root.path_join("music/index.json"))}
	)
	_write(root.path_join("manifest.json"), {"files": files})
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = root
	add_child_autofree(player)
	for request: int in range(22):
		player.play_request(request, true)
		assert_eq(
			str(player._track.get("file", "")), "music/remaster/track_%02d.ogg" % mapping[request]
		)
		var stream: AudioStreamOggVorbis = player.stream_player.stream as AudioStreamOggVorbis
		assert_not_null(stream)
		if stream != null:
			assert_eq(stream.loop, mapping[request] != 11)
			assert_almost_eq(stream.loop_offset, 0.1 if mapping[request] != 11 else 0.0, 0.00001)
	var protocol: MusicRequestState = MusicRequestState.new()
	protocol.enabled = true
	for request: int in [22, 23]:
		var commands: Array[Dictionary] = protocol.request(request)
		assert_eq(commands, [{"kind": "noop", "request": request, "restart": true}])
	player.stop()
