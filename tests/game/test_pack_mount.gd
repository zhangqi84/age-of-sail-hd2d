# 验收：无（资源打包设计 §5.3 发布分包与扩展包验签的基础设施自检）
# 资源打包设计 §5.3（docs/architecture/asset-packaging.md）：发布版分包载入与扩展包、补丁包验签。
# 用 PCKPacker 在 user:// 现打小包、现生成 2048 位密钥，包内文件放在 res://nk2_pack_probe/ 下，
# 不与工程文件同路径。
extends GutTest

const SplitPacks = preload("res://tools/export/split_packs.gd")
const ClassicRawExport = preload("res://addons/raw_classic_export/raw_export.gd")
const ROOT: String = "user://test_pack_mount"
const PROBE: String = "res://nk2_pack_probe/"

var _key: CryptoKey
var _public: String


func before_all() -> void:
	_key = Crypto.new().generate_rsa(2048)
	_public = _key.save_to_string(true)


func before_each() -> void:
	_clear(ROOT)
	DirAccess.make_dir_recursive_absolute(ROOT)


func after_all() -> void:
	_clear(ROOT)


func test_signature_round_trip_and_tamper() -> void:
	var pack: String = _pack("ext_sign.pck", {"sign.txt": "a"})
	assert_false(PackSignature.verify_file(pack, _public), "没有 .sig 不通过")
	_sign(pack)
	assert_true(PackSignature.verify_file(pack, _public))
	assert_false(PackSignature.verify_file(pack, ""), "没有公钥一律不通过")
	var other: String = Crypto.new().generate_rsa(2048).save_to_string(true)
	assert_false(PackSignature.verify_file(pack, other), "别的密钥签的不通过")
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(pack)
	bytes[bytes.size() - 1] = bytes[bytes.size() - 1] ^ 0xFF
	var file: FileAccess = FileAccess.open(pack, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	assert_false(PackSignature.verify_file(pack, _public), "包被改过不通过")


func test_release_public_key_parses() -> void:
	var key: CryptoKey = CryptoKey.new()
	assert_eq(key.load_from_string(PackSignature.PUBLIC_KEY, true), OK)
	assert_true(key.is_public_only())


func test_mount_order_signed_only_and_patch_overrides() -> void:
	_pack("art.pck", {"art.txt": "art", "shared.txt": "art"})
	_pack("audio.pck", {"audio.txt": "audio"})
	_sign(_pack("ext_b.pck", {"ext.txt": "ext", "shared.txt": "ext"}))
	_pack("ext_a.pck", {"evil.txt": "unsigned"})
	_sign(_pack("patch_002.pck", {"shared.txt": "patch2"}))
	_sign(_pack("patch_001.pck", {"shared.txt": "patch1"}))
	PackMount.mount_all(ROOT, _public)
	assert_eq(
		PackMount.mounted, ["art.pck", "audio.pck", "ext_b.pck", "patch_001.pck", "patch_002.pck"]
	)
	assert_eq(PackMount.rejected, ["ext_a.pck"], "未签名的扩展包不载入")
	assert_eq(_read("art.txt"), "art")
	assert_eq(_read("audio.txt"), "audio")
	assert_eq(_read("shared.txt"), "patch2", "后载入的同路径文件覆盖先载入的")
	assert_false(FileAccess.file_exists(PROBE + "evil.txt"))
	assert_push_error_count(1, "拒载报一次错")


func test_missing_required_pack_is_reported_not_fatal() -> void:
	_pack("art.pck", {"only_art.txt": "x"})
	PackMount.mount_all(ROOT, _public)
	assert_eq(PackMount.mounted, ["art.pck"])
	assert_eq(PackMount.rejected, ["audio.pck"])
	assert_push_error_count(1)


func test_editor_and_headless_runs_do_not_mount() -> void:
	assert_false(OS.has_feature("template") and OS.has_feature(PackMount.FEATURE))


func test_split_entries_come_from_manifests() -> void:
	var art: Dictionary = SplitPacks.art_entries()
	var art_errors: Array = art["errors"]
	assert_eq(art_errors.size(), 0, str(art_errors))
	var art_files: Array = art["files"]
	assert_has(art_files, SplitPacks.ART_MANIFEST)
	for path: String in art_files:
		assert_true(path.begins_with(SplitPacks.ART_ROOT), path)
	var audio: Dictionary = SplitPacks.audio_entries()
	var audio_files: Array = audio["files"]
	for path: String in audio_files:
		assert_true(ClassicRawExport.is_audio(path.trim_prefix(SplitPacks.DATA_ROOT)), path)
	assert_true(ClassicRawExport.is_audio("music/track_00.ogg"))
	assert_true(ClassicRawExport.is_audio("sfx/index.json"))
	assert_false(ClassicRawExport.is_audio("images/kao/0.png"))


func _pack(name: String, files: Dictionary) -> String:
	var packer: PCKPacker = PCKPacker.new()
	var path: String = ROOT.path_join(name)
	assert_eq(packer.pck_start(path), OK)
	for file: String in files:
		var source: String = ROOT.path_join(name.get_basename() + "_" + file)
		var handle: FileAccess = FileAccess.open(source, FileAccess.WRITE)
		handle.store_string(str(files[file]))
		handle.close()
		assert_eq(packer.add_file(PROBE + file, ProjectSettings.globalize_path(source)), OK)
	assert_eq(packer.flush(), OK)
	return path


func _sign(pack: String) -> void:
	var file: FileAccess = FileAccess.open(pack + PackSignature.SIGNATURE_SUFFIX, FileAccess.WRITE)
	file.store_buffer(PackSignature.sign_file(pack, _key))
	file.close()


func _read(file: String) -> String:
	return FileAccess.get_file_as_string(PROBE + file)


func _clear(directory: String) -> void:
	for file: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
