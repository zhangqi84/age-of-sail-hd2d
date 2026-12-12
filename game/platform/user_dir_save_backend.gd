# 四平台共用user://实现。临时写完/flush后rename覆盖，备份先复制再rename。
class_name UserDirSaveBackend
extends SaveBackend
const LEGACY_AUTO: String = "auto"
var _directory: String
var _allowed: PackedStringArray = []


func _init(
	directory: String = "user://saves", allowed_names: PackedStringArray = SaveStore.SLOTS
) -> void:
	var pattern: RegEx = RegEx.create_from_string("^[a-z0-9_]+$")
	for name: String in allowed_names:
		if pattern.search(name) != null and not _allowed.has(name):
			_allowed.append(name)
	# #159：仅游戏后端兼容旧槽，settings等自定义白名单不扩权。
	if allowed_names == SaveStore.SLOTS and not _allowed.has(LEGACY_AUTO):
		_allowed.append(LEGACY_AUTO)
	if directory.begins_with("user://") and not ".." in directory and not "\\" in directory:
		_directory = directory.trim_suffix("/")


func write_atomic(name: String, bytes: PackedByteArray) -> Error:
	if _directory.is_empty() or not _allowed.has(name):
		return ERR_INVALID_PARAMETER
	var error: Error = DirAccess.make_dir_recursive_absolute(_directory)
	if error != OK:
		return error
	var path: String = _directory.path_join(name + ".json")
	var temporary: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.flush()
	error = file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(temporary)
		return error
	if FileAccess.file_exists(path):
		var backup: String = _directory.path_join(name + ".bak")
		error = DirAccess.copy_absolute(path, backup + ".tmp")
		if error == OK:
			error = DirAccess.rename_absolute(backup + ".tmp", backup)
		if error != OK:
			DirAccess.remove_absolute(temporary)
			return error
	error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error


func read(name: String) -> PackedByteArray:
	# #98：备份只读别名仍以基础逻辑名验证，不能借白名单绕过目录限制。
	var backup: bool = name.ends_with(".bak")
	var base: String = name.trim_suffix(".bak") if backup else name
	if _directory.is_empty() or not _allowed.has(base):
		return []
	var path: String = _directory.path_join(base + (".bak" if backup else ".json"))
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


func list() -> PackedStringArray:
	var result: PackedStringArray = []
	if not _directory.is_empty():
		for name: String in _allowed:
			if FileAccess.file_exists(_directory.path_join(name + ".json")):
				result.append(name)
	return result


func remove(name: String) -> Error:
	var backup: bool = name.ends_with(".bak")
	var base: String = name.trim_suffix(".bak") if backup else name
	if _directory.is_empty() or not _allowed.has(base):
		return ERR_INVALID_PARAMETER
	var path: String = _directory.path_join(base + (".bak" if backup else ".json"))
	return DirAccess.remove_absolute(path) if FileAccess.file_exists(path) else ERR_FILE_NOT_FOUND
