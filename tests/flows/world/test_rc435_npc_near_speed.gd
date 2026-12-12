# 验收：无（RC-435 回归：NPC 舰队进玩家近窗后航速不能为 0；研究合同 DOS-EN 1FF3A 用提督航海等级与航术）
# 读 RC19 若昂 5.6 原海峡待机档（1530/11/28，玩家登陆待机于 1941,589，1060/1061 停在 1966,615），
# 逐 tick 跑 NpcFlow.near，看近窗内舰队航速与位移。需要真实内容：服务器 rgut 设 NEWKOUKAI2_DATA。
extends GutTest

const SAVE: String = "res://tests/fixtures/saves/rc435_strait_wait_1128.json"

var ctx: FlowContext
var world: WorldService


func before_each() -> void:
	ctx = null
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		return
	var data: GameData = GameData.load_from(directory)
	if data == null:
		return
	var document: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	var saved: Dictionary = document["state"]
	var state: GameState = GameState.from_dict(saved)
	var events: EventBus = EventBus.new()
	ctx = FlowContext.new(
		state, data, FacilityInteraction.new(), events, Services.for_state(state, data, events)
	)
	world = ctx.services.world as WorldService
	Diagnostics.clear()


func fleet(uid: int) -> Fleet:
	return ctx.state.fleet(uid)


func at(target: Fleet) -> String:
	return "%d,%d" % [target.world_x, target.world_y]


func warned(code: StringName) -> bool:
	for row: Dictionary in Diagnostics.history():
		if row.get("code") == code:
			return true
	return false


func test_story_fleet_moves_inside_near_window() -> void:
	if ctx == null:
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	var player: Fleet = ctx.state.player_fleet()
	var martinez: Fleet = fleet(1060)
	var area: Rect2i = NpcRules.window(NpcRules.position(player))
	assert_true(area.has_point(NpcRules.position(martinez)), "1060 在玩家近窗内")
	var speed: int = NpcFlow.speed(world, martinez)
	gut.p("RC435 1060 speed=%d at=%s player=%s" % [speed, at(martinez), at(player)])
	gut.p(
		(
			"RC435 1061 speed=%d knots1060=%d"
			% [NpcFlow.speed(world, fleet(1061)), SeaScoutRules.knots(speed)]
		)
	)
	var start: Vector2i = NpcRules.position(martinez)
	var reached: int = -1
	for tick: int in 2000:
		var result: FlowResult = await NpcFlow.near(ctx, world)
		if result.kind != FlowResult.Kind.OK or result.data.has("battle_result"):
			reached = tick
			break
		if NpcRules.position(martinez) == NpcRules.position(player):
			reached = tick
			break
		if tick % 100 == 0:
			gut.p("RC435 tick=%d 1060=%s 1061=%s" % [tick, at(martinez), at(fleet(1061))])
	gut.p(
		(
			"RC435 end 1060=%s reached_tick=%d warned=%s"
			% [at(martinez), reached, warned(&"world.npc_ship_reference_missing")]
		)
	)
	assert_ne(NpcRules.position(martinez), start, "近窗内 1060 应有位移")
	assert_gt(speed, 0, "近窗内 1060 航速应大于 0")


func test_ordinary_fleet_moves_inside_near_window() -> void:
	if ctx == null:
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	var player: Fleet = ctx.state.player_fleet()
	var merchant: Fleet = null
	for candidate: Fleet in ctx.state.fleets:
		if (
			candidate.slot >= 1
			and candidate.slot < 60
			and candidate.status_condition_0
			and not candidate.status_condition_4
			and candidate.objective in [0, 1, 2, 3]
		):
			merchant = candidate
			break
	assert_not_null(merchant)
	# 构造：把一支普通舰队放到 1060 所在的海面格（近窗内、可通行），目的地设为玩家位置。
	merchant.world_x = 1966
	merchant.world_y = 615
	NpcMissionRules.set_destination(merchant, NpcRules.position(player))
	var speed: int = NpcFlow.speed(world, merchant)
	gut.p("RC435 merchant uid=%d slot=%d speed=%d" % [merchant.uid, merchant.slot, speed])
	var start: Vector2i = NpcRules.position(merchant)
	for tick: int in 300:
		await NpcFlow.near(ctx, world)
	gut.p("RC435 merchant end=%s" % at(merchant))
	assert_ne(NpcRules.position(merchant), start, "近窗内普通舰队应有位移")
	assert_gt(speed, 0, "近窗内普通舰队航速应大于 0")


## 锡拉库萨 8/13 疑点：近窗航速为 0 时 61 号如何接战——玩家自己开到它所在格，近处遭遇按同格判定，
## 由 NPC 一方发起（encounter_target near：位置相等即返回玩家）。
func test_player_entering_fleet_tile_triggers_enemy_encounter() -> void:
	if ctx == null:
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	var player: Fleet = ctx.state.player_fleet()
	var scott: Fleet = fleet(1061)
	assert_null(NpcRules.encounter_target(ctx.state, scott, false, ctx.data), "不同格不遭遇")
	player.world_x = scott.world_x
	player.world_y = scott.world_y
	assert_eq(NpcRules.encounter_target(ctx.state, scott, false, ctx.data), player, "同格即遭遇")
