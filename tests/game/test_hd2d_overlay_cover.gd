# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/release/perf.md（高档单挑 1080p 约 34 ms、显存 586 MiB）；主导 10-24 派单：单挑高档降到 16.7 ms、384 MiB。
# 叠层（海战、单挑）铺着整屏不透明底色：只让最上面一层可见的叠层渲染，被盖住的叠层停更并关 3D，
# 有叠层时主视口关 3D；叠层隐藏或离开后还原。
extends GutTest

var _root_3d: bool = false


func before_each() -> void:
	_root_3d = get_viewport().disable_3d


func after_each() -> void:
	get_viewport().disable_3d = _root_3d


func _overlay() -> Hd2dOverlayViewport:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child_autofree(layer)
	var overlay: Hd2dOverlayViewport = Hd2dOverlayViewport.new()
	layer.add_child(overlay)
	return overlay


func _rendering(overlay: Hd2dOverlayViewport) -> bool:
	return (
		not overlay.viewport.disable_3d
		and overlay.viewport.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE
	)


func test_only_top_overlay_renders_and_main_3d_is_off() -> void:
	var battle: Hd2dOverlayViewport = _overlay()
	assert_true(_rendering(battle))
	assert_true(get_viewport().disable_3d, "海战盖住底下的海上舞台")
	var duel: Hd2dOverlayViewport = _overlay()
	assert_eq(Hd2dOverlayViewport.top_shown(), duel)
	assert_true(_rendering(duel))
	assert_false(_rendering(battle), "接舷单挑盖住海战：海战停更并关 3D")
	assert_eq(battle.viewport.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	var duel_layer: CanvasLayer = duel.get_parent()
	duel_layer.visible = false
	await get_tree().process_frame
	assert_true(_rendering(battle), "单挑隐藏后海战恢复渲染")
	duel_layer.queue_free()
	await get_tree().process_frame
	assert_true(_rendering(battle))
	battle.get_parent().queue_free()
	await get_tree().process_frame
	assert_null(Hd2dOverlayViewport.top_shown())
	assert_false(get_viewport().disable_3d, "叠层都离开后主视口还原")
