# 验收：无（RC-280，RCW-0161：村落赠礼后顶栏食物仍是旧值，打开搜索结果才更新）
# 登陆点的赠礼、搜索伤亡、掠夺伤亡改库存或船员时都要发事件，界面靠事件当场重画顶栏与舰队栏。
extends GutTest

var _seen: Array[StringName] = []


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	data.rows_for_test(&"discoveries")[0]["difficulty"] = 0
	data.rows_for_test(&"discoveries")[0]["category"] = 1
	var state: GameState = GameState.from_dict(data.initial_state())
	state.discoveries[0].excluded = false
	state.discoveries[0].discovered = false
	state.person(0).intuition = 100
	state.person(0).luck = 100
	state.person(0).swordplay = 0
	state.player_fleet().ships[0].crew = 10
	state.inventories[0].food = 40
	var events: EventBus = EventBus.new()
	_seen.clear()
	events.emitted.connect(func(event: GameEvent) -> void: _seen.append(event.type))
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func landing(ctx: FlowContext) -> LandingFlow:
	var world: WorldService = ctx.services.world
	return LandingFlow.new(ctx, world, 0, 1)


func show_answer() -> Dictionary:
	return {"expect": "show_text:ui:world.message"}


## 赠礼扣 20 粮：发库存变更事件。
func test_gift_emits_cargo_changed() -> void:
	var ctx: FlowContext = context(
		[{"expect": "confirm:ui:world.gift_confirm", "choose": 1}, show_answer()]
	)
	await landing(ctx).gift()
	assert_eq(ctx.state.inventories[0].food, 20)
	assert_has(_seen, &"economy.cargo_changed", "赠礼后顶栏收得到通知")


## 搜索遇险（类别 1）减员：发船员变更事件。
func test_search_casualties_emit_crew_changed() -> void:
	var ctx: FlowContext = context(
		[show_answer(), show_answer(), {"expect": "world.discovery_card"}]
	)
	await landing(ctx).search()
	assert_eq(ctx.state.player_fleet().ships[0].crew, 5)
	assert_has(_seen, &"fleet.crew_changed", "伤亡后舰队栏收得到通知")


## 掠夺掷到伤亡（R4=0）：减员同样发事件；分粮取消不改库存。
func test_plunder_casualties_emit_crew_changed() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			show_answer(),
			show_answer(),
			show_answer(),
			{"expect": "world.cargo.ship", "cancelled": true},
			{"expect": "confirm:ui:world.confirm", "choose": 1}
		]
	)
	ctx.rng.main = TestSequenceRng.new([1, 0])
	await landing(ctx).plunder()
	assert_eq(ctx.state.player_fleet().ships[0].crew, 5)
	assert_has(_seen, &"fleet.crew_changed")
