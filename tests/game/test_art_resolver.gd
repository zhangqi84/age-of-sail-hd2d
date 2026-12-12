# 需求：REQ-M01-IMAGE   验收：ACC-M01-IMAGE、ACC-X-CONTENT
extends GutTest


func test_selected_shared_classic_and_missing() -> void:
	var root: String = "user://test_art_resolver"
	DirAccess.make_dir_recursive_absolute(root.path_join("images"))
	DirAccess.make_dir_recursive_absolute(root.path_join("art/hd2d"))
	DirAccess.make_dir_recursive_absolute(root.path_join("art/shared"))
	var picture: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	picture.fill(Color.RED)
	assert_eq(picture.save_png(root.path_join("images/red.png")), OK)
	picture.fill(Color.BLUE)
	assert_eq(picture.save_png(root.path_join("art/shared/blue.png")), OK)
	_write(
		root.path_join("images/index.json"), {"assets": [{"id": "test", "file": "images/red.png"}]}
	)
	_write(
		root.path_join("manifest.json"),
		{
			"files":
			[
				{
					"path": "images/index.json",
					"sha256": PackFiles.sha256(root.path_join("images/index.json"))
				},
				{
					"path": "images/red.png",
					"sha256": PackFiles.sha256(root.path_join("images/red.png"))
				}
			]
		}
	)
	_write(root.path_join("art/shared/index.json"), {"assets": {"shared_test": "blue.png"}})
	var resolver: ArtResolver = ArtResolver.new(root, root.path_join("art"))
	var texture: Texture2D = resolver.resolve(&"test", &"hd2d") as Texture2D
	assert_not_null(texture)
	assert_eq(texture.get_image().get_pixel(0, 0), Color.RED)
	texture = resolver.resolve(&"shared_test", &"hd2d") as Texture2D
	assert_eq(texture.get_image().get_pixel(0, 0), Color.BLUE)
	assert_null(resolver.resolve(&"absent", &"hd2d"))
	assert_false(ArtResolver._safe_path("../outside.png"))


func _write(path: String, object: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(object))
	file.close()


func test_palette_uses_verified_rgb6_and_rejects_changed_payload() -> void:
	var root: String = "user://test_classic_palette"
	DirAccess.make_dir_recursive_absolute(root.path_join("images"))
	_write(
		root.path_join("images/index.json"),
		{"graph_palettes": [{"id": ClassicPalette.INITIAL, "rgb6": [[0, 16, 63], [63, 0, 0]]}]}
	)
	_write(
		root.path_join("manifest.json"),
		{
			"files":
			[
				{
					"path": "images/index.json",
					"sha256": PackFiles.sha256(root.path_join("images/index.json"))
				}
			]
		}
	)
	var colors: Array[Color] = ClassicPalette.load_from(root)
	assert_eq(colors.size(), 2)
	assert_almost_eq(colors[0].g, 16.0 / 63.0, 0.000001)
	assert_eq(colors[0].b, 1.0)
	assert_eq(colors[1], Color.RED)
	_write(root.path_join("images/index.json"), {})
	assert_true(ClassicPalette.load_from(root).is_empty())


func test_verified_tileset_cache_is_session_local_and_new_resolver_rechecks() -> void:
	var root: String = "user://test_art_bytes"
	DirAccess.make_dir_recursive_absolute(root.path_join("maps/tilesets"))
	var path: String = root.path_join("maps/tilesets/test.png")
	var picture: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	picture.fill(Color.GREEN)
	picture.save_png(path)
	_write(
		root.path_join("manifest.json"),
		{"files": [{"path": "maps/tilesets/test.png", "sha256": PackFiles.sha256(path)}]}
	)
	var resolver: ArtResolver = ArtResolver.new(root)
	var texture: Texture2D = resolver.resolve_file("maps/tilesets/test.png")
	assert_not_null(texture)
	assert_eq(texture.get_image().get_pixel(0, 0), Color.GREEN)
	picture.fill(Color.BLUE)
	picture.save_png(path)
	assert_same(resolver.resolve_file("maps/tilesets/test.png"), texture)
	var fresh: ArtResolver = ArtResolver.new(root)
	assert_null(fresh.resolve_file("maps/tilesets/test.png"))


## #229：严格模式不读 classic，缺失的现代素材逐项列出且不静默回退。
func test_strict_mode_rejects_classic_and_lists_missing() -> void:
	var root: String = _strict_fixture()
	var lenient: ArtResolver = ArtResolver.new(root, root.path_join("art"))
	assert_false(lenient.strict, "开发与测试默认关闭严格模式")
	assert_not_null(lenient.resolve(&"test", &"hd2d"), "非严格模式仍回退 classic")
	var resolver: ArtResolver = ArtResolver.new(root, root.path_join("art"))
	resolver.strict = true
	Diagnostics.clear()
	var shared: Texture2D = resolver.resolve(&"shared_test", &"hd2d") as Texture2D
	assert_not_null(shared, "hd2d 缺图回退 shared 仍允许")
	assert_eq(shared.get_image().get_pixel(0, 0), Color.BLUE)
	assert_null(resolver.resolve(&"test", &"hd2d"), "现代集没有时不回退 classic")
	assert_null(resolver.resolve(&"test", &"classic"))
	assert_null(resolver.resolve(&"absent", &"shared"))
	assert_null(resolver.resolve(&"absent", &"shared"))
	assert_null(resolver.resolve_file("images/red.png"))
	assert_null(resolver.resolve_indexed(&"test"))
	var rows: Array = []
	for row: Dictionary in resolver.strict_report():
		var id: StringName = row["id"]
		var requested: StringName = row["requested"]
		var reason: StringName = row["reason"]
		rows.append([String(id), String(requested), String(reason)])
	assert_eq(
		rows,
		[
			["absent", "shared", "missing"],
			["images/red.png", "classic", "classic_forbidden"],
			["test", "hd2d", "missing"]
		],
		"同一 ID 只记一次；请求 classic 的 test 已先以 hd2d 记过"
	)
	var errors: int = 0
	for entry: Dictionary in Diagnostics.history():
		var code: StringName = entry["code"]
		var level: StringName = entry["level"]
		if code == &"art.strict_missing":
			assert_eq(level, &"error")
			errors += 1
	assert_eq(errors, 3, "每个缺失 ID 报一次错误")


func test_strict_mode_classic_request_is_forbidden() -> void:
	var root: String = _strict_fixture()
	var resolver: ArtResolver = ArtResolver.new(root, root.path_join("art"))
	resolver.strict = true
	assert_null(resolver.resolve(&"test", &"classic"))
	var report: Array[Dictionary] = resolver.strict_report()
	assert_eq(report.size(), 1)
	var first: Dictionary = report[0]
	var reason: StringName = first["reason"]
	var requested: StringName = first["requested"]
	assert_eq(reason, &"classic_forbidden")
	assert_eq(requested, &"classic")


func test_asset_path_load_image_and_evict_since() -> void:
	# 线 6 10-25 显存：大图只查路径、按需解码且不进缓存；视图休眠时按快照把之后载入的条目移出缓存。
	var root: String = _strict_fixture()
	var resolver: ArtResolver = ArtResolver.new(root, root.path_join("art"))
	assert_eq(resolver.asset_path(&"shared_test", &"hd2d"), root.path_join("art/shared/blue.png"))
	assert_eq(resolver.asset_path(&"nope", &"hd2d"), "", "没有的图返回空串")
	assert_eq(resolver.asset_path(&"test", &"hd2d"), "", "不回退 classic")
	var mark: Dictionary = resolver.cache_mark()
	var image: Image = resolver.load_image(&"shared_test", &"hd2d")
	assert_eq(image.get_pixel(0, 0), Color.BLUE)
	assert_eq(resolver.cache_mark().size(), mark.size(), "load_image 不进缓存")
	var first: Texture2D = resolver.resolve(&"shared_test", &"hd2d") as Texture2D
	assert_eq(resolver.evict_since(mark), 1, "快照之后载入的一张移出")
	assert_eq(resolver.cache_mark(), mark)
	var again: Texture2D = resolver.resolve(&"shared_test", &"hd2d") as Texture2D
	assert_ne(first, again, "移出后重新从文件载入")
	assert_eq(resolver.evict_since(resolver.cache_mark()), 0)


func _strict_fixture() -> String:
	var root: String = "user://test_art_strict"
	DirAccess.make_dir_recursive_absolute(root.path_join("images"))
	DirAccess.make_dir_recursive_absolute(root.path_join("art/shared"))
	var picture: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	picture.fill(Color.RED)
	picture.save_png(root.path_join("images/red.png"))
	picture.fill(Color.BLUE)
	picture.save_png(root.path_join("art/shared/blue.png"))
	_write(
		root.path_join("images/index.json"),
		{
			"assets":
			[{"id": "test", "file": "images/red.png", "shader_indexed_file": "images/red.png"}]
		}
	)
	_write(
		root.path_join("manifest.json"),
		{
			"files":
			[
				{
					"path": "images/index.json",
					"sha256": PackFiles.sha256(root.path_join("images/index.json"))
				},
				{
					"path": "images/red.png",
					"sha256": PackFiles.sha256(root.path_join("images/red.png"))
				}
			]
		}
	)
	_write(root.path_join("art/shared/index.json"), {"assets": {"shared_test": "blue.png"}})
	return root


## M7-17：严格模式默认值随导出特性；测试替换 feature_probe 模拟发布导出，换回后恢复默认关闭。
func test_strict_default_follows_release_feature_probe() -> void:
	var original: Callable = ArtResolver.feature_probe
	ArtResolver.feature_probe = func(feature: String) -> bool:
		return feature == ArtResolver.RELEASE_FEATURE
	var release: ArtResolver = ArtResolver.new()
	ArtResolver.feature_probe = original
	var development: ArtResolver = ArtResolver.new()
	assert_true(release.strict, "带 art_release 时默认打开严格模式")
	assert_false(development.strict, "开发工程默认关闭")


## RC-369：现代图按路径命中缓存，重复取用不再重读文件、重算哈希；移出缓存后从文件重载。
func test_shared_image_is_not_reread_on_every_resolve() -> void:
	var root: String = "user://test_art_resolver_path_cache"
	DirAccess.make_dir_recursive_absolute(root.path_join("art/shared"))
	var file: String = root.path_join("art/shared/blue.png")
	var picture: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	picture.fill(Color.BLUE)
	assert_eq(picture.save_png(file), OK)
	_write(root.path_join("art/shared/index.json"), {"assets": {"shared_test": "blue.png"}})
	var resolver: ArtResolver = ArtResolver.new(root, root.path_join("art"))
	var mark: Dictionary = resolver.cache_mark()
	var first: Resource = resolver.resolve(&"shared_test", &"shared")
	assert_not_null(first)
	assert_eq(DirAccess.remove_absolute(file), OK)
	assert_same(resolver.resolve(&"shared_test", &"shared"), first, "文件没了也命中：没有重读")
	assert_eq(resolver.evict_since(mark), 1)
	assert_eq(resolver._path_keys.size(), 0, "移出缓存时路径表同步清，不只进不出")
	picture.fill(Color.RED)
	assert_eq(picture.save_png(file), OK)
	var again: Texture2D = resolver.resolve(&"shared_test", &"shared") as Texture2D
	assert_eq(again.get_image().get_pixel(0, 0), Color.RED, "移出缓存后从文件重载")
	# 资源包挂载表变了：路径表作废，重读文件。
	picture.fill(Color.GREEN)
	assert_eq(picture.save_png(file), OK)
	PackFiles.generation += 1
	again = resolver.resolve(&"shared_test", &"shared") as Texture2D
	assert_eq(again.get_image().get_pixel(0, 0), Color.GREEN, "挂载表变化后重读")


## RC-369：带期望哈希的 classic 图不走路径缓存，新解析器照样核验、被改过的文件不认。
func test_verified_image_is_still_checked_by_hash() -> void:
	var root: String = _strict_fixture()
	var resolver: ArtResolver = ArtResolver.new(root, root.path_join("art"))
	assert_not_null(resolver.resolve(&"test", &"hd2d"))
	var picture: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	picture.fill(Color.GREEN)
	assert_eq(picture.save_png(root.path_join("images/red.png")), OK)
	var fresh: ArtResolver = ArtResolver.new(root, root.path_join("art"))
	assert_null(fresh.resolve(&"test", &"hd2d"), "内容与清单哈希不符")


## RC-376：按目录移出；其他目录的图、别处仍在用的贴图不受影响，下次取用从文件重载。
func test_evict_folder_only_drops_that_folder() -> void:
	var root: String = "user://test_art_resolver_folder"
	DirAccess.make_dir_recursive_absolute(root.path_join("art/shared/facilities"))
	var picture: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	picture.fill(Color.BLUE)
	picture.save_png(root.path_join("art/shared/facilities/pub.png"))
	picture.save_png(root.path_join("art/shared/icon.png"))
	_write(
		root.path_join("art/shared/index.json"),
		{"assets": {"facility:pub": "facilities/pub.png", "icon": "icon.png"}}
	)
	var resolver: ArtResolver = ArtResolver.new(root, root.path_join("art"))
	var pub: Texture2D = resolver.resolve(&"facility:pub", &"shared") as Texture2D
	var icon: Resource = resolver.resolve(&"icon", &"shared")
	assert_eq(resolver.evict_folder("facilities"), 1)
	assert_eq(pub.get_width(), 2, "还在用的贴图照常可用")
	assert_same(resolver.resolve(&"icon", &"shared"), icon)
	assert_not_same(resolver.resolve(&"facility:pub", &"shared"), pub, "重新从文件载入")
	assert_eq(resolver.evict_folder("none"), 0)
