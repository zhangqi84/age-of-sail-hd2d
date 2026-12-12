# 资源打包设计 §5.3 的命令行工具（发布机与 tools/export_game.py 用，不进发布包）。
# godot --headless --path . -s res://tools/export/pack_tool.gd -- <命令> …
#   split --out <目录>                  打出 art.pck、audio.pck
#   keygen --private <私钥文件>         生成签名密钥；私钥写到文件（放发布机，不进仓库），公钥 PEM 打到标准输出
#   sign --key <私钥文件> <包> [<包> …]  给扩展包、补丁包签名，写同名 .sig
# 出错时打 ERROR: 行并以 1 退出，tools/export_game.py 据此判失败。
extends SceneTree

const SplitPacks = preload("res://tools/export/split_packs.gd")
const KEY_BITS: int = 4096


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var command: String = args[0] if not args.is_empty() else ""
	var rest: PackedStringArray = args.slice(1)
	var ok: bool = false
	match command:
		"split":
			ok = _split(rest)
		"keygen":
			ok = _keygen(rest)
		"sign":
			ok = _sign(rest)
		_:
			push_error("未知命令：%s（split、keygen、sign）" % command)
	quit(0 if ok else 1)


func _option(args: PackedStringArray, name: String) -> String:
	var index: int = args.find(name)
	return args[index + 1] if index >= 0 and index + 1 < args.size() else ""


func _split(args: PackedStringArray) -> bool:
	var out: String = _option(args, "--out")
	if out.is_empty() or DirAccess.make_dir_recursive_absolute(out) != OK:
		push_error("split 需要可写的 --out 目录")
		return false
	var ok: bool = true
	for pack: Array in [
		["art.pck", SplitPacks.art_entries()], ["audio.pck", SplitPacks.audio_entries()]
	]:
		var name: String = pack[0]
		var entries: Dictionary = pack[1]
		var raw_errors: Array = entries["errors"]
		var errors: Array[String] = []
		errors.assign(raw_errors)
		for problem: String in errors:
			push_error(problem)
		if not errors.is_empty():
			ok = false
			continue
		var raw_files: Array = entries["files"]
		var files: Array[String] = []
		files.assign(raw_files)
		var error: Error = OK
		var note: String = ""
		if name == "art.pck":
			var stats: Dictionary = {}
			error = SplitPacks.write_art(out.path_join(name), files, stats)
			note = (
				" webp=%d lossy_q90=%d saved=%d"
				% [stats.get("converted", 0), stats.get("lossy", 0), stats.get("saved", 0)]
			)
		else:
			error = SplitPacks.write(out.path_join(name), files)
		if error != OK:
			push_error("%s 写入失败：%s" % [name, error_string(error)])
			ok = false
			continue
		print("NK2_PACK %s files=%d%s" % [name, files.size(), note])
	return ok


func _keygen(args: PackedStringArray) -> bool:
	var target: String = _option(args, "--private")
	if target.is_empty() or FileAccess.file_exists(target):
		push_error("keygen 需要 --private，且不覆盖已有私钥")
		return false
	var key: CryptoKey = Crypto.new().generate_rsa(KEY_BITS)
	if key.save(target) != OK:
		push_error("私钥写入失败：" + target)
		return false
	print(key.save_to_string(true))
	return true


func _sign(args: PackedStringArray) -> bool:
	var key_path: String = _option(args, "--key")
	var key: CryptoKey = CryptoKey.new()
	if key_path.is_empty() or key.load(key_path) != OK:
		push_error("sign 需要可读的 --key 私钥")
		return false
	var packs: PackedStringArray = args.slice(args.find("--key") + 2)
	if packs.is_empty():
		push_error("sign 没有给出要签名的包")
		return false
	for pack: String in packs:
		var signature: PackedByteArray = PackSignature.sign_file(pack, key)
		var file: FileAccess = FileAccess.open(
			pack + PackSignature.SIGNATURE_SUFFIX, FileAccess.WRITE
		)
		if signature.is_empty() or file == null:
			push_error("签名失败：" + pack)
			return false
		file.store_buffer(signature)
		file.close()
		print("NK2_SIGNED %s" % pack)
	return true
