# 需求：REQ-M13-AUDIO   验收：无（RC-313 剧情配乐接线，原版无此机制，DEC-MODERNIZE）
# 人工440Hz半秒OGG；不是原版素材。
extends GutTest

const ROOT: String = "user://test_music_story_cue"
const CUE_FILE: String = "music/remaster/story_joao_opening.ogg"
const PALACE_FILE: String = "music/remaster/track_00.ogg"


func test_cue_key_maps_to_stable_id() -> void:
	assert_eq(MusicPlayer.cue_track_id(&"story.joao_opening"), "STORY:joao_opening")
	assert_eq(MusicPlayer.cue_track_id(&"story."), "")
	assert_eq(MusicPlayer.cue_track_id(&"battle.x"), "")


func test_cue_plays_by_id_and_story_end_resumes_current_request() -> void:
	var player: MusicPlayer = _fixture()
	assert_true(player.has_cue(&"story.joao_opening"))
	player.protocol.enabled = true
	player.execute(player.protocol.request(0))
	assert_eq(str(player._track.get("file", "")), PALACE_FILE)
	player.play_cue(&"story.joao_opening")
	assert_true(player.cue_active)
	await wait_seconds(0.45)
	assert_eq(str(player._track.get("file", "")), CUE_FILE, "按 STORY:joao_opening 查行，不按行号")
	var stream: AudioStreamOggVorbis = player.stream_player.stream as AudioStreamOggVorbis
	assert_true(stream.loop)
	assert_almost_eq(stream.loop_offset, 0.1, 0.00001)
	assert_eq(player.protocol.current, 0, "剧情配乐不改写原版当前曲")
	player.end_cue()
	assert_false(player.cue_active)
	await wait_seconds(0.45)
	assert_eq(str(player._track.get("file", "")), PALACE_FILE, "剧情结束接回王宫曲")
	assert_true(player.stream_player.playing)
	player.stop()


func test_missing_cue_keeps_current_music_and_disabled_music_stays_silent() -> void:
	var player: MusicPlayer = _fixture()
	player.protocol.enabled = true
	player.execute(player.protocol.request(0))
	player.play_cue(&"story.not_delivered")
	assert_false(player.cue_active)
	assert_true(player._warned.has(&"cue:story.not_delivered"))
	assert_eq(str(player._track.get("file", "")), PALACE_FILE)
	assert_true(player.stream_player.playing)
	player.stop()
	player.protocol.enabled = false
	player.play_cue(&"story.joao_opening")
	assert_false(player.cue_active)
	assert_false(player.stream_player.playing)


func test_original_request_during_story_takes_over_cue() -> void:
	var player: MusicPlayer = _fixture()
	var events: EventBus = EventBus.new()
	player.bind_events(events)
	player.protocol.enabled = true
	player.execute(player.protocol.request(0))
	player.play_cue(&"story.joao_opening")
	await wait_seconds(0.45)
	events.emit(&"audio.music", {"track": 0})
	assert_false(player.cue_active, "原版脚本自己的请求优先")
	await wait_seconds(0.45)
	assert_eq(str(player._track.get("file", "")), PALACE_FILE)
	player.end_cue()
	assert_null(player._fade, "已让位的剧情配乐结束时不再渐停")
	player.stop()


func _fixture() -> MusicPlayer:
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("music/remaster"))
	var payload: PackedByteArray = PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg")
	for relative: String in [PALACE_FILE, CUE_FILE]:
		var file: FileAccess = FileAccess.open(ROOT.path_join(relative), FileAccess.WRITE)
		file.store_buffer(payload)
		file.close()
	var loop: Dictionary = {
		"frames": 24000, "loop_available": true, "loop_start_frame": 4800, "loop_end_frame": 24000
	}
	_write(
		ROOT.path_join("music/index.json"),
		{
			"requests": [{"request_id": 0, "resource_row": 0}],
			"tracks":
			[{"file": "music/track_00.ogg", "remaster": loop.merged({"file": PALACE_FILE})}]
		}
	)
	_write(
		ROOT.path_join("music/remaster/index.json"),
		{
			"tracks":
			[
				loop.merged({"id": "MOD01:DOS-CH:D2.MML:ROW:0", "file": "track_00.ogg"}),
				loop.merged({"id": "STORY:joao_opening", "file": "story_joao_opening.ogg"}),
			]
		}
	)
	var files: Array = []
	for relative: String in [
		"music/index.json", "music/remaster/index.json", PALACE_FILE, CUE_FILE
	]:
		files.append({"path": relative, "sha256": PackFiles.sha256(ROOT.path_join(relative))})
	_write(ROOT.path_join("manifest.json"), {"files": files})
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = ROOT
	add_child_autofree(player)
	return player


func _write(path: String, value: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()
