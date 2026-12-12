# 需求：REQ-M09-VM、REQ-M10-RESULT   验收：ACC-M09-VM
# RC-200 补测：剧情舰队命令 D1 在自然游玩中会不会卡剧情（需 NEWKOUKAI2_DATA）。
# 若昂 5.5、卡塔琳娜 7.6、阿尔 2.2 的海战前钩子都对 40h 未置的舰队执行 D1，要靠调度游标 C2EA。
# 敌方主动开战时游标是对手舰队槽，能推进；玩家主动开战原版游标为 70（未定义），现代按对手舰队槽兜底。
extends GutTest

const CASES: Array = [
	["snr1", 0, "dos-zh:SNR1.DAT:instruction:000035F2", 5, 5],
	["snr2", 1, "dos-zh:SNR2.DAT:instruction:00002AB7", 7, 6],
	["snr6", 5, "dos-zh:SNR6.DAT:instruction:00001396", 2, 2],
]
## 15 号舰队提督（原版人物 19）：三段钩子都先判对手舰队槽在 15..19。
const OPPONENT_SLOT: int = 15


func _run(data: GameData, service: StoryService, row: Array, slot: int) -> Dictionary:
	var state: GameState = GameState.from_dict(data.initial_state())
	var hero: int = row[1]
	state.player.hero_id = hero
	var chapter: int = row[3]
	var section: int = row[4]
	state.story.personal_phase = chapter | (section << 8)
	var opponent: Fleet = null
	for fleet: Fleet in state.fleets:
		if fleet.slot == OPPONENT_SLOT:
			opponent = fleet
	for scope: String in ["personal", "public"]:
		StoryVars.new(state.story, scope).write("v60", opponent.admiral_id)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		FacilityInteraction.new(),
		events,
		Services.for_state(state, data, events, service)
	)
	var world: WorldService = ctx.services.world as WorldService
	world.dispatch_slot = -1
	var assumed: bool = world.assume_dispatch_slot(slot)
	var body: Dictionary = {}
	var entry: Dictionary = {}
	for descriptor: Dictionary in service.scripts:
		var candidate: Dictionary = descriptor["script"]
		if candidate["script"] == row[0]:
			body = candidate
	for candidate: Dictionary in body["entries"]:
		if candidate["start"] == row[2]:
			entry = candidate
	var result: FlowResult = await service.runner.run(ctx, body, entry)
	world.release_dispatch_slot(slot, assumed)
	return {
		"kind": result.kind, "section": state.story.personal_phase >> 8, "slot": world.dispatch_slot
	}


func test_battle_hook_d1_advances_when_cursor_is_the_opponent() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		pending("本机转换内容未配置")
		return
	var data: GameData = GameData.load_from(root)
	var service: StoryService = StoryCatalog.load_from(root, data)
	for row: Array in CASES:
		var script: String = row[0]
		var section: int = row[4]
		var unknown: Dictionary = await _run(data, service, row, -1)
		var unknown_kind: int = unknown["kind"]
		var unknown_section: int = unknown["section"]
		assert_eq(unknown_kind, FlowResult.Kind.CANCELLED, "%s：游标未知时 D1 取消" % script)
		assert_eq(unknown_section, section, "%s：章节停住" % script)
		var assumed: Dictionary = await _run(data, service, row, OPPONENT_SLOT)
		var kind: int = assumed["kind"]
		var advanced: int = assumed["section"]
		var slot: int = assumed["slot"]
		assert_eq(kind, FlowResult.Kind.OK, "%s：按对手舰队槽兜底" % script)
		assert_eq(advanced, section + 1, "%s：推进到下一节" % script)
		assert_eq(slot, -1, "%s：战后复位" % script)


func test_assume_only_fills_unknown_cursor_and_releases_own_value() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	var world: WorldService = services.world as WorldService
	world.dispatch_slot = 12
	assert_false(world.assume_dispatch_slot(15), "已有游标沿用，不覆盖")
	world.release_dispatch_slot(15, false)
	assert_eq(world.dispatch_slot, 12)
	world.dispatch_slot = -1
	assert_true(world.assume_dispatch_slot(15))
	assert_eq(world.dispatch_slot, 15)
	world.release_dispatch_slot(15, true)
	assert_eq(world.dispatch_slot, -1)
