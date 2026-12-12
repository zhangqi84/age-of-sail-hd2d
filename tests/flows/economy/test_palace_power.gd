# 需求：REQ-M06-BANK   验收：ACC-M06-BANK
# 中文2F0B1/2F1E7：王宫势力状况按地域列本国普通港，再给收益或航路中断。
extends GutTest

var _input: ScriptedInteraction


func _context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.persons[0].nation_id = 0
	for location: PortLocation in state.port_locations:
		location.nation_id = 7
		location.selected = false
	for port: PortState in state.ports:
		port.geography_id = 7
		port.industry = 0
		port.commerce = 0
	state.port_locations[0].nation_id = 0
	_input = ScriptedInteraction.new(answers, fail_test)
	var events: EventBus = EventBus.new()
	return FlowContext.new(state, data, _input, events, Services.for_state(state, data, events))


## 按港序取前count个普通港（跳过0号王宫港），设为本国、指定地域。
func _own(ctx: FlowContext, region: int, count: int, industry: int, commerce: int) -> Array[int]:
	var ids: Array[int] = []
	for location: PortLocation in ctx.state.port_locations:
		var ordinal: int = NationDomain.ordinal(ctx.data, location.id)
		if location.id == 0 or ordinal < 0 or ordinal >= NationDomain.REGULAR_PORTS:
			continue
		if ctx.state.port(location.id).geography_id != 7:
			continue
		location.nation_id = 0
		var port: PortState = ctx.state.port(location.id)
		port.geography_id = region
		port.industry = industry
		port.commerce = commerce
		ids.append(location.id)
		if ids.size() == count:
			break
	return ids


func _income(ctx: FlowContext, region: int) -> int:
	return PalacePowerRules.income(ctx.state, ctx.data, 0, region)


## ACC-M06-BANK-C17
func test_income_threshold_divisor_and_colonial_double() -> void:
	var ctx: FlowContext = _context()
	var ids: Array[int] = _own(ctx, 0, 3, 99, 100)
	assert_eq(PalacePowerRules.ports(ctx.state, ctx.data, 0, 0), ids)
	assert_eq(_income(ctx, 0), PalacePowerRules.BROKEN, "工业合计300才通，299不通")
	ctx.state.port(ids[0]).industry = 102
	assert_eq(_income(ctx, 0), 75, "商业300除以欧洲除数4")
	NationDomain.location(ctx.state, ids[1]).selected = true
	assert_eq(_income(ctx, 0), 100, "bit08殖民港商业计两倍：400/4")
	# 他国港与补给港都不计。
	NationDomain.location(ctx.state, ids[2]).nation_id = 1
	assert_eq(_income(ctx, 0), PalacePowerRules.BROKEN)


## ACC-M06-BANK-C17
func test_east_africa_and_eastern_regions_need_route_chain() -> void:
	var ctx: FlowContext = _context()
	_own(ctx, 3, 1, 300, 20)
	assert_eq(_income(ctx, 3), PalacePowerRules.BROKEN, "东非还需西非或中东之一")
	var middle: Array[int] = _own(ctx, 4, 1, 300, 0)
	assert_eq(_income(ctx, 3), 10, "东非除数2")
	_own(ctx, 6, 1, 300, 30)
	assert_eq(_income(ctx, 6), PalacePowerRules.BROKEN, "东南亚要中东、印度都达标")
	_own(ctx, 5, 1, 300, 0)
	assert_eq(_income(ctx, 6), 30)
	ctx.state.port(middle[0]).industry = 299
	assert_eq(_income(ctx, 6), PalacePowerRules.BROKEN)
	assert_eq(_income(ctx, 3), PalacePowerRules.BROKEN)


## ACC-M06-BANK-C17、ACC-M06-BANK-C28
func test_region_pages_seven_rows_then_income_and_returns_to_list() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:0000315B"},
			{"expect": "palace.grant", "choose": 0},
			{"expect": "palace.power", "choose": 0},
			{"expect": "palace.power.ports", "choose": 0},
			{"expect": "palace.power.ports", "choose": 0},
			{"expect": "show_text:ui:world.join2"},
			{"expect": "palace.power", "choose": 2},
			{"expect": "show_text:ui:world.join2"},
			{"expect": "palace.power", "cancelled": true},
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00003183"},
			{"expect": "palace.grant", "cancelled": true},
		]
	)
	var ids: Array[int] = _own(ctx, 0, 8, 40, 100)
	ctx.state.port(ids[0]).support.assign([55, 0, 0, 0, 0, 0])
	await PalaceGrantFlow.run(ctx, 0)
	assert_eq(_input.remaining(), 0)
	var pages: Array[TableMenuSpec] = []
	for menu: MenuSpec in _input.menus:
		if menu.id == &"palace.power.ports":
			pages.append(menu)
	assert_eq(pages.size(), 2)
	assert_eq(pages[0].options.size(), 7)
	assert_eq(pages[1].options.size(), 1)
	var board: PowerBoardSpec = _input.menus[1]
	assert_eq(String(board.summary.id), "dos-zh:MESSAGE.DAT:byte:000064D4", "总数写在势力窗")
	assert_eq(board.columns, [board.summary] as Array[TextRef], "像素皮肤写在地域表头")
	for said: TextRef in _input.texts:
		assert_ne(String(said.id), String(board.summary.id), "对白不再重复总数")
	assert_false(pages[0].selectable)
	assert_eq(String(pages[0].title.id), "dos-zh:MESSAGE.DAT:byte:00003343")
	var row: TextRef = pages[0].cells[0][0]
	assert_eq(String(row.id), "dos-zh:MAIN.EXE:byte:00048576")
	assert_eq(row.args.slice(1), [55, 40, 100])
	var texts: Array[TextRef] = _input.texts
	var income: TextRef = texts[texts.size() - 3]
	var area: TextRef = income.args[0]
	var line: TextRef = income.args[1]
	assert_eq(String(area.id), "dos-zh:MESSAGE.DAT:byte:000032CE")
	assert_eq(String(line.id), "dos-zh:MESSAGE.DAT:byte:000031B2")
	assert_eq(line.args, [200], "工业320达标，商业800/4")
	var none: TextRef = texts[texts.size() - 2]
	var empty: TextRef = none.args[1]
	assert_eq(String(empty.id), "dos-zh:MESSAGE.DAT:byte:00003192", "西非没有本国港")
