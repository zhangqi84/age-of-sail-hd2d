# 验收：无（交付门槛·帧率与两小时的测量夹具不进 GUT 运行，这里只做编译闸门与统计口径核对）
# tests/perf 下的夹具要带窗口或长时运行，不在全量里跑；本用例保证它们在当前 main 上能编译，
# 并核对 PerfFrameStats 的 1% 低帧、最差帧与掉帧口径。
extends GutTest

const FIXTURES: Array[String] = [
	"res://tests/perf/frame_stats.gd",
	"res://tests/perf/frame_bench.gd",
	"res://tests/perf/sail_driver.gd",
	"res://tests/perf/scene_frame_bench.gd",
	"res://tests/perf/soak_slice.gd",
	"res://tests/perf/soak_routes.gd",
	"res://tests/perf/stage_hitch_probe.gd",
	"res://tests/perf/static_census.gd",
	"res://tests/perf/same_session_cycle.gd",
]


func test_perf_fixtures_compile() -> void:
	for path: String in FIXTURES:
		var script: Script = load(path) as Script
		assert_not_null(script, "%s 能载入" % path)
		if script != null:
			assert_true(script.can_instantiate(), "%s 编译通过" % path)


## 99 帧 16.667 ms 加 1 帧 50 ms：1% 低帧＝最慢 1 帧的 FPS（20），最差 50 ms，掉帧 1%。
func test_one_percent_low_and_worst_frame() -> void:
	var samples: PackedInt64Array = []
	for index: int in 99:
		samples.append(16667)
	samples.append(50000)
	var row: Dictionary = PerfFrameStats.summarize(samples, 16667)
	var frames: int = row["frames"]
	var low: float = row["low_1pct_fps"]
	var worst: float = row["worst_ms"]
	var dropped: float = row["dropped_pct"]
	var mean: float = row["mean_fps"]
	assert_eq(frames, 100)
	assert_almost_eq(low, 20.0, 0.01, "最慢 1% 帧的平均 FPS")
	assert_almost_eq(worst, 50.0, 0.001)
	assert_almost_eq(dropped, 1.0, 0.001, "只有 50 ms 那帧超过 1.5 个刷新周期")
	assert_almost_eq(mean, 100.0 / (99 * 0.016667 + 0.05), 0.01)


## 200 帧时 1% 是 2 帧：两帧 25 ms 与 50 ms 的平均 FPS＝2 / 0.075。
func test_one_percent_low_averages_slowest_frames() -> void:
	var samples: PackedInt64Array = [25000, 50000]
	for index: int in 198:
		samples.append(16667)
	var row: Dictionary = PerfFrameStats.summarize(samples, 16667)
	var low: float = row["low_1pct_fps"]
	assert_almost_eq(low, 2.0 / 0.075, 0.01)
	var empty: int = PerfFrameStats.summarize(PackedInt64Array(), 16667)["frames"]
	assert_eq(empty, 0)


## RC-367：海上夹具的船必须真的在走（开局主角没有船，直接放到海上航速为 -1）。
func test_sail_driver_really_moves() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	var data: GameData = GameData.load_from(directory)
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	var state: GameState = session.ctx.state
	var port: PortDef = data.port(0)
	state.player_fleet().world_x = port.world_x
	state.player_fleet().world_y = port.world_y
	state.world.current_port_id = -1
	var driver: PerfSailDriver = PerfSailDriver.new()
	driver.setup(session)
	assert_gt(driver.speed(), 0, "航速为正")
	for step: int in 50:
		driver.tick(step * PerfSailDriver.STEP_USEC)
	assert_eq(driver.steps(), 50, "到点就走一步")
	gut.p(
		(
			"航速 %d 换格 %d 受阻 %d 航向 %d 风 %d"
			% [
				driver.speed(),
				driver.moved_cells(),
				driver.blocked(),
				state.player_fleet().heading,
				state.voyage.wind_direction
			]
		)
	)
	assert_gt(driver.moved_cells(), 0, "10 秒内至少换过一格")
