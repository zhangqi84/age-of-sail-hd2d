# hd2d.md §11.4：场景脚本跑真实流程时按 ViewSet 挂上阶段视图与海战/单挑宿主，
# 只把领域事件投影到视图，不提供输入（输入仍由 ScenarioInteraction 应答）。
# 用于证明视图不影响规则：同一脚本挂 hd2d 视图或不挂视图，流程摘要必须逐字节相同。
class_name ScenarioViewHarness
extends Node

var session: GameSession
var views: ViewSet
var stage: Node
var combat: CombatViewHost
var ui: GameUi
var interaction: GameInteraction
var resolver: ArtResolver
## 运行中实例化过的视图脚本路径（按出现顺序去重），供报告核对。
var seen: Array[String] = []


static func from_environment(value: String) -> ScenarioViewHarness:
	if value == "classic":
		# 忠实 2D 视图已删（C1 第二步）：旧值按 hd2d 挂，记一条诊断。
		Diagnostics.warn(&"view.option_retired", {"value": value})
		value = "hd2d"
	if value not in ["hd2d", "release"]:
		return null
	var harness: ScenarioViewHarness = ScenarioViewHarness.new()
	harness.views = ViewSet.new(value == "release")
	return harness


func attach(owner: GameSession, data_root: String) -> void:
	session = owner
	resolver = ArtResolver.new(data_root)
	# 发布模式（hd2d.md §11.4 V1 验收 2）：严格模式不读原版图像，缺失的现代素材记入 strict_report()。
	resolver.strict = views.release
	ui = GameUi.new()
	add_child(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child(text)
	interaction = GameInteraction.new(ui, text)
	combat = CombatViewHost.new()
	combat.views = views
	add_child(combat)
	combat.configure(owner, interaction, ui, resolver)
	combat.speed = 0.0
	owner.events.emitted.connect(_event)


func detach() -> void:
	if session != null and session.events.emitted.is_connected(_event):
		session.events.emitted.disconnect(_event)
	if is_instance_valid(combat):
		combat.clear()
	_clear_stage()


func _event(event: GameEvent) -> void:
	combat.on_event(event)
	_record(combat.battle)
	_record(combat.duel)
	if event.type == &"app.phase_changed":
		var phase: int = event.data["phase"]
		_switch(phase)
	elif is_instance_valid(stage):
		var view: Node = stage.get_node_or_null("View")
		if view != null and view.has_method("on_event"):
			view.call("on_event", event)


func _switch(phase: int) -> void:
	_clear_stage()
	stage = views.load_scene(ViewSet.stage_for_phase(phase)).instantiate()
	add_child(stage)
	var view: Node = stage.get_node_or_null("View")
	_record(view)
	if view != null and view.has_method("configure") and session.ctx != null:
		view.call("configure", session, resolver, 0.0)
	if view is CityViewBase:
		# 与组合根（game/main.gd）一致：城市几何在后台线程搭。
		(view as CityViewBase).background_build = true
	if session.ctx == null:
		return
	if view is CityViewBase:
		(view as CityViewBase).enter(
			session.ctx.state.world.current_port_id, session.ctx.services.city.get_walk_state()
		)
	elif view is SeaViewBase:
		(view as SeaViewBase).enter(session.ctx.state)


func _clear_stage() -> void:
	if not is_instance_valid(stage):
		return
	var view: Node = stage.get_node_or_null("View")
	if view != null and view.has_method("leave"):
		view.call("leave")
	remove_child(stage)
	stage.queue_free()
	stage = null


func _record(node: Node) -> void:
	if node == null or not is_instance_valid(node) or node.get_script() == null:
		return
	var script: Script = node.get_script()
	if not seen.has(script.resource_path):
		seen.append(script.resource_path)
