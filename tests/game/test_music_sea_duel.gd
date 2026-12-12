# 需求：REQ-M13-AUDIO   验收：ACC-M13-AUDIO
# #326 线 4 海上与单挑选曲，证据见 docs/validation/music-sea-duel.md。
extends GutTest

const SEA_ROWS: Dictionary[int, int] = {4: 1, 5: 2, 6: 3, 7: 6, 8: 5, 9: 4}


func test_sea_request_follows_hero_and_original_protocol() -> void:
	var player: MusicPlayer = _player_with_assets("user://music_sea_hero")
	player.protocol.enabled = true
	for hero: int in 6:
		player.request_scene_fallback(&"port")
		player.request_scene_fallback(&"sea", hero)
		await get_tree().process_frame
		assert_eq(player.protocol.current, hero + 4, "主角%d 海上请求" % hero)
		assert_eq(player.fallback_request, -1, "原版请求不是临时曲")
		await _until_row(player, SEA_ROWS[hero + 4])
		assert_eq(
			str(player._track.get("file", "")),
			"music/row_%d.ogg" % SEA_ROWS[hero + 4],
			"主角%d 播D2行%d" % [hero, SEA_ROWS[hero + 4]]
		)
		assert_true(player.stream_player.playing)


func test_sea_request_with_music_off_is_remembered_until_enabled() -> void:
	var player: MusicPlayer = _player_with_assets("user://music_sea_off")
	player.protocol.enabled = false
	player.protocol.current = 3
	player.request_scene_fallback(&"sea", 2)
	await get_tree().process_frame
	assert_false(player.stream_player.playing)
	assert_eq(player.protocol.current, 6)
	assert_true(player.protocol.dirty)
	var toggle: GameEvent = GameEvent.new()
	toggle.type = &"audio.option_changed"
	toggle.data = {"music": true}
	player.on_event(toggle)
	assert_true(player.stream_player.playing)
	assert_eq(str(player._track.get("file", "")), "music/row_3.ogg")


func test_battle_track_hands_over_to_sea_request() -> void:
	var player: MusicPlayer = _player_with_assets("user://music_battle_sea")
	player.protocol.enabled = true
	player.request_scene_fallback(&"battle")
	await get_tree().process_frame
	assert_eq(player.protocol.current, 16)
	player.request_scene_fallback(&"sea", 0)
	await get_tree().process_frame
	assert_eq(player.protocol.current, 4)
	await _until_row(player, 1)
	assert_eq(str(player._track.get("file", "")), "music/row_1.ogg")


func test_duel_keeps_current_track_playing() -> void:
	var player: MusicPlayer = _player_with_assets("user://music_duel_keep")
	player.protocol.enabled = true
	player.request_scene_fallback(&"battle")
	await get_tree().process_frame
	assert_true(player.stream_player.playing)
	player.request_scene_fallback(&"duel")
	await get_tree().process_frame
	await wait_seconds(0.35)
	assert_true(player.stream_player.playing, "海战中的单挑沿用海战曲")
	assert_eq(player.protocol.current, 16)
	assert_eq(str(player._track.get("file", "")), "music/row_13.ogg")


func test_unknown_hero_keeps_sea_silent() -> void:
	var player: MusicPlayer = _player_with_assets("user://music_sea_unknown")
	player.protocol.enabled = true
	player.request_scene_fallback(&"battle")
	await get_tree().process_frame
	player.request_scene_fallback(&"sea", 6)
	await get_tree().process_frame
	assert_false(player.stream_player.playing)
	assert_eq(player.protocol.current, 16, "不伪造海上请求，current 停在海战的 16")


## 人工440Hz半秒OGG复制为各行曲目；不是原版素材。
## 等淡出放完、换成这一行曲子（RC-377：原来固定等 0.35 秒，服务器忙时淡出还没放完就去比对）。
func _until_row(player: MusicPlayer, row: int) -> void:
	var file: String = "music/row_%d.ogg" % row
	var swapped: Callable = func() -> bool:
		return str(player._track.get("file", "")) == file and player.stream_player.playing
	await wait_until(swapped, 10.0)


func _player_with_assets(root: String) -> MusicPlayer:
	DirAccess.make_dir_recursive_absolute(root.path_join("music"))
	var payload: PackedByteArray = PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg")
	var rows: Dictionary[int, int] = SEA_ROWS.duplicate()
	rows[16] = 13
	var requests: Array = []
	var tracks: Array = []
	var files: Array = []
	for row: int in 14:
		var relative: String = "music/row_%d.ogg" % row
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
					"loop_available": true,
					"loop_start_frame": 0,
					"loop_end_frame": 24000
				}
			}
		)
	for request: int in rows:
		requests.append({"request_id": request, "resource_row": rows[request]})
	_write(root.path_join("music/index.json"), {"requests": requests, "tracks": tracks})
	files.append(
		{"path": "music/index.json", "sha256": PackFiles.sha256(root.path_join("music/index.json"))}
	)
	_write(root.path_join("manifest.json"), {"files": files})
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = root
	add_child_autofree(player)
	return player


func _write(path: String, value: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()
