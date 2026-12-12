# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 10-26 RC1 预检：无头遭遇战时引擎报 Parameter "material" is null（Dummy 渲染器）。#555 只修了显式放掉
# 船模的路径；海上视图随阶段切换整棵释放时，旗帜的复制材质仍先于渲染实例放掉。船只节点释放前也要先攥住材质。
extends GutTest


func _ship(parent: Node, art: ArtResolver) -> Hd2dSeaShip:
	var ship: Hd2dSeaShip = Hd2dSeaShip.new()
	parent.add_child(ship)
	ship.show_placeholder(Color.WHITE)
	ship.show_type(art, {}, 0, Color.RED)
	return ship


func test_freeing_a_tree_with_fresh_ship_models_reports_no_material_error() -> void:
	var art: ArtResolver = ArtResolver.new()
	var stage: Node3D = Node3D.new()
	add_child(stage)
	var ship: Hd2dSeaShip = _ship(stage, art)
	assert_not_null(ship.model, "船模载入")
	_ship(stage, art).show_type(art, {}, 1, Color.BLUE)
	# 同一帧建好就整棵释放（无头下任何时候实例都在待更新列表里）。
	stage.free()
	for frame: int in 3:
		await get_tree().process_frame
	# 释放了一帧之后的船也一样。
	stage = Node3D.new()
	add_child(stage)
	_ship(stage, art)
	await get_tree().process_frame
	stage.queue_free()
	for frame: int in 3:
		await get_tree().process_frame
	assert_true(true, "引擎没报材质 RID 无效（GUT 把引擎错误记为意外错误）")
