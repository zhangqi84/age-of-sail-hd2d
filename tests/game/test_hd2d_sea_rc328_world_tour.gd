# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-328（审计 HD2D-10）：海上 V4 全世界验收没做——沿世界四角与三段接缝航行、区块加载数上限。
# 用正式区块数据（res://content/art/hd2d/sea/chunks）在无头下驱动地形焦点：
# - 四角：直接跳到世界四个角（读档、进出港的情形），等焦点画得出来；
# - 三段接缝：在北、中、南三个纬度以每秒 SAIL_CELLS 格的速度连续横穿大西洋接缝（x = 2160 / 0）。
# 全程每帧核：已载区块数不超过常驻数加一（换块时先载后卸，最多多一块）；没有判成缺块的区块；
# 每段结束后焦点在限时内画得出来。航行中焦点画不出来（会盖载入遮罩）的帧数打日志，不设门槛（速度是实际的数倍）。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")
const READY_WAIT_S: float = 20.0
## 连续航行速度（格/秒）：实际航行每 0.2 秒一格（5 格/秒），这里取两倍多，压一压预载。
const SAIL_CELLS: float = 12.0
const W: float = 2160.0
const H: float = 1080.0
const CORNERS: Array[Vector2] = [
	Vector2(12, 10), Vector2(W - 12, 10), Vector2(12, H - 10), Vector2(W - 12, H - 10)
]
## 横穿接缝的三段：[纬度, 起点 x, 终点 x]（终点超过 W 表示越过接缝，地形按 posmod 环绕）。
const SEAMS: Array[Vector3] = [
	Vector3(40, W - 80, W + 80), Vector3(540, W + 80, W - 80), Vector3(1040, W - 80, W + 80)
]

var _view: Hd2dSeaView
var _stage: Node3D
var _max_ready: int = 0
var _exposed: int = 0
var _frames: int = 0


func _enter() -> bool:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	_stage = HD2D_SEA.instantiate()
	add_child_autofree(_stage)
	_view = _stage.get_node("View")
	_view.configure(session, ArtResolver.new(), 1000.0)
	_view.enter(session.ctx.state)
	if not _view.ground.is_streaming():
		pending("没有正式区块数据，不测区块载入")
		return false
	return true


func _terrain() -> Hd2dSeaTerrain:
	return _view.ground.terrain


## 每帧记录：已载区块数、焦点是否画得出来，并核没有缺块。
func _sample(point: Vector2) -> void:
	var terrain: Hd2dSeaTerrain = _terrain()
	_max_ready = maxi(_max_ready, terrain.loaded_chunks())
	_frames += 1
	var cell: Vector2i = Vector2i(int(posmod(point.x, W)), int(point.y))
	if not terrain.is_ready_at(cell):
		_exposed += 1


func _wait_ready(point: Vector2, label: String) -> void:
	var cell: Vector2i = Vector2i(int(posmod(point.x, W)), int(point.y))
	var deadline: int = Time.get_ticks_msec() + int(READY_WAIT_S * 1000.0)
	while not _terrain().is_ready_at(cell) and Time.get_ticks_msec() < deadline:
		_view.ground.follow(cell, point, Vector2.ZERO)
		await wait_process_frames(1)
		_sample(point)
	assert_true(_terrain().is_ready_at(cell), "%s：%s 在 %d 秒内画得出来" % [label, cell, READY_WAIT_S])


func _sail(from: Vector2, to: Vector2, label: String) -> void:
	var heading: Vector2 = (to - from).normalized()
	var point: Vector2 = from
	var last: int = Time.get_ticks_msec()
	await _wait_ready(from, label + " 起点")
	while point.distance_to(to) > 0.5:
		var now: int = Time.get_ticks_msec()
		var step: float = SAIL_CELLS * (now - last) / 1000.0
		last = now
		point = point.move_toward(to, step)
		var cell: Vector2i = Vector2i(int(posmod(point.x, W)), int(point.y))
		_view.ground.follow(cell, point, heading)
		await wait_process_frames(1)
		_sample(point)
	await _wait_ready(to, label + " 终点")


func _check(tier: int) -> void:
	var resident: int = Hd2dSeaQuality.RESIDENT[tier]
	assert_lte(
		_max_ready, resident + 1, "档位 %d：已载区块最多 %d 块（常驻 %d + 换块 1）" % [tier, _max_ready, resident]
	)
	var missing: Array = []
	for key: Vector2i in _terrain()._chunks:
		if _terrain()._chunks[key]["state"] == "missing":
			missing.append(key)
	assert_eq(missing, [], "没有判成缺块的区块")
	gut.p(
		(
			"NK2_SEA_TOUR tier=%d max_ready=%d resident=%d exposed=%d frames=%d"
			% [tier, _max_ready, resident, _exposed, _frames]
		)
	)


func _tour(tier: int) -> void:
	if not _enter():
		return
	_view.ground.set_tier(tier)
	for index: int in CORNERS.size():
		await _wait_ready(CORNERS[index], "四角 %d" % index)
	for seam: Vector3 in SEAMS:
		await _sail(Vector2(seam.y, seam.x), Vector2(seam.z, seam.x), "接缝纬度 %d" % int(seam.x))
	_check(tier)
	_view.leave()


func test_world_tour_low_tier() -> void:
	await _tour(Hd2dSeaQuality.LOW)


func test_world_tour_high_tier() -> void:
	await _tour(Hd2dSeaQuality.HIGH)
