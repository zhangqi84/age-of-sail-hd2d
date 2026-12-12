# #133：覆盖层生命周期属于表现层，组合根只转交领域事件。
class_name CombatViewHost
extends Node
## hd2d.md §11.2：海战与单挑场景经 ViewSet 选择，不写死 classic 路径。
var views: ViewSet = ViewSet.new()

var session: GameSession
var interaction: GameInteraction
var ui: GameUi
var resolver: ArtResolver
var speed: float = 1.0:
	set(value):
		speed = maxf(0.0, value)
		if is_instance_valid(battle):
			battle.animation_speed = speed
		if is_instance_valid(duel):
			duel.animation_speed = speed
var battle: BattleViewBase
var duel: DuelViewBase
## HD 海战接管的原版效果音交回这里播放（main 接到 OriginalSfxPlayer.apply_event）。
var sfx_sink: Callable
## HD 皮肤下的海战、单挑界面面板（ui-hd2d.md §6.8、§6.9）；经视图的 attach_hud 挂上，视图转发数据。
var battle_hud: HdBattleHud
var duel_hud: HdDuelHud
var _paused: bool = false
var _retiring: Dictionary[int, bool] = {}
## RC-369：在海上（最近一次换阶段是 SEA）。预建的海战场景与面板只在海上留着。
var _at_sea: bool = false
## RC-369：进海遮罩期间预载的海战场景（持有引用，开战时不再读盘）。
var _battle_scene: PackedScene
## RC-369：进海遮罩期间预建、已加进树并 setup 好的海战面板；开战时直接接上视图。
## 等待期间停处理（不收输入、不占焦点）、整层不显示，ui_sound 与 command 都到开战接上视图时才连。
var _spare_battle_hud: HdBattleHud
## RC-369：进海后还要分帧预建的步数（2＝下一帧载场景，1＝再下一帧建面板），与发起那一帧的帧号。
var _spare_steps: int = 0
var _spare_from_frame: int = 0


func configure(owner: GameSession, input: GameInteraction, host: GameUi, art: ArtResolver) -> void:
	clear()
	session = owner
	interaction = input
	ui = host
	resolver = art
	_at_sea = false
	_release_battle_spares()


func on_event(event: GameEvent) -> void:
	if event.type == &"app.phase_changed":
		clear()
		_at_sea = event.data.get("phase", -1) == GameFlow.Phase.SEA
		if _at_sea:
			_prepare_battle_later()
		else:
			_release_battle_spares()
		return
	var fade: SceneCrossfade = null
	var started: int = FrameLog.begin()
	if event.type == &"combat.started":
		fade = _crossfade(&"battle")
	elif event.type == &"combat.duel_started":
		fade = _crossfade(&"duel")
	FrameLog.lap(&"combat_cover", started)
	if event.type == &"combat.started":
		# RC-369：开场各步分段计时（逐帧日志打开时才记）。
		started = FrameLog.begin()
		_discard_battle()
		var scene: PackedScene = (
			_battle_scene if _battle_scene != null else views.load_scene(&"battle")
		)
		FrameLog.lap(&"battle_open_load", started)
		started = FrameLog.begin()
		battle = scene.instantiate() as BattleViewBase
		add_child(battle)
		FrameLog.lap(&"battle_open_ready", started)
		started = FrameLog.begin()
		battle.hold_refresh = true
		battle.configure(session, resolver, speed)
		FrameLog.lap(&"battle_open_configure", started)
		started = FrameLog.begin()
		battle.configure_presentation(ui.label, ui.get_ui_theme(), 5)
		# RC-369：battle_open_hud 再细分三段——新建 HUD（battle_hud_new）、挂到视图（battle_hud_mount：
		# add_child、setup）、视图接面板并首次刷新（battle_hud_attach：attach_hud 里的 refresh 与首次推送）。只计时、不改行为。
		var hud_started: int = FrameLog.begin()
		var fresh_hud: HdBattleHud = _take_spare_battle_hud()
		FrameLog.lap(&"battle_hud_new", hud_started)
		battle_hud = _mount_hud(battle, fresh_hud, 5, &"battle_hud") as HdBattleHud
		if battle_hud != null and ui != null:
			battle_hud.ui_sound.connect(ui.ui_sound.emit)
		FrameLog.lap(&"battle_open_hud", started)
		started = FrameLog.begin()
		battle.enter(session.ctx.state)
		FrameLog.lap(&"battle_open_enter", started)
		battle.set_input_paused(_paused)
		interaction.battle_view = battle
		if fade != null:
			fade.shown = battle_shown
	elif event.type == &"combat.duel_started":
		_discard_duel()
		duel = views.load_scene(&"duel").instantiate() as DuelViewBase
		add_child(duel)
		duel.configure(session, resolver, speed)
		duel.configure_presentation(ui.label, ui.get_ui_theme(), 6)
		duel_hud = _mount_hud(duel, HdDuelHud.new(), 6) as HdDuelHud
		duel.enter(session.ctx.state)
		duel.set_input_paused(_paused)
		interaction.duel_view = duel
	if is_instance_valid(duel):
		duel.on_event(event)
	if is_instance_valid(battle):
		battle.on_event(event)
	if event.type == &"combat.duel_ended":
		_retire_duel()
	elif event.type == &"combat.ended":
		_retire_battle()


## OriginalSfxPlayer 的接管入口：海战视图提供 defer_sfx（HD）时由它按动画时间点代播；忠实 2D 视图不接管。
func take_sfx(event: GameEvent) -> bool:
	if not is_instance_valid(battle) or not sfx_sink.is_valid():
		return false
	if not battle.has_method(&"defer_sfx"):
		return false
	var taken: bool = battle.call(&"defer_sfx", event, sfx_sink)
	return taken


## 只在 HD 皮肤且视图提供 attach_hud 时挂面板；面板在视图第一次 show_state 前不显示，
## 视图不接时也就不出现。面板加在视图之后，同层号时画在视图上面。
## timing 非空时，挂到视图与视图接面板两段分别记到 FrameLog 的 <timing>_mount、<timing>_attach（RC-369）。
func _mount_hud(
	view: Node, hud: HdCombatHud, canvas_layer: int, timing: StringName = &""
) -> HdCombatHud:
	if not view.has_method(&"attach_hud"):
		hud.free()
		return null
	var started: int = FrameLog.begin() if timing != &"" else 0
	if hud.is_inside_tree():
		# RC-369：预建的面板已在树里、setup 过（_ready 也已跑过，这里不再进出树）：恢复处理与显示，
		# 挪到最后一个子节点，与现场新建时一样排在视图之后（同层号时画在视图上面）。
		hud.process_mode = Node.PROCESS_MODE_INHERIT
		hud.visible = true
		move_child(hud, -1)
	else:
		add_child(hud)
		hud.setup(resolver, ui.get_ui_theme(), ui.label, canvas_layer)
	hud.face_of = func(person_id: int) -> Texture2D:
		return UiSkinHd.person_face(resolver, session.ctx.state, person_id)
	hud.paused = _paused
	FrameLog.lap(StringName("%s_mount" % timing), started)
	started = FrameLog.begin() if timing != &"" else 0
	view.call(&"attach_hud", hud)
	FrameLog.lap(StringName("%s_attach" % timing), started)
	return hud


## HD 面板是否在显示（GameHud 让出画布用）。
func has_hud() -> bool:
	return (
		(is_instance_valid(battle_hud) and battle_hud.root.visible)
		or (is_instance_valid(duel_hud) and duel_hud.root.visible)
	)


## RC-369：预载海战场景、预建海战面板（两步一起做）；海战退场时在转场静帧下调用。
## 不在海上、已有备用的或没配好时什么也不做。
func prepare_battle() -> void:
	_prepare_battle_scene()
	_prepare_battle_hud()


## 进海：换阶段那一帧组合根已盖底板、切海上舞台（本就是最长的一帧，罗盘靠 LoadingPulse 补拍），
## 不再往里叠。底板要连续几帧稳定才撤，这里从下一帧起分两帧做：先载场景，再建面板，各占一帧。
func _prepare_battle_later() -> void:
	_spare_steps = 2
	_spare_from_frame = Engine.get_process_frames()
	if is_inside_tree() and not get_tree().process_frame.is_connected(_on_spare_frame):
		get_tree().process_frame.connect(_on_spare_frame)


func _on_spare_frame() -> void:
	if Engine.get_process_frames() == _spare_from_frame:
		return
	if not _at_sea or _spare_steps <= 0 or in_combat():
		_spare_steps = 0
	elif _spare_steps == 2:
		_prepare_battle_scene()
		_spare_steps = 1
		_spare_from_frame = Engine.get_process_frames()
		return
	else:
		_prepare_battle_hud()
		_spare_steps = 0
	get_tree().process_frame.disconnect(_on_spare_frame)


## 耗时分两段记（battle_spare_load、battle_spare_hud），核对挪出开场以后的代价。
func _prepare_battle_scene() -> void:
	if not _at_sea or views == null or _battle_scene != null:
		return
	var started: int = FrameLog.begin()
	_battle_scene = views.load_scene(&"battle")
	FrameLog.lap(&"battle_spare_load", started)


func _prepare_battle_hud() -> void:
	if not _at_sea or ui == null or is_instance_valid(_spare_battle_hud):
		return
	var started: int = FrameLog.begin()
	var hud: HdBattleHud = HdBattleHud.new()
	hud.process_mode = Node.PROCESS_MODE_DISABLED
	hud.visible = false
	add_child(hud)
	hud.setup(resolver, ui.get_ui_theme(), ui.label, 5)
	_spare_battle_hud = hud
	FrameLog.lap(&"battle_spare_hud", started)


## 有预建的就交出（交出后不再留备用），没有就现场新建。
func _take_spare_battle_hud() -> HdBattleHud:
	var hud: HdBattleHud = _spare_battle_hud
	_spare_battle_hud = null
	return hud if is_instance_valid(hud) else HdBattleHud.new()


## 离开海上（或重新配置）时释放预载的场景与预建的面板。
func _release_battle_spares() -> void:
	_spare_steps = 0
	_battle_scene = null
	_drop_hud(_spare_battle_hud)
	_spare_battle_hud = null


func _drop_hud(hud: HdCombatHud) -> void:
	if is_instance_valid(hud):
		hud.queue_free()


func set_input_paused(paused: bool) -> void:
	_paused = paused
	if is_instance_valid(battle):
		battle.set_input_paused(paused)
	if is_instance_valid(duel):
		duel.set_input_paused(paused)
	for hud: HdCombatHud in [battle_hud, duel_hud]:
		if is_instance_valid(hud):
			hud.paused = paused


## 海战或单挑正在场上（含退场淡化中）：海上快捷层据此收起环、靠港钮与指引线（RC-339、RC-341）。
func in_combat() -> bool:
	return is_instance_valid(battle) or is_instance_valid(duel) or not _retiring.is_empty()


## 战斗/单挑覆盖层是否在等待菜单或格子输入；供手柄方向连发判断。
func is_menu_waiting() -> bool:
	return (
		(is_instance_valid(battle) and battle.is_menu_waiting())
		or (is_instance_valid(duel) and duel.is_menu_waiting())
	)


func apply_preferences(values: Dictionary) -> void:
	speed = values.get("anim_speed", speed)
	refresh_layout()


func refresh_layout() -> void:
	if is_instance_valid(battle):
		battle.refresh_layout()
	if is_instance_valid(duel):
		duel.refresh_layout()
	for hud: HdCombatHud in [battle_hud, duel_hud, _spare_battle_hud]:
		if is_instance_valid(hud):
			hud.refresh()


func clear() -> void:
	_discard_duel()
	_discard_battle()


func _discard_duel() -> void:
	var previous: DuelViewBase = duel
	duel = null
	if not is_instance_valid(previous):
		return
	if interaction != null and interaction.duel_view == previous:
		interaction.duel_view = null
	previous.leave()
	previous.hide_view()
	_drop_hud(duel_hud)
	duel_hud = null
	if not _retiring.has(previous.get_instance_id()):
		_release_after_frame(previous)


func _discard_battle() -> void:
	var previous: BattleViewBase = battle
	battle = null
	if not is_instance_valid(previous):
		return
	if interaction != null and interaction.battle_view == previous:
		interaction.battle_view = null
	previous.leave()
	previous.hide_view()
	_drop_hud(battle_hud)
	battle_hud = null
	if not _retiring.has(previous.get_instance_id()):
		_release_after_frame(previous)


## 进出海战、单挑的转场淡化（SceneCrossfade）。没配视图套（部分用例）时硬切。
func _crossfade(_stage: StringName) -> SceneCrossfade:
	if views == null:
		return null
	return SceneCrossfade.cover(self, speed)


## 淡化等它：HD 海战的地形在后台建（开战与单挑结束后重建），建好前露出的是空底。没有海战或不是 HD 视图时为 true。
func battle_shown() -> bool:
	if not is_instance_valid(battle):
		return true
	var node: Variant = battle.get(&"terrain")
	if not node is BattleTerrain:
		return true
	var terrain: BattleTerrain = node
	return terrain.is_ready()


func _release_after_frame(previous: Node) -> void:
	# 让同帧已等待drain的调用方全部返回，再在帧末释放节点。
	await get_tree().process_frame
	if is_instance_valid(previous):
		previous.queue_free()


func _retire_duel() -> void:
	var previous: DuelViewBase = duel
	if not is_instance_valid(previous) or _retiring.has(previous.get_instance_id()):
		return
	var identity: int = previous.get_instance_id()
	_retiring[identity] = true
	await previous.drain_events()
	if is_instance_valid(previous):
		var fade: SceneCrossfade = _crossfade(&"duel")
		if fade != null:
			fade.shown = battle_shown
		previous.leave()
		if interaction.duel_view == previous:
			interaction.duel_view = null
		if duel == previous:
			duel = null
			_drop_hud(duel_hud)
			duel_hud = null
		await _release_after_frame(previous)
	_retiring.erase(identity)


func _retire_battle() -> void:
	var previous: BattleViewBase = battle
	if not is_instance_valid(previous) or _retiring.has(previous.get_instance_id()):
		return
	var identity: int = previous.get_instance_id()
	_retiring[identity] = true
	await previous.drain_events()
	if is_instance_valid(previous):
		_crossfade(&"battle")
		previous.leave()
		if interaction.battle_view == previous:
			interaction.battle_view = null
		if battle == previous:
			battle = null
			_drop_hud(battle_hud)
			battle_hud = null
		# RC-369：转场静帧还盖着，回到海上前先把下一场的面板预建好。
		prepare_battle()
		await _release_after_frame(previous)
	_retiring.erase(identity)


## 常驻偏好入口避让覆盖层的命令侧栏与状态文字。
func protected_ui_rects() -> Array[Rect2]:
	# R8：经视图基类查询，不判断classic具体类型；单挑优先，无区域时回落海战。
	var result: Array[Rect2] = []
	if is_instance_valid(duel):
		result = duel.protected_ui_rects()
	if result.is_empty() and is_instance_valid(battle):
		result = battle.protected_ui_rects()
	return result
