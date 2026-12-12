# K13 AP-1：未实现服务保留 null；随各领域接入改为具体类型。
class_name Services
extends RefCounted
var calendar: CalendarService
var city: CityService
var voyage: VoyageService
var economy: EconomyService
var fleet: FleetService
var world: RefCounted
var story: StoryService
var combat: RefCounted
# #107：弱引用避免会话→服务→回调形成引用环。
var application_session: WeakRef


## K13创建/读档成功采用状态时重建；尚未实现服务保持null。
static func for_state(
	state: GameState, data: GameData, events: EventBus, story_service: StoryService = null
) -> Services:
	var result: Services = Services.new()
	result.calendar = CalendarService.new(state)
	result.city = CityService.new()
	result.economy = EconomyService.new(state, data, events)
	result.fleet = FleetService.new(state, data, events)
	result.voyage = VoyageService.new(state, data, events)
	result.world = WorldService.new(state, data, events)
	(result.world as WorldService).bind_domain_writers(result.fleet, result.economy)
	result.story = story_service
	if story_service != null:
		story_service.bind_state(state)
	result.combat = CombatService.new()
	return result


## selector6只读查询门：具体战斗服务的装配与类型识别留在应用层。
func get_duel_balance(ctx: FlowContext) -> int:
	if combat is CombatService:
		return (combat as CombatService).get_duel_balance(ctx)
	Diagnostics.warn(&"story.duel_unwired")
	return 0


func run_sea_options() -> FlowResult:
	if application_session == null:
		Diagnostics.warn(&"app.sea_options_unwired")
		return FlowResult.make()
	var session: GameSession = application_session.get_ref()
	if session == null:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	return await SeaOptionsFlow.run(session)
