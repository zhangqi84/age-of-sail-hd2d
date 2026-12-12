# 验收：无（RC-411 界面切图清单按路径缓存；打开菜单、舰队栏排版不再每取一张切图重解析 461 KB 清单）
# 出处：线 8 实测海上打开“航海”菜单，下一帧 HdMenuLayout.fit 26 ms、舰队栏 fit 35 ms，几乎全耗在 UiSkin._select
# 每次 ArtResolver._object 重读重解析 shared/ui_hd2d/manifest.json。缓存只存解析结果：按完整路径做键，
# 资源包挂载表变了（PackFiles.generation）整体作废；取出的行与逐行查找一致，调用方改动不污染缓存。
extends GutTest

const ROOT: String = "user://test_rc411_manifest_cache"


func _write(directory: String, rows: Array) -> String:
	var path: String = directory.path_join(UiSkin.HD_MANIFEST)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"rendering": {"filter": "linear"}, "assets": rows}))
	file.close()
	return path


func _row(id: String, margin: int) -> Dictionary:
	return {"id": id, "margins": [margin, margin, margin, margin]}


## 清单行第一个边距（取不到为 -1）。
func _margin(art: ArtResolver) -> int:
	var row: Dictionary = UiSkin._select(art, &"hd2d.panel.s")[1]
	var margins: Array = row.get("margins", [])
	var first: int = margins[0] if not margins.is_empty() else -1
	return first


func test_rows_match_linear_lookup_of_real_manifest() -> void:
	var art: ArtResolver = ArtResolver.new()
	var path: String = art.art_directory.path_join(UiSkin.HD_MANIFEST)
	var parsed: Dictionary = ArtResolver._object(path)
	var rows: Dictionary = art.document_rows(path)
	var checked: int = 0
	for raw: Variant in parsed.get("assets", []):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var id: String = str(row.get("id", ""))
		var first: Dictionary = {}
		for other: Variant in parsed.get("assets", []):
			if not other is Dictionary:
				continue
			var candidate: Dictionary = other
			if str(candidate.get("id", "")) == id:
				first = candidate
				break
		var cached: Dictionary = rows.get(id, {})
		assert_eq(cached, first, "与逐行查找取到同一行：%s" % id)
		checked += 1
	assert_gt(checked, 100, "前提：真实清单有几百项")
	var once: Dictionary = art.document(path)
	var twice: Dictionary = art.document(path)
	assert_true(is_same(once, twice), "同一路径第二次取缓存")


func test_duplicate_id_keeps_first_row_and_callers_cannot_pollute_cache() -> void:
	var directory: String = ROOT.path_join("dup")
	var path: String = _write(directory, [_row("panel.s", 4), _row("panel.s", 9)])
	var art: ArtResolver = ArtResolver.new()
	art.art_directory = directory
	assert_eq(_margin(art), 4, "同 id 取第一行（同原先逐行查找的 break）")
	var row: Dictionary = UiSkin._select(art, &"hd2d.panel.s")[1]
	var margins: Array = row["margins"]
	margins[0] = 99
	row["id"] = "changed"
	assert_eq(_margin(art), 4, "调用方改了取出的行，缓存里的不变")
	var again: Dictionary = UiSkin._select(art, &"hd2d.panel.s")[1]
	var id: String = str(again.get("id", ""))
	assert_eq(id, "panel.s")
	assert_true(FileAccess.file_exists(path))


func test_cache_keys_by_full_path_and_drops_on_pack_remount() -> void:
	var one: String = ROOT.path_join("one")
	var two: String = ROOT.path_join("two")
	var path: String = _write(one, [_row("panel.s", 4)])
	_write(two, [_row("panel.s", 7)])
	var art: ArtResolver = ArtResolver.new()
	art.art_directory = one
	assert_eq(_margin(art), 4)
	art.art_directory = two
	assert_eq(_margin(art), 7, "美术目录换了按新路径读，不沿用旧清单")
	art.art_directory = one
	_write(one, [_row("panel.s", 5)])
	assert_eq(_margin(art), 4, "挂载表不变时同一路径用缓存")
	PackFiles.generation += 1
	assert_eq(_margin(art), 5, "资源包挂载或清空后重读清单")
	var fresh: ArtResolver = ArtResolver.new()
	fresh.art_directory = one
	assert_eq(_margin(fresh), 5, "新建取图器从文件读")
	assert_true(FileAccess.file_exists(path))
