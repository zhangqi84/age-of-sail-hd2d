# RC-409：生成城市后台搭建的预热清单 content/hd2d/city_prewarm.json。主线程同步搭一遍全部港口（同无头的同步路径），
# 写出 shapes（Hd2dMeshBatch 缓存下来的程序几何体形状键）与 models（各港搭建中解析过的模型 id，按地图号）。
# 游戏在派出城市搭建任务前按它在主线程预读几何体顶点、预先解析模型，搭建线程里就不再向渲染服务器读回数据、
# 不再持解析器锁解析 GLB（两者都要等主线程，RC-409 的死锁环）。改了城市几何、content/hd2d 的搭建规则或
# 美术模型后重跑，再跑 tools/hd2d/build_desc_index.py 重建 index.json（用例 test_rc409_worker_no_sync 核对全港缺项为 0）。
# RC-480：写完清单顺带重烤形状顶点包 content/hd2d/city_prewarm_shapes.bin（启动直接读包、不再逐个向显卡读回；
# tools/hd2d/city_prewarm_bake.gd 可单独重烤）。包与清单不符时用例 test_city_prewarm_bake 会红，提醒重烤。
# 用法：NEWKOUKAI2_DATA=<数据目录> godot --headless --path <工程> --script res://tools/hd2d/city_prewarm.gd
extends SceneTree

const OUTPUT: String = "res://content/hd2d/city_prewarm.json"
const BAKE := preload("res://tools/hd2d/city_prewarm_bake.gd")


func _initialize() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.dir_exists(directory.path_join("maps/city")):
		push_error("须设置 NEWKOUKAI2_DATA 指向带 maps/city 的数据目录")
		quit(2)
		return
	var ports: int = 0
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var models: Dictionary = {}
	Hd2dCityModelPrep.recording = true
	for file: String in PackFiles.files_at(directory.path_join("maps/city")):
		if not file.ends_with(".json") or not file.get_basename().is_valid_int():
			continue
		var id: int = file.get_basename().to_int()
		var geometry: Hd2dCityGeometry = CityPortBuild.geometry(directory, id, art, false)
		if geometry != null:
			geometry.build().free()
			# 美术套不全时用底图。底图和实景都预热，否则回退时会在搭城线程读取显卡。
			var fallback: Hd2dCityGeometry = CityPortBuild.geometry(directory, id, art, false)
			fallback.prop_rules = Hd2dSceneDesc.new().city_props()
			fallback.build().free()
			# 按地图号记（补给港多港共用地图 100，游戏里按 map_id 查）：共用一张图的港取并集。
			var key: String = str(geometry.map.map_id)
			var used: Array[String] = Hd2dCityModelPrep.take_noted()
			var known: Array = models.get(key, [])
			for model: String in used:
				if not known.has(model):
					known.append(model)
			known.sort()
			if not known.is_empty():
				models[key] = known
			ports += 1
	var keys: Array[String] = Hd2dMeshBatch.cached_keys()
	var text: String = (
		JSON.stringify({"schema": 1, "shapes": keys, "models": models}, "  ", false) + "\n"
	)
	var out: FileAccess = FileAccess.open(OUTPUT, FileAccess.WRITE)
	if out == null:
		push_error("无法写入 " + OUTPUT)
		quit(1)
		return
	out.store_string(text)
	out.close()
	var baked: int = BAKE.write_bake()
	if baked != 0:
		quit(baked)
		return
	print("搭了 %d 个港，形状 %d 种，用到模型的港 %d 个，已写 %s" % [ports, keys.size(), models.size(), OUTPUT])
	quit(0)
