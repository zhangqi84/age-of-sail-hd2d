# 需求：REQ-M10-INIT   验收：ACC-M10-INIT
# #80评审4：援军选中序与等待先于全部初始化随机；替换上下文不能继续。
extends GutTest


class CapturingInteraction:
	extends ScriptedInteraction
	var context: FlowContext
	var texts_seen: Array[TextRef] = []
	var draw_counts: Array[int] = []
	var replace: bool = false

	func show_text(ref: TextRef) -> Choice:
		texts_seen.append(ref)
		draw_counts.append(context.rng.main.trace().size())
		if replace:
			context.state = GameState.new()
		return Choice.new()


## ACC-M10-INIT-C19、ACC-M10-INIT-C20、ACC-M10-INIT-C27
func test_support_wait_preserves_selection_order_and_nested_names() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var interaction: CapturingInteraction = CapturingInteraction.new([], fail_test)
	interaction.context = session.ctx
	session.ctx.ui = UiPort.new(interaction, session.ctx.rng)
	session.ctx.rng.main.set_trace(true)
	var notices: Array[Vector2i] = [
		Vector2i(1, session.battle.sides[1].fleet_uid),
		Vector2i(0, session.battle.sides[0].fleet_uid)
	]
	var result: FlowResult = await BattleSupportFlow.announce(session.ctx, notices)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(interaction.texts_seen[0].id, CombatText.message(779).id)
	assert_eq(interaction.texts_seen[1].id, CombatText.message(780).id)
	var first: TextRef = interaction.texts_seen[0].args[0]
	var last: TextRef = interaction.texts_seen[0].args[1]
	assert_eq(first.id, StringName(session.state.person(1).first_name_text_id))
	assert_eq(last.id, StringName(session.state.person(1).last_name_text_id))
	assert_eq(interaction.draw_counts, [0, 0])
	assert_eq(session.ctx.rng.main.trace().size(), 0, "中文199AB等键零随机")
	interaction.context = null


## ACC-M10-INIT-C19
func test_service_support_wait_precedes_initialization_and_replacement_stops_build() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	for fleet: Fleet in session.state.fleets:
		fleet.status_condition_0 = false
	var ally: Fleet = Fleet.from_dict(session.state.player_fleet().to_dict())
	ally.uid = session.state.alloc_uid()
	ally.slot = 5
	ally.admiral_id = 2
	ally.status_condition_0 = true
	ally.status_condition_4 = false
	session.state.fleets.append(ally)
	session.state.person(2).fleet_uid = ally.uid
	session.state.person(2).fleet_link = Person.FleetLink.FLEET
	session.state.person(session.state.player.hero_id).nation_id = 0
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = session.state.player_fleet().uid
	setup.defender_fleet_uid = session.battle.sides[1].fleet_uid
	setup.terrain_samples.resize(36)
	var before: PackedByteArray = setup.terrain_samples.duplicate()
	var interaction: CapturingInteraction = CapturingInteraction.new([], fail_test)
	interaction.context = session.ctx
	interaction.replace = true
	session.ctx.ui = UiPort.new(interaction, session.ctx.rng)
	session.ctx.rng.main.set_trace(true)
	var service: CombatService = session.services.combat as CombatService
	var result: BattleOutcome = await service.run_battle(session.ctx, setup)
	assert_eq(result.flow_result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(interaction.draw_counts, [0])
	assert_eq(setup.terrain_samples, before)
	assert_null(service.get_battle_state())
	interaction.context = null
