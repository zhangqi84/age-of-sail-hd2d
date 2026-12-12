# 需求：REQ-M13-AUDIO、REQ-M01-MUSIC   验收：ACC-M13-AUDIO、ACC-M01-MUSIC
# 人工半秒OGG验证真实后端跨EOF与一次性结束；不作设备听感验收。
extends GutTest


## 原生循环EOF：循环越过人工文件尾后保持播放，restart_off允许自然结束。
func test_native_loop_survives_eof_and_restart_off_finishes() -> void:
	var root: String = "user://music_native_eof"
	DirAccess.make_dir_recursive_absolute(root.path_join("music"))
	var relative: String = "music/artificial.ogg"
	var file: FileAccess = FileAccess.open(root.path_join(relative), FileAccess.WRITE)
	file.store_buffer(PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg"))
	file.close()
	_write(
		root.path_join("music/index.json"),
		{
			"requests": [{"request_ID": 0, "resource_row": 0}],
			"tracks":
			[
				{
					"remaster":
					{
						"file": relative,
						"frames": 24000,
						"loop_available": true,
						"loop_start_frame": 4800,
						"loop_end_frame": 24000
					}
				}
			]
		}
	)
	var files: Array[Dictionary] = []
	for path: String in [relative, "music/index.json"]:
		files.append({"path": path, "sha256": PackFiles.sha256(root.path_join(path))})
	_write(root.path_join("manifest.json"), {"files": files})
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = root
	add_child_autofree(player)
	player.play_request(0, true)
	# 实际混音时间跨过0.5秒文件尾；轮询只用于测试等待，不驱动播放器循环。
	await wait_seconds(0.7)
	assert_true(player.stream_player.playing)
	var position: float = player.stream_player.get_playback_position()
	assert_gte(position, 0.1)
	assert_lt(position, 0.5)
	player.protocol.active = true
	player.execute([{"kind": "restart_off"}])
	await wait_seconds(0.6)
	assert_false(player.stream_player.playing)
	assert_false(player.protocol.active)
	player.stop()


func _write(path: String, value: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()
