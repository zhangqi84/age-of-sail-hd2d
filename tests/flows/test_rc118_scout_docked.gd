# 验收：无（RC-118 RCW-0209：停港船与港口同格，点中船就查那一艘；只换选格作答的取舍，不改侦察数值与随机）。
extends GutTest

var data: GameData


func before_each() -> void:
	data = GameData.load_from(SyntheticData.write_package())
	var raw: PackedByteArray = []
	raw.resize(100 * 100)
	data._world_map = WorldMapDef.new(100, 100, raw)


## 选格作答点中了那艘船（text 带 MapPickSpec.FLEET 加 uid）就直接查它，不先报港名；
## 只点格（港名牌、空处）照旧报港名。
func test_clicked_docked_fleet_on_port_cell_is_scouted() -> void:
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	var location: PortLocation = state.port_locations[0]
	location.known = true
	var definition: PortDef = data.port(location.id)
	var port: Vector2i = Vector2i(definition.world_x, definition.world_y)
	var hero: Fleet = state.player_fleet()
	hero.world_x = port.x - 2
	hero.world_y = port.y
	var docked: Fleet = Fleet.from_dict(hero.to_dict())
	docked.uid = state.alloc_uid()
	docked.slot = 15
	docked.admiral_id = 1
	docked.world_x = port.x
	docked.world_y = port.y
	docked.status_condition_0 = true
	docked.status_condition_4 = true
	docked.ships = []
	state.fleets.append(docked)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)
	var origin: Vector2i = SeaScoutFlow._origin(ctx)
	var value: int = (port.y - origin.y) * SeaScoutRules.WINDOW + port.x - origin.x
	var named: TextRef = InformationText.main(SeaScoutFlow.PORT, [])
	var interaction: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	(
		interaction
		. _answers
		. assign(
			[
				{"expect": "pick_on_map:voyage.scout", "choose": value},
				{"expect": "show_text:" + String(named.id)},
				{
					"expect": "pick_on_map:voyage.scout",
					"choose": value,
					"text": MapPickSpec.FLEET + str(docked.uid)
				},
			]
		)
	)
	var found: Fleet = await SeaScoutFlow.pick(ctx)
	assert_eq(found, docked, "点中停港船就查那一艘")
	assert_eq(interaction.remaining(), 0, "只点格时先报港名")
