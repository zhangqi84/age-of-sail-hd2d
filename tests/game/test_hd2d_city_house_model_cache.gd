# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：线 8 两小时轮换夹具普查（主导 2026-11-22 派，门槛③）；主导 11-23 定：Hd2dCityHouseModels._warm 与
# Hd2dCityMooredShips._warm 同病（键带解析器实例号，每重建一次会话新增一份），另开小 PR 修。
# 改后模型缓存与包围盒缓存按资源路径作键，重建会话不再增长；用例塞测试模型走 prime／forget_primed。
extends GutTest

const ROUNDS: int = 8
const CART: String = "hd2d:city:china:model:cart"


func after_each() -> void:
	Hd2dCityHouseModels.forget_primed()


## 模拟重建会话：每圈新建解析器、量同一件模型的包围盒；模型与包围盒缓存条数不随重建增长。
func test_cache_does_not_grow_across_sessions() -> void:
	if ArtResolver.new().asset_path(StringName(CART), &"hd2d").is_empty():
		pending("模型 %s 没登记，跳过" % CART)
		return
	var models: Array[int] = []
	var boxes: Array[int] = []
	for round_index: int in ROUNDS:
		var resolver: ArtResolver = ArtResolver.new()
		Hd2dCityHouseModels.model_box(resolver, CART, {})
		models.append(Hd2dCityHouseModels.warmed_count())
		boxes.append(Hd2dCityHouseModels._boxes.size())
	gut.p("NK2_CACHE 房屋模型条数 %s，包围盒条数 %s" % [str(models), str(boxes)])
	assert_eq(models[ROUNDS - 1], models[0], "模型缓存条数不随重建增长")
	assert_eq(boxes[ROUNDS - 1], boxes[0], "包围盒缓存条数不随重建增长")


## 同一件模型在不同解析器下键相同；没登记的 ID 以 ID 作键。
func test_cache_key_ignores_resolver_instance() -> void:
	var first: String = Hd2dCityHouseModels.cache_key(ArtResolver.new(), CART)
	assert_eq(Hd2dCityHouseModels.cache_key(ArtResolver.new(), CART), first, "两个解析器键相同")
	var fake: String = "test:city:no_such_model"
	assert_eq(Hd2dCityHouseModels.cache_key(ArtResolver.new(), fake), "id:" + fake, "没登记取 ID")


## prime 塞的测试模型换掉真实模型并清掉旧包围盒；forget_primed 之后回到真实资源。
func test_prime_and_forget() -> void:
	var fake: String = "test:city:primed_model"
	var art: ArtResolver = ArtResolver.new()
	assert_eq(Hd2dCityHouseModels.model_box(art, fake, {}), AABB(), "没有模型时包围盒为零")
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(2.0, 3.0, 1.5)
	mesh.mesh = box
	var root: Node3D = Node3D.new()
	root.add_child(mesh)
	mesh.owner = root
	var scene: PackedScene = PackedScene.new()
	scene.pack(root)
	root.free()
	Hd2dCityHouseModels.prime(ArtResolver.new(), fake, scene)
	var primed: AABB = Hd2dCityHouseModels.model_box(art, fake, {})
	assert_almost_eq(primed.size, Vector3(2.0, 3.0, 1.5), Vector3.ONE * 0.001, "换上测试模型")
	Hd2dCityHouseModels.forget_primed()
	assert_eq(Hd2dCityHouseModels.model_box(art, fake, {}), AABB(), "清掉后回到无模型")
