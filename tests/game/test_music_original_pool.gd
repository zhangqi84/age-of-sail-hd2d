# 需求：REQ-M13-AUDIO   验收：无（原创配乐与原曲轮换，用户 2026-11-22 定；原版无此机制，DEC-MODERNIZE）
# 候选表 pool.json：同一场景从“原版曲＋该场景新曲”等概率随机挑；港口级覆盖交易区级覆盖请求级；
# 新曲索引行或文件不在时只放原曲、不报警。用例分“有文件”“无文件”两口径，都在临时目录自造数据，
# 不依赖 main 上有没有真曲子（12 月初才入库）。人工 440Hz 半秒 OGG，不是原版素材。
extends GutTest

const ROOT: String = "user://test_music_original_pool"
const PORT_FILE: String = "music/remaster/track_00.ogg"
const SEA_FILE: String = "music/remaster/track_01.ogg"
const MARKET_FILE: String = "music/remaster/orig_port_market.ogg"
const TAILWIND_FILE: String = "music/remaster/orig_sea_tailwind.ogg"
const CHINA_FILE: String = "music/remaster/orig_city_china.ogg"
const JAPAN_FILE: String = "music/remaster/orig_city_japan.ogg"
const POOL: Dictionary = {
	"format": 1,
	"scenes":
	{
		"request:4": ["ORIG:sea_tailwind", "ORIG:sea_farwater"],
		"request:10": ["ORIG:port_market"],
		"region:12": ["ORIG:city_china"],
		"port:98": ["ORIG:city_japan"],
	}
}
## 测试用交易区：港口 94 中国（区 12）、98 日本（区 12，港口级覆盖）、0 欧洲（区 0，无区级键）。
const REGIONS: Dictionary = {94: 12, 98: 12, 0: 0}


func after_each() -> void:
	_clear(ROOT)


## 有文件：欧洲港（请求 10）在原曲与 port_market 间轮换，两首都会出现；换场景时不连放同一首。
func test_with_files_port_rotates_between_original_and_new() -> void:
	var player: MusicPlayer = _fixture(true)
	var events: EventBus = _bind(player)
	var seen: Dictionary = {}
	var last: String = ""
	for visit: int in 6:
		events.emit(&"app.phase_changed", {"phase": GameFlow.Phase.PORT})
		events.emit(&"audio.music", {"track": 10, "port_id": 0})
		await _settle()
		var file: String = str(player._track.get("file", ""))
		assert_true(file in [PORT_FILE, MARKET_FILE], "第 %d 次只在原曲与新曲里挑：%s" % [visit, file])
		assert_ne(file, last, "重挑排除刚放过的那首")
		seen[file] = true
		last = file
		events.emit(&"audio.music", {"track": 4})
		await _settle()
	assert_true(seen.has(PORT_FILE) and seen.has(MARKET_FILE), "原曲与新曲都放到")
	assert_true(player._warned.is_empty(), "不报警：%s" % [player._warned])
	player.stop()


## 同一场景内不换曲：剧情配乐结束、开关重开都重放同一请求，沿用已挑的那首。
func test_same_scene_replay_keeps_pick() -> void:
	var player: MusicPlayer = _fixture(true)
	var events: EventBus = _bind(player)
	events.emit(&"audio.music", {"track": 10, "port_id": 0})
	await _settle()
	var first: String = str(player._track.get("file", ""))
	for again: int in 4:
		player.play_request(10, true)
		assert_eq(str(player._track.get("file", "")), first, "第 %d 次重放仍是同一首" % again)
	player.stop()


## 优先级：港口级（98 日本）覆盖交易区级（区 12 中国）覆盖请求级；非港口请求不看港口与交易区。
func test_port_key_overrides_region_overrides_request() -> void:
	var player: MusicPlayer = _fixture(true)
	_bind(player)
	player._note_port({"track": 14, "port_id": 98})
	assert_eq(player.pool_ids(14), ["ORIG:city_japan"], "港口级")
	player._note_port({"track": 14, "port_id": 94})
	assert_eq(player.pool_ids(14), ["ORIG:city_china"], "交易区级")
	player._note_port({"track": 10, "port_id": 0})
	assert_eq(player.pool_ids(10), ["ORIG:port_market"], "区 0 没有区级键，按请求级")
	player._note_port({"track": 4})
	assert_eq(player.pool_ids(4), ["ORIG:sea_tailwind", "ORIG:sea_farwater"], "航海按请求级")
	assert_eq(player.pool_ids(14), [], "离港后请求 14 不再套用港口与交易区")
	player.stop()


## 航海：候选只剩原曲与已入库的 tailwind（farwater 无行），两首之间轮换。
func test_with_files_sea_skips_missing_candidate() -> void:
	var player: MusicPlayer = _fixture(true)
	var events: EventBus = _bind(player)
	var seen: Dictionary = {}
	for visit: int in 4:
		events.emit(&"app.phase_changed", {"phase": GameFlow.Phase.SEA})
		events.emit(&"audio.music", {"track": 4})
		await _settle()
		seen[str(player._track.get("file", ""))] = true
		# 进港再出港：协议对同号请求不重放，中间换一首才算新场景。
		events.emit(&"app.phase_changed", {"phase": GameFlow.Phase.PORT})
		events.emit(&"audio.music", {"track": 10, "port_id": 0})
		await _settle()
	assert_eq(seen.keys().size(), 2)
	assert_true(seen.has(SEA_FILE) and seen.has(TAILWIND_FILE), "原曲与 tailwind 轮换：%s" % [seen])
	assert_true(player._warned.is_empty())
	player.stop()


## 无文件：候选表列了 ORIG:* 但索引里没有这些行、目录里没有曲子 → 永远只放原曲，不报警。
func test_without_files_always_original_and_silent() -> void:
	var player: MusicPlayer = _fixture(false)
	var events: EventBus = _bind(player)
	for visit: int in 5:
		events.emit(&"app.phase_changed", {"phase": GameFlow.Phase.PORT})
		events.emit(&"audio.music", {"track": 10, "port_id": 98})
		await _settle()
		assert_eq(str(player._track.get("file", "")), PORT_FILE, "第 %d 次只放原曲" % visit)
		assert_true(player.stream_player.playing)
	assert_true(player._warned.is_empty(), "缺新曲不报警：%s" % [player._warned])
	player.stop()


## 无候选表（main 上数据还没重建时）：照旧放原曲。
func test_without_pool_plays_original() -> void:
	var player: MusicPlayer = _fixture(true, false)
	var events: EventBus = _bind(player)
	events.emit(&"audio.music", {"track": 10, "port_id": 0})
	await _settle()
	assert_eq(str(player._track.get("file", "")), PORT_FILE)
	assert_true(player._warned.is_empty())
	player.stop()


func _bind(player: MusicPlayer) -> EventBus:
	var events: EventBus = EventBus.new()
	player.bind_events(events)
	player.region_probe = func(port_id: int) -> int: return REGIONS.get(port_id, -1)
	player.protocol.enabled = true
	player.choice_rng.seed = 20261122
	return events


## 请求经协议后要等渐停（0.30 秒）结束才换曲。
func _settle() -> void:
	await wait_seconds(0.45)


## with_files：是否把 ORIG 曲子写进目录、索引与清单；with_pool：是否带候选表。
func _fixture(with_files: bool, with_pool: bool = true) -> MusicPlayer:
	_clear(ROOT)
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("music/remaster"))
	var payload: PackedByteArray = PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg")
	var oggs: Array[String] = [PORT_FILE, SEA_FILE]
	if with_files:
		oggs.append_array([MARKET_FILE, TAILWIND_FILE, CHINA_FILE, JAPAN_FILE])
	for relative: String in oggs:
		var file: FileAccess = FileAccess.open(ROOT.path_join(relative), FileAccess.WRITE)
		file.store_buffer(payload)
		file.close()
	var loop: Dictionary = {
		"frames": 24000, "loop_available": true, "loop_start_frame": 4800, "loop_end_frame": 24000
	}
	_write(
		ROOT.path_join("music/index.json"),
		{
			"requests":
			[
				{"request_id": 4, "resource_row": 1},
				{"request_id": 10, "resource_row": 0},
				{"request_id": 14, "resource_row": 0},
			],
			"tracks":
			[
				{"file": "music/track_00.ogg", "remaster": loop.merged({"file": PORT_FILE})},
				{"file": "music/track_01.ogg", "remaster": loop.merged({"file": SEA_FILE})},
			]
		}
	)
	var rows: Array = [
		loop.merged({"id": "MOD01:DOS-CH:D2.MML:ROW:0", "file": "track_00.ogg"}),
		loop.merged({"id": "MOD01:DOS-CH:D2.MML:ROW:1", "file": "track_01.ogg"}),
	]
	if with_files:
		for name: String in ["port_market", "sea_tailwind", "city_china", "city_japan"]:
			rows.append(loop.merged({"id": "ORIG:" + name, "file": "orig_%s.ogg" % name}))
	_write(ROOT.path_join("music/remaster/index.json"), {"tracks": rows})
	var listed: Array[String] = ["music/index.json", "music/remaster/index.json"]
	listed.append_array(oggs)
	if with_pool:
		_write(ROOT.path_join(MusicPlayer.POOL_INDEX), POOL)
		listed.append(MusicPlayer.POOL_INDEX)
	var files: Array = []
	for relative: String in listed:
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


func _clear(path: String) -> void:
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		return
	for child: String in dir.get_directories():
		_clear(path.path_join(child))
	for file: String in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(path)
