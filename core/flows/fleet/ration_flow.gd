# #317 中文25AAF：港内MENU28第4项粮食分配。水与粮食消耗比例各一行，
# 四个按钮每次±1，范围0..100；FF退出。不抽随机、不推进时间。
# RC-276 / DEC-MODERNIZE：另可直接设到某个值（滑条、预设档 50%、100%），回答为 SET_WATER/SET_FOOD 加目标值；
# 范围与写入口径不变，越界的目标值夹回 0..100。
class_name RationFlow
extends RefCounted

enum Key { WATER_DOWN, WATER_UP, FOOD_DOWN, FOOD_UP }

## 直接设值的回答：基数加目标百分比（0..100）。
const SET_WATER: int = 1000
const SET_FOOD: int = 2000
## 预设档：半量、正常。
const PRESETS: Array[int] = [50, 100]

## DS:A99F“水”、DS:A9A2“粮食”、DS:A9A7/A9AD“%3d%%”。
const WATER_LABEL: StringName = &"dos-zh:MAIN.EXE:byte:00047CEF"
const FOOD_LABEL: StringName = &"dos-zh:MAIN.EXE:byte:00047CF2"
const WATER_FORMAT: StringName = &"dos-zh:MAIN.EXE:byte:00047CF7"
const FOOD_FORMAT: StringName = &"dos-zh:MAIN.EXE:byte:00047CFD"
const TITLE_OFFSET: int = 0x432


static func run(ctx: FlowContext) -> FlowResult:
	var owner: GameState = ctx.state
	var fleet: FleetService = ctx.services.fleet
	if SupplyRules.active(owner).is_empty():
		return FlowResult.make()
	var start: Vector2i = Vector2i(owner.party.water_percent, owner.party.food_percent)
	while ctx.state == owner:
		var answer: Choice = await ctx.ui.choose(panel(owner))
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled or answer.value == 255:
			# A2 城市 13：收起时有改动出结果短讯“粮食分配：淡水 80%、粮食 100%”（只读事件，不改规则）。
			var now: Vector2i = Vector2i(owner.party.water_percent, owner.party.food_percent)
			if now != start:
				ctx.events.emit(&"fleet.rations_set", {"water": now.x, "food": now.y})
			return FlowResult.make()
		var water: int = owner.party.water_percent
		var food: int = owner.party.food_percent
		match answer.value:
			Key.WATER_DOWN:
				if water > 0:
					water -= 1
			Key.WATER_UP:
				if water < 100:
					water += 1
			Key.FOOD_DOWN:
				if food > 0:
					food -= 1
			Key.FOOD_UP:
				if food < 100:
					food += 1
			_:
				if answer.value >= SET_FOOD and answer.value <= SET_FOOD + 100:
					food = answer.value - SET_FOOD
				elif answer.value >= SET_WATER and answer.value <= SET_WATER + 100:
					water = answer.value - SET_WATER
		if water != owner.party.water_percent or food != owner.party.food_percent:
			fleet.set_rations(water, food)
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


static func panel(state: GameState) -> InfoPanelSpec:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"city.sidebar.rations"
	spec.title = InformationText.menu(TITLE_OFFSET)
	# #698：minus / plus 是这一行加减按钮回答的选项值；界面据此画成“− 数值 +”一行。
	spec.fields.assign(
		[
			{
				"label": TextRef.of(WATER_LABEL),
				"value": TextRef.of(WATER_FORMAT, [state.party.water_percent]),
				"minus": Key.WATER_DOWN,
				"plus": Key.WATER_UP,
				"set": SET_WATER,
				"current": state.party.water_percent,
				"presets": PRESETS,
				"format": WATER_FORMAT
			},
			{
				"label": TextRef.of(FOOD_LABEL),
				"value": TextRef.of(FOOD_FORMAT, [state.party.food_percent]),
				"minus": Key.FOOD_DOWN,
				"plus": Key.FOOD_UP,
				"set": SET_FOOD,
				"current": state.party.food_percent,
				"presets": PRESETS,
				"format": FOOD_FORMAT
			}
		]
	)
	# RC-063：四个按钮写明调哪一项（“水减少”“粮食增加”），不再是两组同名的“减少 / 增加”。
	spec.options.assign(
		[
			MenuOption.make(Key.WATER_DOWN, _adjust(WATER_LABEL, "modern.decrease")),
			MenuOption.make(Key.WATER_UP, _adjust(WATER_LABEL, "modern.increase")),
			MenuOption.make(Key.FOOD_DOWN, _adjust(FOOD_LABEL, "modern.decrease")),
			MenuOption.make(Key.FOOD_UP, _adjust(FOOD_LABEL, "modern.increase"))
		]
	)
	return spec


static func _adjust(item: StringName, step: String) -> TextRef:
	return TextRef.ui("rations.adjust", [TextRef.of(item), TextRef.ui(step)])
