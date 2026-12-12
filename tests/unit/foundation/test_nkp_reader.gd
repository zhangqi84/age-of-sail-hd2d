# 验收：无（资源包 .nkp 读包器与挂载表自检，docs/architecture/nkp-format.md）
# 样例包由 tools/tests/test_nkp.py 用 Python 写包工具生成并入库；期望值抄自该文件，不由被测代码生成。
extends GutTest

const FIXTURES := "res://tests/fixtures/nkp"
const ROOT := "user://test_nkp_reader"


func test_reads_index_meta_and_entries() -> void:
	var pack: NkpReader = NkpReader.new()
	assert_true(pack.open(FIXTURES.path_join("sample.nkp")))
	var meta: Dictionary = pack.meta()
	var pack_id: String = meta.get("pack", "")
	var root: String = meta.get("root", "")
	var note: String = meta.get("note", "")
	assert_eq(pack_id, "test.sample")
	assert_eq(root, "data")
	assert_eq(note, "样例")
	assert_eq(
		pack.ids(),
		PackedStringArray(
			["frames/000.l8", "images/dot.png", "notes/short.txt", "tables/ports.json"]
		)
	)
	var ports: Variant = JSON.parse_string(pack.read("tables/ports.json").get_string_from_utf8())
	assert_true(ports is Dictionary)
	var document: Dictionary = ports if ports is Dictionary else {}
	var values: Array = document.get("ports", [])
	assert_eq(values.size(), 64)
	assert_eq(pack.codec_of("tables/ports.json"), NkpReader.CODEC_DEFLATE)
	assert_eq(pack.codec_of("images/dot.png"), NkpReader.CODEC_STORE, "PNG 原样存放")
	assert_eq(pack.type_of("frames/000.l8"), NkpReader.TYPE_L8)
	assert_eq(pack.read("notes/short.txt").get_string_from_utf8(), "ab")
	var frame: PackedByteArray = pack.read("frames/000.l8")
	assert_eq(frame.size(), 128)
	assert_eq(frame.slice(0, 4), PackedByteArray([0, 1, 2, 3]))
	assert_eq(pack.read("absent").size(), 0)
	assert_eq(pack.type_of("absent"), -1)


func test_read_stored_then_verify() -> void:
	var pack: NkpReader = NkpReader.new()
	assert_true(pack.open(FIXTURES.path_join("sample.nkp")))
	var stored: PackedByteArray = pack.read_stored("frames/000.l8")
	var raw: PackedByteArray = stored.decompress(
		pack.raw_size("frames/000.l8"), FileAccess.COMPRESSION_DEFLATE
	)
	assert_true(pack.verify("frames/000.l8", raw))
	raw[0] = 9
	assert_false(pack.verify("frames/000.l8", raw))


func test_rejects_changed_byte_and_bad_header() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT)
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(FIXTURES.path_join("sample.nkp"))
	var pack: NkpReader = NkpReader.new()
	assert_true(pack.open(FIXTURES.path_join("sample.nkp")))
	var digest: String = pack.sha256_of("notes/short.txt")
	assert_eq(digest, "fb8e20fc2e4c3f248c60c39bd652f3c1347298bb977b8b4d5903b85055620603")
	var changed: PackedByteArray = bytes.duplicate()
	# 数据区按 ID 排序：images/dot.png 的原文末尾 "stand-in" 后面紧跟 notes/short.txt 的 "ab"。
	var at: int = _find(changed, "stand-inab".to_utf8_buffer()) + 8
	assert_true(at > 8)
	changed[at] = "x".unicode_at(0)
	_store(ROOT.path_join("changed.nkp"), changed)
	var reader: NkpReader = NkpReader.new()
	assert_true(reader.open(ROOT.path_join("changed.nkp")), "索引仍完好")
	assert_eq(reader.read("notes/short.txt").size(), 0, "内容不符 SHA 时读不出")
	var bad: PackedByteArray = bytes.duplicate()
	bad[8] = 2
	_store(ROOT.path_join("bad.nkp"), bad)
	assert_false(NkpReader.new().open(ROOT.path_join("bad.nkp")), "版本不认识")
	_store(ROOT.path_join("short.nkp"), bytes.slice(0, bytes.size() - 1))
	assert_false(NkpReader.new().open(ROOT.path_join("short.nkp")), "截断")


func test_pack_files_prefers_pack_and_later_mount_wins() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("data/tables"))
	_store(ROOT.path_join("data/tables/ports.json"), "loose".to_utf8_buffer())
	_store(ROOT.path_join("data/loose.txt"), "only loose".to_utf8_buffer())
	var path: String = ROOT.path_join("data/tables/ports.json")
	assert_eq(PackFiles.read_text(path), "loose")
	assert_true(PackFiles.mount(FIXTURES.path_join("sample.nkp"), ROOT))
	assert_true(PackFiles.is_packed(path))
	assert_true(PackFiles.read_text(path).begins_with("{"), "包里的条目优先")
	assert_eq(PackFiles.read_text(ROOT.path_join("data/loose.txt")), "only loose")
	assert_true(PackFiles.exists(ROOT.path_join("data/images/dot.png")))
	assert_false(PackFiles.exists(ROOT.path_join("data/absent.json")))
	assert_eq(
		PackFiles.sha256(ROOT.path_join("data/notes/short.txt")),
		"fb8e20fc2e4c3f248c60c39bd652f3c1347298bb977b8b4d5903b85055620603",
		"包内条目的 SHA 与散放文件同口径"
	)
	assert_eq(PackFiles.packed_under(ROOT.path_join("data/tables")), PackedStringArray([path]))


func test_mount_catalog_once_and_skips_bad_rows() -> void:
	var directory: String = ROOT.path_join("catalog")
	DirAccess.make_dir_recursive_absolute(directory)
	_store(
		directory.path_join("sample.nkp"),
		FileAccess.get_file_as_bytes(FIXTURES.path_join("sample.nkp"))
	)
	var catalog: Dictionary = {"packs": [{"file": "sample.nkp"}, {"file": "../escape.nkp"}]}
	_store(directory.path_join(PackFiles.CATALOG), JSON.stringify(catalog).to_utf8_buffer())
	assert_eq(PackFiles.mount_catalog(directory), 1)
	assert_eq(PackFiles.mount_catalog(directory), 1, "同一目录只挂一次")
	assert_true(PackFiles.exists(directory.path_join("data/tables/ports.json")))
	assert_eq(PackFiles.mount_catalog(ROOT.path_join("none")), 0)


func test_art_resolver_reads_png_from_pack() -> void:
	var art: String = ROOT.path_join("art")
	DirAccess.make_dir_recursive_absolute(art.path_join("hd2d"))
	_store(
		art.path_join("hd2d_ui.nkp"),
		FileAccess.get_file_as_bytes(FIXTURES.path_join("art_hd2d.nkp"))
	)
	_store(
		art.path_join(PackFiles.CATALOG),
		JSON.stringify({"packs": [{"file": "hd2d_ui.nkp"}]}).to_utf8_buffer()
	)
	var index: Dictionary = {"assets": {"test:dot": "ui/dot.png"}}
	_store(art.path_join("hd2d/index.json"), JSON.stringify(index).to_utf8_buffer())
	var resolver: ArtResolver = ArtResolver.new(ROOT.path_join("no_data"), art)
	var texture: Texture2D = resolver.resolve(&"test:dot", &"hd2d") as Texture2D
	assert_not_null(texture, "资源 ID 不变，图在包里")
	assert_eq(texture.get_width(), 2)
	assert_eq(texture.get_image().get_pixel(0, 0), Color8(200, 40, 40, 255))
	assert_eq(resolver.asset_path(&"test:dot"), art.path_join("hd2d/ui/dot.png"))
	assert_not_null(resolver.load_image(&"test:dot"))


func test_duel_nkp_frames_decode() -> void:
	var path: String = FIXTURES.path_join("duel_idle.nkp")
	var pack: Dictionary = ArtResolver._read_nkp_frames(
		path, "03584a360e84a15ef09a63a53c757208557a8e85c800047f4032aed3ffa02523"
	)
	assert_false(pack.is_empty())
	var header: Dictionary = pack["header"]
	var fps: float = header.get("fps", 0.0)
	assert_eq(fps, 24.0)
	var palette: Image = pack["palette"]
	assert_eq(palette.get_width(), 2)
	assert_eq(palette.get_pixel(1, 0), Color8(255, 0, 0, 255))
	var frames: Array[PackedByteArray] = pack["frames"]
	assert_eq(frames.size(), 2)
	assert_eq(
		frames[0].decompress(4, FileAccess.COMPRESSION_DEFLATE), PackedByteArray([0, 1, 1, 0])
	)
	assert_eq(frames[1].decompress(3, FileAccess.COMPRESSION_DEFLATE), PackedByteArray([1, 0, 1]))
	assert_true(ArtResolver._read_nkp_frames(path, "00").is_empty(), "整包 SHA 不符不读")


static func _find(haystack: PackedByteArray, needle: PackedByteArray) -> int:
	for index: int in haystack.size() - needle.size():
		if haystack.slice(index, index + needle.size()) == needle:
			return index
	return -1


static func _store(path: String, bytes: PackedByteArray) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func test_ext_pack_adds_only_and_patch_overrides() -> void:
	var directory: String = ROOT.path_join("layers")
	DirAccess.make_dir_recursive_absolute(directory)
	for name: String in ["sample.nkp", "ext_new.nkp", "ext_overlap.nkp", "patch_ports.nkp"]:
		_store(directory.path_join(name), FileAccess.get_file_as_bytes(FIXTURES.path_join(name)))
	var catalog: Dictionary = {
		"packs":
		[
			{"file": "patch_ports.nkp", "layer": "patch"},
			{"file": "ext_overlap.nkp", "layer": "ext"},
			{"file": "ext_new.nkp", "layer": "ext"},
			{"file": "sample.nkp"},
		]
	}
	_store(directory.path_join(PackFiles.CATALOG), JSON.stringify(catalog).to_utf8_buffer())
	assert_eq(PackFiles.mount_catalog(directory), 3, "覆盖原版的扩展包整包拒绝")
	var ports: String = PackFiles.read_text(directory.path_join("data/tables/ports.json"))
	assert_eq(ports, '{"patched": true}', "补丁最后挂载，可以覆盖")
	assert_true(PackFiles.exists(directory.path_join("data/tables/ext_test_ports.json")))
	assert_false(
		PackFiles.mount(FIXTURES.path_join("sample.nkp"), directory, "ext"), "包 ID 不是 ext_"
	)


func test_directory_queries_include_packed_entries() -> void:
	var base: String = ROOT.path_join("dirs")
	DirAccess.make_dir_recursive_absolute(base.path_join("data/tables"))
	_store(base.path_join("data/tables/loose.json"), "{}".to_utf8_buffer())
	assert_true(PackFiles.mount(FIXTURES.path_join("sample.nkp"), base))
	assert_true(PackFiles.dir_exists(base.path_join("data/images")), "只有包里有的目录也算存在")
	assert_false(PackFiles.dir_exists(base.path_join("data/absent")))
	assert_eq(
		PackFiles.files_at(base.path_join("data/tables")),
		PackedStringArray(["loose.json", "ports.json"])
	)
	assert_eq(PackFiles.files_at(base.path_join("data")), PackedStringArray())
