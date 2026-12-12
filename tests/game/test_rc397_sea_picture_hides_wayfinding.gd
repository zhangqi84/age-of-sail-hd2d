# 验收：无（RC-397，RCW-0233 RC18：多瑙河歌声事件插图上仍画着航点圆环与虚线）
# 海上事件插图（SeaOverlay 第 0 层）显示期间，导航叠层（第 8 层：航点圆环、航线虚线、船圈）整层收起；
# 插图收起后照常画。剧情演出（与导航层同为第 8 层）进行中同样收起。夹具同 test_hd2d_sea_wayfinding。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")

var _was: bool = false


func before_each() -> void:
	_was = Hd2dSeaWayfinding.enabled
	Hd2dSeaWayfinding.enabled = true


func after_each() -> void:
	Hd2dSeaWayfinding.enabled = _was


func _view() -> Hd2dSeaView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var state: GameState = session.ctx.state
	state.player_fleet().world_x = 14
	state.player_fleet().world_y = 12
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1.0)
	view.idle_steps = false
	view.enter(state)
	return view


func test_wayfinding_layer_hidden_while_event_picture_shown() -> void:
	var view: Hd2dSeaView = _view()
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(view)
	assert_not_null(way)
	var overlay: SeaOverlay = SeaOverlay.new()
	add_child_autofree(overlay)
	way._process(0.0)
	assert_true(way._layer.visible, "没有插图时照常画")
	# 插图框的版式与压暗另有用例（test_sea_overlay）；这里直接亮出画框，只核导航层的显隐。
	overlay._panel.show()
	assert_true(overlay.covers_sea())
	way._process(0.0)
	assert_false(way._layer.visible, "插图期间航点圆环、虚线、船圈整层收起")
	assert_gt(way._layer.layer, overlay.layer, "导航层层序高于插图层，所以靠收起")
	overlay.clear_picture()
	way._process(0.0)
	assert_true(way._layer.visible, "插图收起后恢复")
	# 剧情演出与导航层同为第 8 层，先后不定：演出进行中同样收起。
	var story: StoryOverlay = StoryOverlay.new()
	add_child_autofree(story)
	way._process(0.0)
	assert_true(way._layer.visible, "没有演出时照常画")
	story._active = true
	way._process(0.0)
	assert_false(way._layer.visible, "剧情演出期间收起")
	story.set_yielded(true)
	way._process(0.0)
	assert_true(way._layer.visible, "演出让位（海战、单挑）时不算盖着")
	view.leave()
