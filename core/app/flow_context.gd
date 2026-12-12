class_name FlowContext
extends RefCounted
var state: GameState
var data: GameData
var rng: RngSet
var ui: UiPort
var events: EventBus
var services: Services
# #160/6230666775：只读表现协议门，不持久化、不依赖game类。
var music_can_toggle: Callable
# DEC-SFX：仅表现等待，单位为FMDRV IRQ；不消费规则随机，无绑定时立即完成。
var sfx_wait: Callable
# 用户 11-24：第一次能在城市里自由走动前的操作说明（组合根注入）；直接问表现层，不经 UiPort、不取规则随机。
var city_guide: Callable
# DEC-SFX：战斗纯表现阶段，不决定伤害或消费规则随机。
var combat_presentation: Callable


func _init(
	game_state: GameState,
	game_data: GameData,
	interaction: Interaction,
	event_bus: EventBus,
	service_set: Services
) -> void:
	state = game_state
	data = game_data
	rng = state.rng
	ui = UiPort.new(interaction, rng)
	events = event_bus
	services = service_set
