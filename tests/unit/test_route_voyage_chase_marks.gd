# 验收：无（推进器回归：上一步拦截留下的“追不上”标记不得带进下一步普通去港，12-08 catalina 第 37 步误报）
# l2-jia10：第 36 步拦截途中判了一次追不上，随后海战先打上，标记没清；第 37 步普通去港改港补给一次就被当成
# “在 59、58 号港之间来回”判失败。普通去港开始时必须清掉标记与改港记录；拦截途中的驶近（_chasing_slot >= 0）不清。
extends GutTest


func _voyage(port: int) -> RouteVoyage:
	var state: GameState = GameState.new()
	state.world = WorldState.new()
	state.world.current_port_id = port
	var ctx: FlowContext = FlowContext.new(state, null, null, EventBus.new(), Services.new())
	var voyage: RouteVoyage = RouteVoyage.new()
	voyage.ctx_provider = func() -> FlowContext: return ctx
	return voyage


func test_plain_port_voyage_clears_stale_out_of_range() -> void:
	var voyage: RouteVoyage = _voyage(58)
	voyage.set("_out_of_range", true)
	var marks: Array[Vector2i] = [Vector2i(58, 62), Vector2i(62, 58)]
	voyage.set("_bounces", marks)
	var result: FlowResult = await voyage.go_port(58)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var stale: bool = voyage.get("_out_of_range")
	assert_false(stale, "普通去港清掉上一步的追不上标记")
	var bounces: Array[Vector2i] = voyage.get("_bounces")
	assert_true(bounces.is_empty(), "改港记录也清掉")


func test_approach_inside_intercept_keeps_marks() -> void:
	var voyage: RouteVoyage = _voyage(58)
	voyage.set("_chasing_slot", 3)
	voyage.set("_out_of_range", true)
	await voyage.go_port(58)
	var kept: bool = voyage.get("_out_of_range")
	assert_true(kept, "拦截途中的分段驶近不清标记")
