class_name MemorySaveBackend
extends SaveBackend
var files: Dictionary[String, PackedByteArray] = {}
var fail_write: bool = false
var quota: int = 2147483647


func write_atomic(name: String, bytes: PackedByteArray) -> Error:
	# 暂存半份输入后失败的模拟，不发布为正式文件。
	var pending: PackedByteArray = bytes.slice(0, bytes.size() / 2)
	if fail_write and not pending.is_empty():
		return ERR_FILE_CANT_WRITE
	if bytes.size() > quota:
		return ERR_OUT_OF_MEMORY
	if files.has(name):
		files[name + ".bak"] = files[name].duplicate()
	files[name] = bytes.duplicate()
	return OK


func read(name: String) -> PackedByteArray:
	return files[name].duplicate() if files.has(name) else PackedByteArray()


func list() -> PackedStringArray:
	return PackedStringArray(files.keys())


func remove(name: String) -> Error:
	return OK if files.erase(name) else ERR_FILE_NOT_FOUND
