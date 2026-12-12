# K13 AP-2：中文1C3A2模板重建；会话种子跨标题延续，读档采用保存种子。
class_name GameSession
extends RefCounted

var ctx: FlowContext
var interaction: Interaction
var data: GameData
var events: EventBus
var content_directory: String
var supports_quit: bool = true
var sea_input_ready: bool = true
var phase: int = 0
## RC-441：本进程里提交新游戏的次数（NewGameFlow.commit 加一）。标题模板态与新开的一局是同一个
## GameState 实例，界面靠它分辨“换了一局”。只存在内存里，不进存档，不参与规则。
var games_started: int = 0
var session_rng: RngSet
var clock: Callable
var timestamp_clock: Callable
## A2 城市帧 16：存档缩略图来源（表现层注入，无参，返回 PNG 字节，可为空）；没注入或无头运行时不写缩略图。
var thumbnail_provider: Callable
var music_can_toggle: Callable
# DEC-SFX：组合根提供的纯表现等待，采用新档后继续绑定。
var sfx_wait: Callable
var combat_presentation: Callable
# #164/6230969507：组合根装配；空值保留逐文本无头回退。
var ending_presenter: Callable
var elapsed_seconds: int = 0
var save_store: SaveStore
var resume_point: StringName = &"port"
## C1：刚采用的终局存档标记；GameFlow消费后清空，不进入游戏阶段。
var ending_resume: Dictionary = {}
## A4 结-13：下次进标题画面时要出的一张短讯（结局前存过档的主线、爵位到顶结局）；TitleFlow 发出后清空。
var title_notice: TextRef = null
var from_port: int = -1
var manual_save_open: bool = false
# DEC-PLATFORM-SUSPEND：仅组合根报告的逐步等待可写保护档。
var step_input_kind: StringName = &""
## DEC-DUEL-CARDS：单挑规则开关，每次采用状态重建服务时交给 CombatService.duel_rules。
## 默认甲板读招，与组合根一致（RC-475）；按原版轨迹回放的场景与用例置 CombatService.DUEL_CLASSIC。
var duel_rules: StringName = CombatService.DUEL_DECK
## 甲板读招单挑前要不要先走新手引导（组合根按偏好 duel_tutorial_seen 设置），交给 CombatService.deck_tutorial。
var deck_tutorial: bool = false
## 城市操作说明（CityGuide），每次采用状态时交给 FlowContext.city_guide；没有绑定时不说明。
var city_guide: Callable
var suspend_checked: bool = false
var suspend_written: bool = false
var _last_clock: int = -1


func _init(
	game_data: GameData,
	input: Interaction,
	event_bus: EventBus,
	directory: String = "",
	injected_clock: Callable = Callable()
) -> void:
	data = game_data
	interaction = input
	events = event_bus
	content_directory = directory
	clock = injected_clock
	session_rng = RngSet.new()
	session_rng.persist_ext = true
	session_rng.main = GameRng.create_main(0)
	session_rng.story = GameRng.create_story(1)


func reset_title() -> bool:
	if ctx != null:
		SuspendFlow.clear(self)
	step_input_kind = &""
	var baseline: GameState = GameState.template_state(data)
	if baseline == null:
		return false
	baseline.rng = session_rng
	if not adopt(baseline):
		return false
	# 会话重置成功后无条件清音，防止普通海上返回标题遗留持续暴风雨。
	AudioCues.sfx_clear(ctx)
	return true


## 先完整装配再发布；旧上下文替换state使所有已挂起owner检查失效。
func adopt(state: GameState) -> bool:
	if state == null:
		return false
	# #119：v1缺ext时首次派生后也持久化，不再随main再次漂移。
	state.rng.persist_ext = true
	var story: StoryService = StoryService.new()
	if not content_directory.is_empty():
		story = StoryCatalog.load_from(content_directory, data)
		if story == null:
			return false
	var services: Services = Services.for_state(state, data, events, story)
	services.application_session = weakref(self)
	(services.combat as CombatService).duel_rules = duel_rules
	(services.combat as CombatService).deck_tutorial = deck_tutorial
	var next: FlowContext = FlowContext.new(state, data, interaction, events, services)
	next.music_can_toggle = music_can_toggle
	next.sfx_wait = sfx_wait
	next.city_guide = city_guide
	next.combat_presentation = combat_presentation
	if ctx != null:
		ctx.state = state
	ctx = next
	session_rng = state.rng
	return true


func sample_elapsed() -> int:
	if clock.is_valid():
		var now: int = clock.call()
		if _last_clock >= 0:
			elapsed_seconds += maxi(0, now - _last_clock)
		_last_clock = now
	return elapsed_seconds


func restart_elapsed(seconds: int = 0) -> void:
	elapsed_seconds = maxi(0, seconds)
	_last_clock = -1
	sample_elapsed()


func set_step_input(kind: StringName) -> void:
	step_input_kind = kind if kind in [&"city", &"sea"] else &""


## 仅退出保护点使用：保留状态供宿主读取，令旧协程的 owner 检查失效。
func abandon_for_quit() -> void:
	if ctx != null:
		var abandoned: FlowContext = ctx
		ctx = FlowContext.new(
			abandoned.state, abandoned.data, interaction, abandoned.events, abandoned.services
		)
		abandoned.state = null
	GameFlow.change(self, GameFlow.Phase.QUIT)
